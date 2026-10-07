/**
 * The crucible on the server: the copy of the rules that counts online. Decision 0039.
 *
 * Ported from `crafting.gd`, rule for rule. A mixture makes something only when it is exactly
 * a recipe; the book in the stash makes it certain, each torn page of it held makes it likelier,
 * and knowing nothing an exactly right mixture still takes now and then. Every attempt costs its
 * fee, burnt, and uses up what went in, whether it takes or not.
 *
 * Every attempt is one transaction: the fee, the reagents and trophies used up, what is made and
 * where it is put, and the record of the attempt all land together or none of them do. The roll
 * is made here from a fresh random seed the client never sees, so whether a craft takes and what
 * it comes out as are decided where nobody can choose them.
 */

import { randomBytes, randomUUID } from 'node:crypto';
import type { Catalogue, Recipe, RecipeLine } from '../content/catalogue.js';
import { mixtureKey } from '../content/catalogue.js';
import { Rng } from '../content/rng.js';
import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';
import { ASSET, InsufficientFunds, recordIn } from '../economy/ledger.js';
import { rollCrafted } from '../items/roll.js';
import { firstFreeCell, footprintOf, type Occupant } from '../runs/stash.js';
import { craftKey, mintCopy, supplyOf } from './supply.js';
import { burnDestination } from '../economy/burns.js';
import { changeReagent, ReagentShort } from './reagents.js';

export type CraftResult = 'crafted' | 'method_failed' | 'wrong_measure' | 'nothing_stirs';

export type CraftRefusal = 'invalid_mixture' | 'not_enough' | 'no_room' | 'too_poor' | 'made_out';

export class CraftRefused extends Error {
  constructor(readonly refusal: CraftRefusal) {
    super(refusal);
    this.name = 'CraftRefused';
  }
}

export interface CraftAttempt {
  readonly id: string;
  readonly result: CraftResult;
  /** The fee, in whole tokens, burnt. */
  readonly fee: number;
  /** What it made, in the stash. */
  readonly itemIds: readonly string[];
  readonly duplicate: boolean;
}

/** A fresh, unpredictable stream for one attempt. Tests hand in their own. */
export type RngSource = () => Rng;

const freshRng: RngSource = () => new Rng(BigInt(`0x${randomBytes(8).toString('hex')}`));

/** Whether `lines` is not a mixture the crucible takes at all. */
export function mixtureProblem(catalogue: Catalogue, lines: readonly RecipeLine[]): boolean {
  const rules = catalogue.crafting.rules;
  if (lines.length === 0 || lines.length > rules.maxLines) return true;
  const seen = new Set<string>();
  for (const line of lines) {
    if (seen.has(line.ingredient)) return true;
    seen.add(line.ingredient);
    if (
      !Number.isInteger(line.quantity) ||
      line.quantity < 1 ||
      line.quantity > rules.maxQuantity
    ) {
      return true;
    }
    const kind = catalogue.items.get(line.ingredient)?.kind;
    if (kind !== 'reagent' && kind !== 'trophy') return true;
  }
  return false;
}

/** What an attempt with `lines` costs, in whole tokens: the same whatever it turns out to be. */
export function feeOf(catalogue: Catalogue, lines: readonly RecipeLine[]): number {
  const rules = catalogue.crafting.rules;
  let fee = rules.feeBase;
  for (const line of lines) {
    const rarity = Math.max(0, catalogue.items.get(line.ingredient)?.fixedRarity ?? 0);
    fee += (rules.feePerRarity[rarity] ?? 0) * line.quantity;
  }
  return fee;
}

/** Whether `lines` holds the same ingredients as some recipe, in other quantities. */
export function nearMiss(catalogue: Catalogue, lines: readonly RecipeLine[]): boolean {
  const wanted = lines
    .map((line) => line.ingredient)
    .sort()
    .join(',');
  for (const recipe of catalogue.crafting.recipes.values()) {
    if (
      recipe.lines
        .map((line) => line.ingredient)
        .sort()
        .join(',') === wanted
    )
      return true;
  }
  return false;
}

/** How likely an exactly right mixture is to take, from what the stash knows of it. */
export function chanceOf(catalogue: Catalogue, hasBook: boolean, pages: number): number {
  if (hasBook) return 1;
  const rules = catalogue.crafting.rules;
  return Math.min(1, Math.max(0, rules.chanceUnknown + rules.chancePerPage * pages));
}

/**
 * Makes one attempt for `accountId` with `lines`. Idempotent through `key`: asking again with
 * the same key answers with the first attempt and charges nothing.
 */
export async function craft(
  db: Database,
  catalogue: Catalogue,
  decimals: number,
  accountId: string,
  lines: readonly RecipeLine[],
  key: string,
  random: RngSource = freshRng,
): Promise<CraftAttempt> {
  if (mixtureProblem(catalogue, lines)) throw new CraftRefused('invalid_mixture');
  return inTransaction(db, async (tx) => {
    // The purse is locked first: every attempt by this account passes through it, so two at
    // once, or a retry racing its original, are made one after the other.
    const purse = await playerPurse(tx, accountId);
    await tx.query(`SELECT id FROM purses WHERE id = $1 FOR UPDATE`, [purse]);
    const earlier = await tx.query<{
      id: string;
      result: CraftResult;
      fee: string;
      items: string[];
    }>(
      `SELECT id, result, fee::text AS fee, items FROM crafts
        WHERE account_id = $1 AND idempotency_key = $2`,
      [accountId, key],
    );
    const done = earlier.rows[0];
    if (done !== undefined) {
      return {
        id: done.id,
        result: done.result,
        fee: Number(BigInt(done.fee) / 10n ** BigInt(decimals)),
        itemIds: done.items,
        duplicate: true,
      };
    }

    const trophies = await lockStock(tx, catalogue, accountId, lines);
    const occupied = await stashOccupants(tx, catalogue, accountId);
    const [roomWidth, roomHeight] = catalogue.crafting.rules.room;
    if (firstFreeCell(occupied, roomWidth, roomHeight) === null) throw new CraftRefused('no_room');

    const recipe = catalogue.crafting.byMixture.get(mixtureKey(lines)) ?? null;
    if (recipe !== null && recipe.outcomeCap > 0) {
      const supply = await supplyOf(tx, craftKey(recipe));
      if (supply !== null && supply.minted >= supply.cap) throw new CraftRefused('made_out');
    }

    const id = randomUUID();
    const fee = feeOf(catalogue, lines);
    await chargeFee(tx, catalogue, decimals, purse, fee, `craft:${accountId}:${key}`, id);
    await useUp(tx, accountId, lines, trophies, id);

    const known =
      recipe === null ? { hasBook: false, pages: 0 } : await knowledge(tx, accountId, recipe);
    const chance = recipe === null ? 0 : chanceOf(catalogue, known.hasBook, known.pages);
    const rng = random();
    let result: CraftResult;
    let itemIds: string[] = [];
    if (recipe === null) {
      result = nearMiss(catalogue, lines) ? 'wrong_measure' : 'nothing_stirs';
    } else if (!rng.derive('takes').chance(chance)) {
      result = 'method_failed';
    } else {
      result = 'crafted';
      itemIds = await makeInto(tx, catalogue, accountId, recipe, rng.derive('make'), id, occupied);
    }

    await tx.query(
      `INSERT INTO crafts
           (id, account_id, idempotency_key, mixture, fee, recipe, knowledge, chance, result, items)
       VALUES ($1, $2, $3, $4::jsonb, $5::numeric, $6, $7, $8, $9, $10::uuid[])`,
      [
        id,
        accountId,
        key,
        JSON.stringify(lines),
        (BigInt(fee) * 10n ** BigInt(decimals)).toString(),
        recipe?.id ?? null,
        known.hasBook ? 'book' : known.pages > 0 ? 'pages' : 'none',
        chance,
        result,
        itemIds,
      ],
    );
    return { id, result, fee, itemIds, duplicate: false };
  });
}

/** Locks and checks every ingredient: the reagents in the wallet, the trophies in the stash.
 *  The trophies chosen to use, by ingredient. */
async function lockStock(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
  lines: readonly RecipeLine[],
): Promise<Map<string, string[]>> {
  const trophies = new Map<string, string[]>();
  for (const line of lines) {
    if (catalogue.items.get(line.ingredient)?.kind === 'trophy') {
      const { rows } = await tx.query<{ id: string }>(
        `SELECT id FROM items
          WHERE account_id = $1 AND location = 'stash' AND definition = $2
          ORDER BY minted_at, id LIMIT $3 FOR UPDATE`,
        [accountId, line.ingredient, line.quantity],
      );
      if (rows.length < line.quantity) throw new CraftRefused('not_enough');
      trophies.set(
        line.ingredient,
        rows.map((row) => row.id),
      );
      continue;
    }
    const { rows } = await tx.query<{ count: number }>(
      `SELECT count FROM reagent_wallets WHERE account_id = $1 AND reagent = $2 FOR UPDATE`,
      [accountId, line.ingredient],
    );
    if ((rows[0]?.count ?? 0) < line.quantity) throw new CraftRefused('not_enough');
  }
  return trophies;
}

async function stashOccupants(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
): Promise<Occupant[]> {
  const { rows } = await tx.query<{
    id: string;
    definition: string;
    stash_x: number;
    stash_y: number;
    rotated: boolean;
  }>(
    `SELECT id, definition, stash_x, stash_y, rotated FROM items
      WHERE account_id = $1 AND location = 'stash' FOR UPDATE`,
    [accountId],
  );
  return rows.map((row) => ({
    itemId: row.id,
    x: row.stash_x,
    y: row.stash_y,
    ...footprintOf(catalogue, row.definition, row.rotated),
  }));
}

/** Burns the fee, or the burn share of it with the rest to the treasury. */
async function chargeFee(
  tx: Transaction,
  catalogue: Catalogue,
  decimals: number,
  purse: string,
  fee: number,
  key: string,
  craftId: string,
): Promise<void> {
  const total = BigInt(fee) * 10n ** BigInt(decimals);
  const burnt = (total * BigInt(Math.round(catalogue.crafting.rules.burnShare * 10000))) / 10000n;
  try {
    if (burnt > 0n) {
      await recordIn(tx, {
        from: { purseId: purse },
        // Burnt at once, or waiting in burn_pending for the vault to burn it (decision 0050).
        to: await burnDestination(tx),
        amount: burnt.toString(),
        reason: 'craft',
        idempotencyKey: key,
        detail: { craft: craftId },
      });
    }
    if (total - burnt > 0n) {
      await recordIn(tx, {
        from: { purseId: purse },
        to: { purseId: await treasuryPurse(tx) },
        amount: (total - burnt).toString(),
        reason: 'craft',
        idempotencyKey: `${key}:treasury`,
        detail: { craft: craftId },
      });
    }
  } catch (error) {
    if (error instanceof InsufficientFunds) throw new CraftRefused('too_poor');
    throw error;
  }
}

/** Uses up what went in: reagents from the wallet, trophies out of the stash. */
async function useUp(
  tx: Transaction,
  accountId: string,
  lines: readonly RecipeLine[],
  trophies: ReadonlyMap<string, string[]>,
  craftId: string,
): Promise<void> {
  for (const line of lines) {
    const chosen = trophies.get(line.ingredient);
    if (chosen !== undefined) {
      await tx.query(
        `UPDATE items SET location = 'consumed', stash_x = NULL, stash_y = NULL, updated_at = now()
          WHERE id = ANY($1::uuid[])`,
        [chosen],
      );
      continue;
    }
    try {
      await changeReagent(
        tx,
        accountId,
        line.ingredient,
        -line.quantity,
        'craft',
        `craft:${craftId}`,
        {
          craft: craftId,
        },
      );
    } catch (error) {
      if (error instanceof ReagentShort) throw new CraftRefused('not_enough');
      throw error;
    }
  }
}

/** What the stash knows of `recipe`: its book, and how many different pages of it. */
async function knowledge(
  tx: Transaction,
  accountId: string,
  recipe: Recipe,
): Promise<{ hasBook: boolean; pages: number }> {
  const { rows } = await tx.query<{ definition: string }>(
    `SELECT DISTINCT definition FROM items
      WHERE account_id = $1 AND location = 'stash' AND definition = ANY($2::text[])`,
    [accountId, [recipe.book, ...recipe.pages]],
  );
  const held = new Set(rows.map((row) => row.definition));
  return {
    hasBook: held.has(recipe.book),
    pages: recipe.pages.filter((page) => held.has(page)).length,
  };
}

/** Makes what `recipe` makes, straight into the stash. A capped outcome is minted against its
 *  supply, numbered, or the attempt is refused and nothing of it happens. */
async function makeInto(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
  recipe: Recipe,
  rng: Rng,
  craftId: string,
  occupied: Occupant[],
): Promise<string[]> {
  let serial: number | null = null;
  if (recipe.outcomeCap > 0) {
    serial = await mintCopy(tx, craftKey(recipe), recipe.outcomeCap);
    if (serial === null) throw new CraftRefused('made_out');
  }
  const made: string[] = [];
  for (const item of rollCrafted(catalogue, recipe, rng)) {
    const size = footprintOf(catalogue, item.definition, false);
    const cell = firstFreeCell(occupied, size.width, size.height);
    if (cell === null) throw new CraftRefused('no_room');
    const { rows } = await tx.query<{ id: string }>(
      `INSERT INTO items
           (account_id, definition, rarity, quality, condition, affixes, charges_remaining,
            location, stash_x, stash_y, rotated, minted_from, serial, crafted_from)
       VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, 'stash', $8, $9, false, $10, $11, $12)
       RETURNING id`,
      [
        accountId,
        item.definition,
        item.rarity,
        item.quality,
        item.condition,
        JSON.stringify(item.affixes),
        item.charges,
        cell.x,
        cell.y,
        `craft:${craftId}`,
        serial,
        recipe.id,
      ],
    );
    const id = rows[0]?.id;
    if (id === undefined) throw new Error('crafted item insert returned nothing');
    occupied.push({ itemId: id, x: cell.x, y: cell.y, ...size });
    made.push(id);
  }
  return made;
}

async function playerPurse(tx: Transaction, accountId: string): Promise<string> {
  await tx.query(
    `INSERT INTO purses (asset, kind, account_id) VALUES ($1, 'player', $2) ON CONFLICT DO NOTHING`,
    [ASSET, accountId],
  );
  const { rows } = await tx.query<{ id: string }>(
    `SELECT id FROM purses WHERE asset = $1 AND account_id = $2`,
    [ASSET, accountId],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('could not open a purse');
  return id;
}

async function treasuryPurse(tx: Transaction): Promise<string> {
  const { rows } = await tx.query<{ id: string }>(
    `SELECT id FROM purses WHERE asset = $1 AND kind = 'treasury' AND account_id IS NULL`,
    [ASSET],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('no treasury purse');
  return id;
}
