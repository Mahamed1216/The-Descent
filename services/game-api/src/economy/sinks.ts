/**
 * The things a player spends currency on.
 *
 * Five acts — repair, insure, upgrade a light, install an organ, remove one —
 * plus the re-roll, which is the sink the whole economy is built around.
 *
 * Every one of them follows the same shape, and the shape is the point:
 *
 * 1. read the item from **its own row**, never from the request;
 * 2. price it from what the row says;
 * 3. charge, split between the fire and the treasury;
 * 4. apply the effect;
 *
 * all inside one transaction. Steps 1 and 2 are what stop a client naming its
 * own price: a sink that prices from client-supplied values is a sink that
 * prices whatever the client likes, and the reason spending waited for 9d is
 * that the server did not own item rows until now.
 *
 * Step 3 closes the loop. Decision 0013 hard-caps the supply and removes the
 * extraction faucet, so a sink that only took currency out would be a countdown
 * to zero. Half of every charge is burned and half returns to the treasury,
 * which is what pays contracts and bounties.
 *
 * **The token prices are the game's existing balance numbers, carried over.**
 * What a repair costs *in tokens* is an economic parameter, and
 * `BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` requires simulation and owner approval
 * for those before mainnet. Nothing here is a recommendation about that.
 */

import type { Catalogue, ItemDefinition } from '../content/catalogue.js';
import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';
import { Rng } from '../content/rng.js';
import { rerollItem } from '../items/roll.js';
import { freeCellFor } from '../runs/stash.js';
import { ASSET, InsufficientFunds, recordIn, type RecordedEntry } from './ledger.js';
import { burnDestination } from './burns.js';
import {
  canRepair,
  insurancePremium,
  marketValue,
  repairCost,
  splitCharge,
  toBaseUnits,
  type PricedItem,
} from './pricing.js';

/** Re-rolls allowed on one item, ever. Matches `Reroll.MAX_REROLLS`, and the
 *  CHECK constraint on `items.reroll_count`. Decision 0014. */
export const MAX_REROLLS = 2;

/**
 * What a re-roll costs, as a fraction of the item's value, per attempt.
 *
 * Rising, so the second attempt is dearer than the first. The game never
 * implemented the act, so unlike every other price here this one is **new** and
 * is therefore flagged rather than carried over: it wants the simulation the
 * token document asks for and the owner's approval before it means anything in
 * real value. The shape - bounded attempts, each dearer than the last - is the
 * part chosen deliberately, because it is what makes currency buy a limited
 * number of tries rather than a guaranteed outcome.
 */
export const REROLL_FRACTIONS = [0.6, 1.4] as const;

export type SinkName =
  | 'repair'
  | 'insure'
  | 'light_upgrade'
  | 'organ_surgery'
  | 'organ_removal'
  | 'reroll'
  | 'bind'
  | 'dye';

export type SinkRefusal =
  | 'not_found'
  | 'not_in_stash'
  | 'wrong_kind'
  | 'nothing_to_repair'
  | 'already_insured'
  | 'no_upgrade'
  | 'out_of_rerolls'
  | 'organ_already_installed'
  | 'no_organ_installed'
  | 'insufficient_funds'
  | 'basic_repair_is_gold'
  | 'already_bound'
  | 'no_such_dye'
  | 'already_that_dye'
  | 'no_room'
  /** A character's first kit takes a repair and nothing else; decision 0069. */
  | 'kit';

export class SinkRefused extends Error {
  constructor(readonly refusal: SinkRefusal) {
    super(refusal);
    this.name = 'SinkRefused';
  }
}

export interface SinkOutcome {
  readonly sink: SinkName;
  readonly charged: string;
  readonly burned: string;
  readonly toTreasury: string;
  readonly wasDuplicate: boolean;
  /** Whatever the act produced: the mended item, the new light, the re-roll. */
  readonly item?: Record<string, unknown>;
  readonly policyId?: string;
}

interface ItemRow {
  id: string;
  definition: string;
  rarity: number;
  quality: number;
  condition: number;
  affixes: string[];
  charges_remaining: number;
  reroll_count: number;
  location: string;
  version: number;
  bound: boolean;
  dye: string | null;
  /** The character it was given to as its first kit, or null; decision 0069. */
  kit_of?: string | null;
}

/**
 * Reads and locks one of this account's items.
 *
 * `FOR UPDATE` because everything here is read-then-write, and two repairs on
 * one sword arriving together would otherwise both price the wear and both
 * charge for it. The account scope is on the query rather than checked after,
 * so a row belonging to somebody else is never read at all.
 */
async function lockItem(tx: Transaction, accountId: string, itemId: string): Promise<ItemRow> {
  const { rows } = await tx.query<ItemRow>(
    `SELECT id, definition, rarity, quality, condition, affixes,
            charges_remaining, reroll_count, location, version, bound, dye, kit_of
       FROM items WHERE id = $1 AND account_id = $2 FOR UPDATE`,
    [itemId, accountId],
  );
  const row = rows[0];
  if (row === undefined) throw new SinkRefused('not_found');
  return row;
}

function priced(row: ItemRow): PricedItem {
  return { rarity: row.rarity, quality: row.quality, condition: row.condition };
}

function definitionOf(catalogue: Catalogue, row: ItemRow): ItemDefinition {
  const definition = catalogue.items.get(row.definition);
  if (definition === undefined) throw new SinkRefused('not_found');
  return definition;
}

/**
 * Charges for a sink and splits what it took.
 *
 * Idempotent on the key, which the route builds from the account, the sink and
 * the item. A player who taps "repair" twice on a bad connection is charged
 * once, and the second answer is the first one.
 */
async function charge(
  tx: Transaction,
  accountId: string,
  sink: SinkName,
  tokens: number,
  decimals: number,
  idempotencyKey: string,
  detail: Record<string, unknown>,
): Promise<{ entry: RecordedEntry; burned: string; toTreasury: string; amount: string }> {
  const amount = toBaseUnits(tokens, decimals);
  const split = splitCharge(amount);

  const from = await purseForIn(tx, accountId);
  const treasury = await systemPurseIn(tx, 'treasury');

  // Two entries, because they go to two different places and a ledger that
  // recorded "half burned" as one movement could not be audited against the
  // purses it moved. Keyed apart so a retry finds both.
  const entry = await recordIn(tx, {
    from: { purseId: from },
    // Burnt at once, or waiting in burn_pending for the vault to burn it (decision 0050).
    to: await burnDestination(tx),
    amount: split.burn,
    reason: `${sink}:burn`,
    idempotencyKey: `${idempotencyKey}:burn`,
    detail,
  });
  await recordIn(tx, {
    from: { purseId: from },
    to: { purseId: treasury },
    amount: split.treasury,
    reason: `${sink}:treasury`,
    idempotencyKey: `${idempotencyKey}:treasury`,
    detail,
  });

  return { entry, burned: split.burn, toTreasury: split.treasury, amount };
}

/** `purseFor`, against a transaction. Same insert-then-read, same reason. */
async function purseForIn(tx: Transaction, accountId: string): Promise<string> {
  const created = await tx.query<{ id: string }>(
    `INSERT INTO purses (asset, kind, account_id) VALUES ($1, 'player', $2)
     ON CONFLICT DO NOTHING RETURNING id`,
    [ASSET, accountId],
  );
  const madeNow = created.rows[0]?.id;
  if (madeNow !== undefined) return madeNow;

  const { rows } = await tx.query<{ id: string }>(
    'SELECT id FROM purses WHERE asset = $1 AND account_id = $2',
    [ASSET, accountId],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('could not open a purse');
  return id;
}

async function systemPurseIn(tx: Transaction, kind: 'treasury' | 'fee'): Promise<string> {
  const { rows } = await tx.query<{ id: string }>(
    'SELECT id FROM purses WHERE asset = $1 AND kind = $2 AND account_id IS NULL',
    [ASSET, kind],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error(`no ${kind} purse for ${ASSET}`);
  return id;
}

export interface SinkRequest {
  readonly accountId: string;
  readonly itemId: string;
  readonly decimals: number;
  /**
   * The client's key for this act, already scoped to the account by the route.
   *
   * The scoping is what makes a client-chosen key safe: a player can only ever
   * collide with their own earlier requests, which is precisely the collision
   * idempotency is for. An unscoped key would let one account claim another's.
   */
  readonly idempotencyKey: string;
  /** Anything else the act needs beyond the item: which dye, for a dye. Never a price. */
  readonly detail?: Readonly<Record<string, unknown>>;
}

function publicItem(row: ItemRow): Record<string, unknown> {
  return {
    id: row.id,
    definition: row.definition,
    rarity: row.rarity,
    quality: row.quality,
    condition: row.condition,
    affixes: row.affixes,
    charges: row.charges_remaining,
    rerolls: row.reroll_count,
    // How many times this row has changed. The client caches items and this is
    // how it knows its copy is stale without comparing every field.
    version: row.version,
    ...(row.bound ? { bound: true } : {}),
    ...(row.dye === null || row.dye === undefined ? {} : { dye: row.dye }),
  };
}

/** Mends an item back to whole, priced on what it will be worth once mended. */
export async function repair(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'repair', async (tx, row, key) => {
    if (row.location !== 'stash') throw new SinkRefused('not_in_stash');
    definitionOf(catalogue, row);
    if (!canRepair(priced(row))) throw new SinkRefused('nothing_to_repair');
    // Coin buys only the high-tier repair; below it the quartermaster mends for gold.
    if (row.rarity < catalogue.premium.highTierRepairFrom) {
      throw new SinkRefused('basic_repair_is_gold');
    }

    const tokens = repairCost(priced(row));
    const paid = await charge(tx, request.accountId, 'repair', tokens, request.decimals, key, {
      itemId: row.id,
    });

    const { rows } = await tx.query<ItemRow>(
      `UPDATE items SET condition = 1.0, version = version + 1, updated_at = now() WHERE id = $1
       RETURNING id, definition, rarity, quality, condition, affixes,
                 charges_remaining, reroll_count, location`,
      [row.id],
    );
    const mended = rows[0];
    if (mended === undefined) throw new Error('repair updated nothing');
    return { paid, extra: { item: publicItem(mended) } };
  });
}

/**
 * Binds an item to its owner: never forfeit to a death, sent home broken instead, and never
 * traded. Permanent. Priced on what the item is worth whole. Decision 0040.
 */
export async function bind(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'bind', async (tx, row, key) => {
    if (row.location !== 'stash') throw new SinkRefused('not_in_stash');
    const definition = definitionOf(catalogue, row);
    if (!definition.wearable || definition.kind === 'organ') throw new SinkRefused('wrong_kind');
    if (row.bound) throw new SinkRefused('already_bound');

    const tokens = bindingCost(catalogue, row);
    const paid = await charge(tx, request.accountId, 'bind', tokens, request.decimals, key, {
      itemId: row.id,
    });
    const { rows } = await tx.query<ItemRow>(
      `UPDATE items SET bound = true, version = version + 1, updated_at = now() WHERE id = $1
       RETURNING id, definition, rarity, quality, condition, affixes,
                 charges_remaining, reroll_count, location, version, bound, dye`,
      [row.id],
    );
    const boundRow = rows[0];
    if (boundRow === undefined) throw new Error('binding updated nothing');
    return { paid, extra: { item: publicItem(boundRow) } };
  });
}

/** What binding an item costs, in whole tokens: a share of what it is worth whole. */
export function bindingCost(catalogue: Catalogue, row: PricedItem): number {
  const whole = marketValue({ ...row, condition: 1 });
  return Math.max(
    catalogue.premium.bindingMinimumCost,
    Math.round(whole * catalogue.premium.bindingValueFraction),
  );
}

/**
 * Colours an item with a dye: cosmetic only, and never anything else. Priced by the dye.
 * Decision 0040.
 */
export async function dye(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'dye', async (tx, row, key) => {
    if (row.location !== 'stash') throw new SinkRefused('not_in_stash');
    const definition = definitionOf(catalogue, row);
    if (!definition.wearable || definition.kind === 'organ') throw new SinkRefused('wrong_kind');
    const chosen = catalogue.premium.dyes.get(String(request.detail?.['dye'] ?? ''));
    if (chosen === undefined) throw new SinkRefused('no_such_dye');
    if (row.dye === chosen.id) throw new SinkRefused('already_that_dye');

    const paid = await charge(tx, request.accountId, 'dye', chosen.price, request.decimals, key, {
      itemId: row.id,
      dye: chosen.id,
    });
    const { rows } = await tx.query<ItemRow>(
      `UPDATE items SET dye = $2, version = version + 1, updated_at = now() WHERE id = $1
       RETURNING id, definition, rarity, quality, condition, affixes,
                 charges_remaining, reroll_count, location, version, bound, dye`,
      [row.id, chosen.id],
    );
    const dyed = rows[0];
    if (dyed === undefined) throw new Error('dyeing updated nothing');
    return { paid, extra: { item: publicItem(dyed) } };
  });
}

/** Washes an item's dye out, for nothing. Whether there was a dye to wash. */
export async function wash(db: Database, accountId: string, itemId: string): Promise<boolean> {
  const { rowCount } = await db.query(
    `UPDATE items SET dye = NULL, version = version + 1, updated_at = now()
      WHERE id = $1 AND account_id = $2 AND location = 'stash' AND dye IS NOT NULL`,
    [itemId, accountId],
  );
  return (rowCount ?? 0) > 0;
}

/**
 * Buys cover on one item.
 *
 * The unique index on `insurance_policies` is what makes buying a second live
 * policy impossible rather than merely discouraged. The game's own guard fell
 * open after any restart and a player could buy the same policy repeatedly
 * while never being able to claim on it; a database constraint does not have
 * that failure mode.
 */
export async function insure(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'insure', async (tx, row, key) => {
    if (row.location !== 'stash') throw new SinkRefused('not_in_stash');
    definitionOf(catalogue, row);

    const existing = await tx.query(
      `SELECT id FROM insurance_policies WHERE item_id = $1 AND consumed_at IS NULL`,
      [row.id],
    );
    if (existing.rowCount !== 0) throw new SinkRefused('already_insured');

    const tokens = insurancePremium(priced(row));
    const paid = await charge(tx, request.accountId, 'insure', tokens, request.decimals, key, {
      itemId: row.id,
    });

    const { rows } = await tx.query<{ id: string }>(
      `INSERT INTO insurance_policies (account_id, item_id, premium)
       VALUES ($1, $2, $3::numeric) RETURNING id`,
      [request.accountId, row.id, paid.amount],
    );
    const policy = rows[0];
    if (policy === undefined) throw new Error('policy insert returned nothing');
    return { paid, extra: { policyId: policy.id, item: publicItem(row) } };
  });
}

/** Turns a light into the better light it upgrades to. */
export async function upgradeLight(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'light_upgrade', async (tx, row, key) => {
    if (row.location !== 'stash') throw new SinkRefused('not_in_stash');
    const definition = definitionOf(catalogue, row);
    if (definition.kind !== 'light') throw new SinkRefused('wrong_kind');

    const into = definition.upgradesTo ?? '';
    if (into === '' || !catalogue.items.has(into)) throw new SinkRefused('no_upgrade');

    const tokens = definition.upgradeCost ?? 0;
    const paid = await charge(
      tx,
      request.accountId,
      'light_upgrade',
      tokens,
      request.decimals,
      key,
      { itemId: row.id, into },
    );

    // The same row, changed. Not a new item: a light the player has insured or
    // arranged in their stash should stay the one they had.
    const { rows } = await tx.query<ItemRow>(
      `UPDATE items SET definition = $2, version = version + 1, updated_at = now() WHERE id = $1
       RETURNING id, definition, rarity, quality, condition, affixes,
                 charges_remaining, reroll_count, location`,
      [row.id, into],
    );
    const upgraded = rows[0];
    if (upgraded === undefined) throw new Error('upgrade updated nothing');
    return { paid, extra: { item: publicItem(upgraded) } };
  });
}

/** Installs an organ. One at a time, which is the surgery rule. */
export async function installOrgan(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'organ_surgery', async (tx, row, key) => {
    if (row.location !== 'stash') throw new SinkRefused('not_in_stash');
    const definition = definitionOf(catalogue, row);
    if (definition.kind !== 'organ') throw new SinkRefused('wrong_kind');

    const { rows: account } = await tx.query<{ installed_organ_item: string | null }>(
      `SELECT installed_organ_item FROM accounts WHERE id = $1 FOR UPDATE`,
      [request.accountId],
    );
    const installed = account[0]?.installed_organ_item ?? null;
    if (installed !== null && installed !== row.id) {
      throw new SinkRefused('organ_already_installed');
    }

    const tokens = definition.surgeryCost ?? 0;
    const paid = await charge(
      tx,
      request.accountId,
      'organ_surgery',
      tokens,
      request.decimals,
      key,
      { itemId: row.id },
    );

    await tx.query(`UPDATE accounts SET installed_organ_item = $2 WHERE id = $1`, [
      request.accountId,
      row.id,
    ]);
    // Out of the stash and into the body, where nothing that moves an item out of the stash can
    // carry it into a run or throw it away while it is fitted.
    await tx.query(
      `UPDATE items SET location = 'body', stash_x = NULL, stash_y = NULL, rotated = false,
                        version = version + 1, updated_at = now()
        WHERE id = $1`,
      [row.id],
    );
    return { paid, extra: { item: publicItem({ ...row, location: 'body' }) } };
  });
}

/** Takes an organ back out. */
export async function removeOrgan(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'organ_removal', async (tx, row, key) => {
    const definition = definitionOf(catalogue, row);
    if (definition.kind !== 'organ') throw new SinkRefused('wrong_kind');

    const { rows: account } = await tx.query<{ installed_organ_item: string | null }>(
      `SELECT installed_organ_item FROM accounts WHERE id = $1 FOR UPDATE`,
      [request.accountId],
    );
    if ((account[0]?.installed_organ_item ?? null) !== row.id) {
      throw new SinkRefused('no_organ_installed');
    }
    // Room is found before anything is charged: an organ taken out with nowhere to go would be
    // paid for and lost.
    const cell = await freeCellFor(tx, catalogue, request.accountId, row.definition);
    if (cell === null) throw new SinkRefused('no_room');

    const tokens = definition.removalCost ?? 0;
    const paid = await charge(
      tx,
      request.accountId,
      'organ_removal',
      tokens,
      request.decimals,
      key,
      { itemId: row.id },
    );

    await tx.query(`UPDATE accounts SET installed_organ_item = NULL WHERE id = $1`, [
      request.accountId,
    ]);
    await tx.query(
      `UPDATE items SET location = 'stash', stash_x = $2, stash_y = $3, rotated = false,
                        version = version + 1, updated_at = now()
        WHERE id = $1`,
      [row.id, cell.x, cell.y],
    );
    return { paid, extra: { item: publicItem({ ...row, location: 'stash' }) } };
  });
}

/**
 * Re-rolls an item's affixes. Twice per item, ever.
 *
 * The cap is the load-bearing anti pay-to-win rule in the design: without it,
 * the route from buying tokens to owning the best sword in the game is to
 * re-roll one item until it is perfect, which is exactly what the token
 * document forbids. It is checked here, and again by the CHECK constraint on
 * the column, because one guard on the rule the whole economy rests on is not
 * enough.
 *
 * The rarity is kept and the affixes are re-drawn. Re-rolling is meant to be a
 * bounded number of attempts at a better roll on an item that still has to be
 * found - not a way to turn a common into a Legendary.
 */
export async function reroll(
  db: Database,
  catalogue: Catalogue,
  request: SinkRequest,
): Promise<SinkOutcome> {
  return runSink(db, request, 'reroll', async (tx, row, key) => {
    if (row.location !== 'stash') throw new SinkRefused('not_in_stash');
    // Gear only. A trophy, a draught or a book carries no affix, and since it keeps the weapon
    // slot it was minted with, a re-roll could have given it a weapon's. A named unique is whole
    // and at its best by definition, and has no band of its own: a re-roll fell back to the
    // lowest and spoiled it, for a price set by what it was worth.
    const definition = definitionOf(catalogue, row);
    if (!definition.wearable || definition.unique) throw new SinkRefused('wrong_kind');
    if (row.reroll_count >= MAX_REROLLS) throw new SinkRefused('out_of_rerolls');

    const fraction = REROLL_FRACTIONS[row.reroll_count] ?? REROLL_FRACTIONS[0];
    const tokens = Math.max(1, Math.round(marketValue(priced(row)) * fraction));
    const paid = await charge(tx, request.accountId, 'reroll', tokens, request.decimals, key, {
      itemId: row.id,
      attempt: row.reroll_count + 1,
    });

    // Seeded from the item and the attempt, so the roll is reproducible for
    // support and cannot be retried for a different answer: asking again with
    // the same idempotency key returns the same item, not a second attempt.
    const rng = new Rng(seedFrom(row.id)).derive(`reroll:${row.reroll_count + 1}`);
    // Every affix the catalogue has, filtered down to what may legally sit on
    // this item by `mayAppearOn`. A re-roll is not drawing from the loot table
    // that produced the item - the urn is long gone - so the pool is everything
    // that could have been on it.
    const pool = [...catalogue.affixes.keys()];
    const rolled = rerollItem(catalogue, row.definition, row.rarity, pool, rng);

    const { rows } = await tx.query<ItemRow>(
      `UPDATE items SET quality = $2, affixes = $3::jsonb, reroll_count = reroll_count + 1,
                        version = version + 1,
                        updated_at = now()
        WHERE id = $1 AND reroll_count < $4
       RETURNING id, definition, rarity, quality, condition, affixes,
                 charges_remaining, reroll_count, location`,
      [row.id, rolled.quality, JSON.stringify(rolled.affixes), MAX_REROLLS],
    );
    const rerolled = rows[0];
    // The row filter above is the last guard. If it matched nothing the count
    // moved underneath us, which means the cap was about to be exceeded.
    if (rerolled === undefined) throw new SinkRefused('out_of_rerolls');
    return { paid, extra: { item: publicItem(rerolled) } };
  });
}

/**
 * What a sink already took under this key, or null if it has not run.
 *
 * Reads both halves of the split, so the answer to a retry is the same numbers
 * the first call reported rather than a recomputation of what they would be
 * now - the price of a thing is what it cost on the day.
 */
async function settledCharge(
  tx: Transaction,
  idempotencyKey: string,
): Promise<{ charged: string; burned: string; toTreasury: string } | null> {
  const { rows } = await tx.query<{ amount: string; idempotency_key: string }>(
    `SELECT amount::text, idempotency_key FROM ledger_entries
      WHERE idempotency_key = ANY($1::text[])`,
    [[`${idempotencyKey}:burn`, `${idempotencyKey}:treasury`]],
  );
  if (rows.length === 0) return null;

  const burned = rows.find((row) => row.idempotency_key.endsWith(':burn'))?.amount ?? '0';
  const toTreasury = rows.find((row) => row.idempotency_key.endsWith(':treasury'))?.amount ?? '0';
  return { charged: String(BigInt(burned) + BigInt(toTreasury)), burned, toTreasury };
}

/** A stable 64-bit seed from an item's uuid. */
function seedFrom(itemId: string): bigint {
  const hex = itemId.replace(/-/g, '').slice(0, 16);
  return BigInt(`0x${hex}`) >> 2n;
}

/**
 * The shape every sink shares: one transaction, the item locked, the charge and
 * the effect together.
 *
 * Written once rather than six times, because the property that matters is that
 * no sink can accidentally be the one that charges outside the transaction.
 */
async function runSink(
  db: Database,
  request: SinkRequest,
  sink: SinkName,
  work: (
    tx: Transaction,
    row: ItemRow,
    key: string,
  ) => Promise<{
    paid: { entry: RecordedEntry; burned: string; toTreasury: string; amount: string };
    extra: Record<string, unknown>;
  }>,
): Promise<SinkOutcome> {
  try {
    return await inTransaction(db, async (tx) => {
      const row = await lockItem(tx, request.accountId, request.itemId);

      // The key names the *act*, and only the client knows which act this is.
      // Deriving it from the row - the item's version, say - looks right and is
      // exactly backwards: a genuine retry arrives after the first call already
      // committed and bumped the version, so it would compute a fresh key and
      // apply the effect a second time. The client sends the key, the route
      // scopes it to the account, and a retry is a retry because the client
      // says so.
      const key = request.idempotencyKey;

      // Checked before the work rather than relying on the charge to dedupe.
      // The ledger would refuse the second charge on its own, but the *effect*
      // would still be applied: a retried re-roll would spend a second attempt
      // for free, and a retried repair would mend an item nobody was charged
      // for. The sink has to be idempotent as a whole, not just its payment.
      const already = await settledCharge(tx, key);
      if (already !== null) {
        return {
          sink,
          charged: already.charged,
          burned: already.burned,
          toTreasury: already.toTreasury,
          wasDuplicate: true,
          item: publicItem(row),
        };
      }

      // A character's first kit crumbles with it, and is never sold: insuring, binding, dyeing,
      // re-rolling or raising its light would be paid for and lost, or farmed. Decision 0069.
      if (row.kit_of !== null && row.kit_of !== undefined && sink !== 'repair') {
        throw new SinkRefused('kit');
      }

      const { paid, extra } = await work(tx, row, key);
      return {
        sink,
        charged: paid.amount,
        burned: paid.burned,
        toTreasury: paid.toTreasury,
        wasDuplicate: paid.entry.wasDuplicate,
        ...extra,
      };
    });
  } catch (error) {
    // Turned into a refusal here rather than a 500, because "you cannot afford
    // that" is an answer to the player's question.
    if (error instanceof InsufficientFunds) throw new SinkRefused('insufficient_funds');
    throw error;
  }
}
