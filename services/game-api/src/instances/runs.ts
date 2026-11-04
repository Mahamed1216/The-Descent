/**
 * Runs in instances, as their instance server reports them (decision 0055, milestone 11d of the
 * Phase 11 plan).
 *
 * Online, the game's rules now run on the instance server, and the service takes its word, under
 * the instance's own credential, for what happened: the floor as it was built, which source a
 * player opened, what they picked up or put down, and how their run ended. The player's machine
 * declares nothing at all, which is what closes T5 and T5a.
 *
 * What the service still keeps to itself:
 * - **What every source holds.** Rolled here from the instance's own loot seed, which nothing
 *   outside this service ever sees. The instance server can open each source once and mint
 *   nothing.
 * - **Who owns what.** An item is moved, never made: out of a source onto the floor, off the floor
 *   into somebody's run, out of a run onto the floor, home through the gate.
 * - **The limits.** A floor is checked against the most a floor of its biome holds, as a declared
 *   one is (decision 0036), in case an instance server is ever wrong.
 *
 * Loot lies on the floor until somebody picks it up, as offline, and a death leaves what it
 * forfeited lying where the player fell. What nobody took is settled when the instance ends:
 * insured items go home and the rest are lost.
 */

import { livingCharacterOf, type StoredCharacter } from '../characters/characters.js';
import { lowerAmmoAtEnd, mergeIntoCarried } from './arrows.js';
import type { Catalogue } from '../content/catalogue.js';
import { biomeForDepth } from '../content/catalogue.js';
import { Rng } from '../content/rng.js';
import type { ContractBook } from '../contracts/book.js';
import { mintFind } from '../crafting/supply.js';
import { countGame, markKiller, skullsOf, type Skulls } from '../parties/parties.js';
import { blocksOf } from '../chat/chat.js';
import { inTransaction, type Database, type Transaction } from '../db.js';
import {
  rollGold,
  rollGoldPile,
  rollItem,
  rollLoot,
  rollReagents,
  rollTreasure,
  type RolledItem,
} from '../items/roll.js';
import {
  checkFloor,
  type DeclaredSource,
  type FloorSource,
  type SourceKind,
} from '../runs/floors.js';
import { SAFE_BOX_CELLS } from '../runs/safe_box.js';
import {
  bankIntoStash,
  settleRunIn,
  type Outcome,
  type SettlementResult,
} from '../runs/settlement.js';
import {
  instanceRun,
  itemsById,
  ITEM_COLUMNS,
  openInstanceRuns,
  toItem,
  type ItemRow,
  type Run,
  type StoredItem,
} from '../runs/store.js';

export type InstanceRefusal =
  | 'no_run'
  | 'floor_refused'
  | 'floor_not_declared'
  | 'no_such_source'
  | 'already_claimed'
  | 'not_on_floor'
  | 'no_such_pile'
  | 'already_picked'
  | 'not_carried'
  | 'bound'
  | 'kit'
  | 'too_much'
  | 'no_biome_for_depth'
  // Arrows (decision 0070): what is not ammunition, more fallen than were loosed, and a bundle
  // that cannot go whole into the one named.
  | 'not_ammo'
  | 'too_many_arrows'
  | 'cannot_merge';

export class InstanceRefused extends Error {
  constructor(
    readonly code: InstanceRefusal,
    readonly detail: string = '',
  ) {
    super(code);
    this.name = 'InstanceRefused';
  }
}

/** A carried item, and whether it is in the safe box. */
export interface CarriedItem extends StoredItem {
  readonly inSafeBox: boolean;
}

/** What an instance server needs to stand a player's delver up. */
export interface Loadout {
  readonly run: Run;
  readonly items: readonly CarriedItem[];
  /** The organ fitted to their body, whose effects go down with them. */
  readonly organ: StoredItem | null;
  readonly username: string | null;
  /** The skulls they carry, shown beside their name (decision 0056). */
  readonly skulls: Skulls;
  /** Whom they have blocked: never heard or read by them (decision 0057). */
  readonly blocked: readonly string[];
  /** Their living character, whose class the instance server gives the delver (decision 0069). */
  readonly character: StoredCharacter | null;
}

/** The run [accountId] has open in [instanceId], and what it carries. */
export async function loadoutOf(
  db: Database,
  instanceId: string,
  accountId: string,
): Promise<Loadout> {
  const run = await instanceRun(db, instanceId, accountId);
  if (run === null) throw new InstanceRefused('no_run');
  const { rows } = await db.query<ItemRow & { in_safe_box: boolean }>(
    `SELECT ${ITEM_COLUMNS}, in_safe_box FROM items
      WHERE run_id = $1 AND location = 'run' ORDER BY minted_at, id`,
    [run.id],
  );
  const account = await db.query<{ installed_organ_item: string | null; username: string | null }>(
    'SELECT installed_organ_item, username FROM accounts WHERE id = $1',
    [accountId],
  );
  const organId = account.rows[0]?.installed_organ_item ?? null;
  const [organ] = organId === null ? [] : await itemsById(db, [organId]);
  return {
    run,
    items: rows.map((row) => ({ ...toItem(row), inSafeBox: row.in_safe_box })),
    organ: organ ?? null,
    username: account.rows[0]?.username ?? null,
    skulls: await skullsOf(db, accountId),
    blocked: (await blocksOf(db, accountId)).map((each) => each.accountId),
    character: await livingCharacterOf(db, accountId),
  };
}

/**
 * Keeps floor [depth] of [instanceId] as its instance server built it, once. Asked again, it
 * answers with what was kept the first time, whatever the second asking says.
 */
export async function declareInstanceFloor(
  db: Database,
  catalogue: Catalogue,
  instanceId: string,
  depth: number,
  sources: readonly DeclaredSource[],
): Promise<FloorSource[]> {
  const found = biomeForDepth(catalogue, depth);
  if (found === null) throw new InstanceRefused('no_biome_for_depth');
  const [biomeName, biome] = found;
  return inTransaction(db, async (tx) => {
    const existing = await tx.query(
      'SELECT 1 FROM instance_floors WHERE instance_id = $1 AND depth = $2',
      [instanceId, depth],
    );
    if (existing.rowCount === 0) {
      // The instance server built the floor itself; checked all the same, in case it is ever
      // wrong, against the same limits a declared floor is.
      const refusal = checkFloor(biome, sources);
      if (refusal !== null) throw new InstanceRefused('floor_refused', refusal);
      await tx.query(
        `INSERT INTO instance_floors (instance_id, depth, biome, source_count)
         VALUES ($1, $2, $3, $4)`,
        [instanceId, depth, biomeName, sources.length],
      );
      for (let index = 0; index < sources.length; index += 1) {
        const source = sources[index]!;
        const creature =
          source.kind === 'creature'
            ? biome.creatures.find((each) => each.id === source.creature)
            : undefined;
        await tx.query(
          `INSERT INTO instance_floor_sources
             (instance_id, depth, source_index, kind, loot_table, creature)
           VALUES ($1, $2, $3, $4, $5, $6)`,
          [
            instanceId,
            depth,
            index,
            source.kind,
            source.kind === 'gold'
              ? null
              : source.kind === 'container'
                ? (source.table ?? null)
                : (creature?.lootTable ?? null),
            source.kind === 'creature' ? (source.creature ?? null) : null,
          ],
        );
      }
    }
    const { rows } = await tx.query<{
      source_index: number;
      kind: SourceKind;
      loot_table: string | null;
      creature: string | null;
    }>(
      `SELECT source_index, kind, loot_table, creature FROM instance_floor_sources
        WHERE instance_id = $1 AND depth = $2 ORDER BY source_index`,
      [instanceId, depth],
    );
    return rows.map((row) => ({
      index: row.source_index,
      kind: row.kind,
      table: row.loot_table,
      creature: row.creature,
    }));
  });
}

/** What opening a source gave up. */
export interface InstanceClaim {
  /** Lying on the floor around the source now, for anybody to pick up. */
  readonly items: StoredItem[];
  /** Gold: in the opener's purse already for a pile on the floor, or tipped out as [pile]. */
  readonly gold: number;
  /** The name to pick the gold up by, when it was tipped out rather than taken. */
  readonly pile: string | null;
  /** Reagents, counted into the opener's run. */
  readonly reagents: Record<string, number>;
  readonly kind: SourceKind;
  /** True when the same player opened it already and nothing new was made. */
  readonly duplicate: boolean;
}

/**
 * Opens source [index] of floor [depth] for [accountId], the first to open it: rolls what it holds
 * from the instance's loot seed and lays its items on the floor. A pile of gold on the floor goes
 * straight into the opener's purse; a container's or a body's gold is tipped out beside it.
 */
export async function claimInstanceSource(
  db: Database,
  catalogue: Catalogue,
  instanceId: string,
  depth: number,
  index: number,
  accountId: string,
): Promise<InstanceClaim> {
  const { rows } = await db.query<{
    kind: SourceKind;
    loot_table: string | null;
    biome: string;
    loot_seed: string;
  }>(
    `SELECT s.kind, s.loot_table, f.biome, i.loot_seed::text AS loot_seed
       FROM instance_floor_sources s
       JOIN instance_floors f USING (instance_id, depth)
       JOIN instances i ON i.id = s.instance_id
      WHERE s.instance_id = $1 AND s.depth = $2 AND s.source_index = $3`,
    [instanceId, depth, index],
  );
  const source = rows[0];
  if (source === undefined) {
    const floor = await db.query(
      'SELECT 1 FROM instance_floors WHERE instance_id = $1 AND depth = $2',
      [instanceId, depth],
    );
    throw new InstanceRefused(floor.rowCount === 0 ? 'floor_not_declared' : 'no_such_source');
  }
  const biome = catalogue.biomes.get(source.biome);
  if (biome === undefined) throw new Error(`no biome ${source.biome}`);

  // Rolled before the transaction, because it is pure: the same instance, floor and source
  // always hold the same things, from a seed only this service knows.
  const seed = BigInt(source.loot_seed);
  const rng = new Rng(seed).derive(`loot:${depth}:${index}`);
  const table = source.loot_table;
  const items = table === null ? [] : rollLoot(catalogue, table, depth, rng);
  const gold =
    table === null
      ? rollGoldPile(biome, depth, rng.derive('pile'))
      : rollGold(catalogue, table, depth, rng.derive('gold'));
  const reagents =
    table === null
      ? new Map<string, number>()
      : rollReagents(catalogue, table, depth, rng.derive('reagent'));
  const floor = await db.query<{ loot_table: string | null }>(
    `SELECT loot_table FROM instance_floor_sources WHERE instance_id = $1 AND depth = $2
      ORDER BY source_index`,
    [instanceId, depth],
  );
  const treasure =
    rollTreasure(
      catalogue,
      depth,
      floor.rows.map((row) => row.loot_table),
      new Rng(seed).derive(`treasure:${depth}`),
    ).get(index) ?? [];
  const fallbackPage = rng
    .derive('library')
    .derive('fallback')
    .int(1, catalogue.crafting.rules.pages);
  const minted = mintedFrom(instanceId, depth, index);
  const pile = `claim:${depth}:${index}`;

  return inTransaction(db, async (tx) => {
    const run = await instanceRun(tx, instanceId, accountId, true);
    if (run === null) throw new InstanceRefused('no_run');
    const earlier = await tx.query<{
      account_id: string;
      gold: number;
      reagents: Record<string, number>;
    }>(
      `SELECT account_id, gold, reagents FROM instance_claims
        WHERE instance_id = $1 AND depth = $2 AND source_index = $3`,
      [instanceId, depth, index],
    );
    const before = earlier.rows[0];
    if (before !== undefined) {
      // The same player asking again, as a retry would: what it gave the first time.
      if (before.account_id !== accountId) throw new InstanceRefused('already_claimed');
      const { rows: made } = await tx.query<ItemRow>(
        `SELECT ${ITEM_COLUMNS} FROM items WHERE minted_from = $1 ORDER BY minted_at, id`,
        [minted],
      );
      return {
        items: made.map(toItem),
        gold: before.gold,
        pile: source.kind === 'gold' || before.gold === 0 ? null : pile,
        reagents: before.reagents,
        kind: source.kind,
        duplicate: true,
      };
    }
    const counted = Object.fromEntries(reagents);
    await tx.query(
      `INSERT INTO instance_claims
         (instance_id, depth, source_index, account_id, run_id, gold, reagents)
       VALUES ($1, $2, $3, $4, $5, $6, $7::jsonb)`,
      [instanceId, depth, index, accountId, run.id, gold, JSON.stringify(counted)],
    );
    const stored: StoredItem[] = [];
    for (const item of items) {
      stored.push(await insertFloorItem(tx, accountId, instanceId, item, minted));
    }
    // The floor's treasure, as a declared floor's is (decision 0042): a capped book or page is
    // minted against its supply, numbered, or gives way.
    for (const [place, find] of treasure.entries()) {
      if (find.kind === 'item') {
        stored.push(await insertFloorItem(tx, accountId, instanceId, find.item, minted));
        continue;
      }
      const copy = await mintFind(tx, find.recipe, find, fallbackPage);
      if (copy === null) continue;
      const rolled = rollItem(
        catalogue,
        copy.item,
        depth,
        [],
        rng.derive('library').derive(`item:${place}`),
      );
      stored.push(await insertFloorItem(tx, accountId, instanceId, rolled, minted, copy.serial));
    }
    for (const [reagent, count] of reagents) {
      await tx.query(
        `INSERT INTO run_reagents (run_id, reagent, count) VALUES ($1, $2, $3)
         ON CONFLICT (run_id, reagent) DO UPDATE SET count = run_reagents.count + EXCLUDED.count`,
        [run.id, reagent, count],
      );
    }
    let tipped: string | null = null;
    if (gold > 0 && source.kind === 'gold') {
      await tx.query('UPDATE runs SET gold = gold + $2 WHERE id = $1', [run.id, gold]);
    } else if (gold > 0) {
      await tx.query('INSERT INTO instance_gold (instance_id, pile, amount) VALUES ($1, $2, $3)', [
        instanceId,
        pile,
        gold,
      ]);
      tipped = pile;
    }
    return {
      items: stored,
      gold,
      pile: tipped,
      reagents: counted,
      kind: source.kind,
      duplicate: false,
    };
  });
}

/** Which claim minted an item: the instance, the floor and the source. */
function mintedFrom(instanceId: string, depth: number, index: number): string {
  return `loot:${depth}:${index}:${instanceId}`;
}

async function insertFloorItem(
  tx: Transaction,
  accountId: string,
  instanceId: string,
  item: RolledItem,
  minted: string,
  serial: number | null = null,
): Promise<StoredItem> {
  const { rows } = await tx.query<ItemRow>(
    `INSERT INTO items
         (account_id, definition, rarity, quality, condition, affixes,
          charges_remaining, location, dropped_in, minted_from, serial)
     VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, 'floor', $8, $9, $10)
     RETURNING ${ITEM_COLUMNS}`,
    [
      accountId,
      item.definition,
      item.rarity,
      item.quality,
      item.condition,
      JSON.stringify(item.affixes),
      item.charges,
      instanceId,
      minted,
      serial,
    ],
  );
  const stored = rows[0];
  if (stored === undefined) throw new Error('item insert returned nothing');
  return toItem(stored);
}

/**
 * [accountId] picks up [itemId] from the floor of [instanceId]: it is theirs now, carried in their
 * run. An insured item somebody else fell with is marked as looted by another, so its cover does
 * not send it home when the instance ends. Arrows gathered [into] a bundle carried go into it
 * whole, or are refused (decision 0070); the bundle that took them is answered.
 */
export async function pickUpItem(
  db: Database,
  instanceId: string,
  accountId: string,
  itemId: string,
  into: { readonly catalogue: Catalogue; readonly bundle: string } | null = null,
): Promise<StoredItem> {
  return inTransaction(db, async (tx) => {
    const run = await instanceRun(tx, instanceId, accountId, true);
    if (run === null) throw new InstanceRefused('no_run');
    const { rows } = await tx.query<{
      account_id: string;
      dropped_from_run: string | null;
      bound: boolean;
    }>(
      `SELECT account_id, dropped_from_run, bound FROM items
        WHERE id = $1 AND location = 'floor' AND dropped_in = $2 FOR UPDATE`,
      [itemId, instanceId],
    );
    const lying = rows[0];
    if (lying === undefined) throw new InstanceRefused('not_on_floor');
    // A bound item never changes hands (decision 0040). None should ever lie on a floor, since a
    // death sends them home and none can be put down; refused all the same.
    if (lying.bound && lying.account_id !== accountId) throw new InstanceRefused('bound');
    if (lying.dropped_from_run !== null && lying.account_id !== accountId) {
      await tx.query(
        `UPDATE insurance_policies SET looted_by_another = true
          WHERE item_id = $1 AND consumed_by_run = $2`,
        [itemId, lying.dropped_from_run],
      );
    }
    if (into !== null) {
      return mergeIntoCarried(tx, into.catalogue, run, instanceId, itemId, into.bundle);
    }
    const { rows: taken } = await tx.query<ItemRow>(
      `UPDATE items SET location = 'run', run_id = $2, account_id = $3, dropped_in = NULL,
                        dropped_from_run = NULL, in_safe_box = false, updated_at = now()
        WHERE id = $1
       RETURNING ${ITEM_COLUMNS}`,
      [itemId, run.id, accountId],
    );
    return toItem(taken[0]!);
  });
}

/** [accountId] picks up the gold a source tipped out as [pile], once. How much. */
export async function pickUpGold(
  db: Database,
  instanceId: string,
  accountId: string,
  pile: string,
): Promise<number> {
  return inTransaction(db, async (tx) => {
    const run = await instanceRun(tx, instanceId, accountId, true);
    if (run === null) throw new InstanceRefused('no_run');
    const { rows } = await tx.query<{ amount: number }>(
      `UPDATE instance_gold SET picked_by = $3, picked_at = now()
        WHERE instance_id = $1 AND pile = $2 AND picked_by IS NULL
       RETURNING amount`,
      [instanceId, pile, accountId],
    );
    const picked = rows[0];
    if (picked === undefined) {
      const known = await tx.query(
        'SELECT 1 FROM instance_gold WHERE instance_id = $1 AND pile = $2',
        [instanceId, pile],
      );
      throw new InstanceRefused(known.rowCount === 0 ? 'no_such_pile' : 'already_picked');
    }
    await tx.query('UPDATE runs SET gold = gold + $2 WHERE id = $1', [run.id, picked.amount]);
    return picked.amount;
  });
}

/** [accountId] puts [itemIds] down on the floor of [instanceId], for anybody to pick up. */
export async function dropItems(
  db: Database,
  instanceId: string,
  accountId: string,
  itemIds: readonly string[],
): Promise<string[]> {
  const unique = [...new Set(itemIds)];
  return inTransaction(db, async (tx) => {
    const run = await instanceRun(tx, instanceId, accountId, true);
    if (run === null) throw new InstanceRefused('no_run');
    const { rows } = await tx.query<{ id: string; bound: boolean; kit_of: string | null }>(
      `SELECT id, bound, kit_of FROM items
        WHERE id = ANY($1::uuid[]) AND run_id = $2 AND location = 'run' FOR UPDATE`,
      [unique, run.id],
    );
    if (rows.length !== unique.length) throw new InstanceRefused('not_carried');
    // Bound to its owner: it cannot be handed to anybody, and putting it down would.
    if (rows.some((row) => row.bound)) throw new InstanceRefused('bound');
    // A character's first kit is theirs alone: put down, someone else could carry it home.
    if (rows.some((row) => row.kit_of !== null)) throw new InstanceRefused('kit');
    await tx.query(
      `UPDATE items SET location = 'floor', run_id = NULL, in_safe_box = false, dropped_in = $2,
                        dropped_from_run = NULL, updated_at = now()
        WHERE id = ANY($1::uuid[])`,
      [unique, instanceId],
    );
    return unique;
  });
}

/** Something [accountId] carried was used up: drunk, broken in a lock. Gone, not erased. */
export async function useItem(
  db: Database,
  instanceId: string,
  accountId: string,
  itemId: string,
): Promise<void> {
  const used = await db.query(
    `UPDATE items SET location = 'lost', run_id = NULL, in_safe_box = false, updated_at = now()
      WHERE id = $1 AND location = 'run'
        AND run_id = (SELECT id FROM runs
                       WHERE instance_id = $2 AND account_id = $3 AND state = 'active')`,
    [itemId, instanceId, accountId],
  );
  if (used.rowCount === 0) throw new InstanceRefused('not_carried');
}

/** [accountId] goes a floor deeper in [instanceId]. The run as it is now. */
export async function descendInstanceRun(
  db: Database,
  instanceId: string,
  accountId: string,
): Promise<Run> {
  const updated = await db.query(
    `UPDATE runs SET depth = depth + 1
      WHERE instance_id = $1 AND account_id = $2 AND state = 'active' AND depth < 100`,
    [instanceId, accountId],
  );
  if (updated.rowCount === 0) throw new InstanceRefused('no_run');
  const run = await instanceRun(db, instanceId, accountId);
  if (run === null) throw new InstanceRefused('no_run');
  return run;
}

/** How a run in an instance ended, and what ended it. */
export interface Ending {
  readonly outcome: Outcome;
  /** What is in the safe box as the run ends, which comes home whatever happened. */
  readonly safeBox: readonly string[];
  /** The player whose blow killed them, or the creature, or neither. */
  readonly killer?: string | null;
  readonly creature?: string | null;
  readonly cause?: 'player' | 'creature' | 'trap' | 'abandoned' | 'other';
  /** Milestone 11e: whether the killing was unprovoked, and whether it was a betrayal. */
  readonly unprovoked?: boolean;
  readonly betrayal?: boolean;
  /** How many arrows each bundle shot from holds as the run ends (decision 0070). */
  readonly ammo?: Readonly<Record<string, number>>;
}

export interface InstanceSettlement extends SettlementResult {
  /** Whether the run had already been settled, so nothing was done. */
  readonly already: boolean;
  /** What the loss left lying where the player fell, in full, for the floor to show. */
  readonly droppedItems: readonly StoredItem[];
}

/**
 * Settles [accountId]'s run in [instanceId] as [ending] says: home through the gate, or lying
 * where they fell. A death is recorded with whoever or whatever caused it. Settling a settled run
 * does nothing, so the instance server may ask again.
 */
export async function settleInstanceRun(
  db: Database,
  catalogue: Catalogue,
  contracts: ContractBook | null,
  instanceId: string,
  accountId: string,
  ending: Ending,
  now: Date = new Date(),
): Promise<InstanceSettlement> {
  const result = await inTransaction(db, async (tx) => {
    const run = await instanceRun(tx, instanceId, accountId, true);
    if (run === null) return null;
    await lowerAmmoAtEnd(tx, catalogue, run, ending.ammo);
    await placeSafeBox(tx, catalogue, run.id, ending.safeBox);
    const settled = await settleRunIn(
      tx,
      catalogue,
      run,
      ending.outcome,
      contracts,
      now,
      ending.outcome === 'extracted' ? null : instanceId,
    );
    if (ending.outcome !== 'extracted') {
      await recordDeath(tx, instanceId, run, ending);
    }
    // A run that lasted long enough is a game, which the skulls its player carries count down by.
    const seconds = (now.getTime() - new Date(run.startedAt).getTime()) / 1000;
    await countGame(tx, run.accountId, run.id, seconds);
    return settled;
  });
  if (result === null) {
    return { ...NOTHING, already: true, droppedItems: [] };
  }
  return { ...result, already: false, droppedItems: await itemsById(db, result.dropped) };
}

const NOTHING: SettlementResult = {
  toStash: [],
  lost: [],
  returnedByInsurance: [],
  policiesUsed: [],
  chargesSpent: 0,
  protectedByRelic: false,
  noRoom: [],
  goldBanked: 0,
  reagentsBanked: {},
  contracts: [],
  dropped: [],
};

/**
 * Puts exactly [itemIds] in the run's safe box, by area as the safe box route does: four cells,
 * however they are arranged.
 */
async function placeSafeBox(
  tx: Transaction,
  catalogue: Catalogue,
  runId: string,
  itemIds: readonly string[],
): Promise<void> {
  const unique = [...new Set(itemIds)];
  const { rows } = await tx.query<{ id: string; definition: string }>(
    `SELECT id, definition FROM items
      WHERE id = ANY($1::uuid[]) AND run_id = $2 AND location = 'run' FOR UPDATE`,
    [unique, runId],
  );
  if (rows.length !== unique.length) throw new InstanceRefused('not_carried');
  let cells = 0;
  for (const row of rows) {
    const definition = catalogue.items.get(row.definition);
    if (definition === undefined) throw new InstanceRefused('not_carried');
    cells += definition.gridSize[0] * definition.gridSize[1];
  }
  if (cells > SAFE_BOX_CELLS) throw new InstanceRefused('too_much');
  await tx.query(
    `UPDATE items SET in_safe_box = (id = ANY($2::uuid[])), updated_at = now()
      WHERE run_id = $1 AND location = 'run'`,
    [runId, unique],
  );
}

async function recordDeath(
  tx: Transaction,
  instanceId: string,
  run: Run,
  ending: Ending,
): Promise<void> {
  const killer = ending.killer ?? null;
  const creature = killer === null ? (ending.creature ?? null) : null;
  const cause =
    killer !== null
      ? 'player'
      : creature !== null
        ? 'creature'
        : ending.outcome === 'abandoned'
          ? 'abandoned'
          : ending.cause === 'trap'
            ? 'trap'
            : 'other';
  const recorded = await tx.query(
    `INSERT INTO instance_kills
       (instance_id, victim, victim_run, outcome, killer, creature, cause, unprovoked, betrayal,
        depth)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
     ON CONFLICT (victim_run) DO NOTHING
     RETURNING id`,
    [
      instanceId,
      run.accountId,
      run.id,
      ending.outcome,
      killer,
      creature,
      cause,
      killer !== null && ending.unprovoked === true,
      killer !== null && ending.betrayal === true,
      run.depth,
    ],
  );
  // A player who killed unprovoked, or betrayed their own, carries a skull for it from now: shown
  // beside their name for their next games, set again rather than added to (decision 0056).
  if (killer !== null && recorded.rowCount !== 0) {
    const theirs = await instanceRun(tx, instanceId, killer);
    await markKiller(
      tx,
      killer,
      theirs?.id ?? null,
      ending.unprovoked === true,
      ending.betrayal === true,
    );
  }
}

/**
 * Closes a run that never began: everything it carried goes home, as if never packed, and the run
 * is cancelled rather than ended. For an instance that never started, and a player who never came
 * in before their ticket ran out.
 */
export async function cancelRun(db: Database, catalogue: Catalogue, run: Run): Promise<void> {
  await inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{ state: string }>(
      'SELECT state FROM runs WHERE id = $1 FOR UPDATE',
      [run.id],
    );
    if (rows[0]?.state !== 'active') return;
    const { rows: carried } = await tx.query<{ id: string }>(
      `SELECT id FROM items WHERE run_id = $1 AND location = 'run' FOR UPDATE`,
      [run.id],
    );
    await tx.query(`UPDATE runs SET state = 'cancelled', ended_at = now() WHERE id = $1`, [run.id]);
    // What does not fit stays with the run, as a settlement leaves it, rather than being lost.
    await bankIntoStash(
      tx,
      catalogue,
      run.accountId,
      carried.map((row) => row.id),
    );
  });
}

/**
 * Settles everything still open in [instanceId] as it ends:
 * - a run whose player came in and never left by the gate or by dying is abandoned, which is a
 *   death, and what it carried lies on the floor with everything else;
 * - a run whose player never came in is cancelled, its gear sent home;
 * - what lies on the floor and nobody took is settled: an insured item that fell with a death goes
 *   home under its cover, and the rest is lost.
 */
export async function sweepInstance(
  db: Database,
  catalogue: Catalogue,
  instanceId: string,
): Promise<{ abandoned: number; cancelled: number; returned: number; lost: number }> {
  let abandoned = 0;
  let cancelled = 0;
  for (const run of await openInstanceRuns(db, instanceId)) {
    const { rows } = await db.query<{ joined_at: Date | null }>(
      'SELECT joined_at FROM instance_seats WHERE instance_id = $1 AND account_id = $2',
      [instanceId, run.accountId],
    );
    if (rows[0]?.joined_at == null) {
      await cancelRun(db, catalogue, run);
      cancelled += 1;
      continue;
    }
    await settleInstanceRun(db, catalogue, null, instanceId, run.accountId, {
      outcome: 'abandoned',
      safeBox: await safeBoxOf(db, run.id),
      cause: 'abandoned',
    });
    abandoned += 1;
  }
  const settled = await inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{
      id: string;
      account_id: string;
      dropped_from_run: string | null;
      insured: boolean;
    }>(
      `SELECT i.id, i.account_id, i.dropped_from_run,
              EXISTS (SELECT 1 FROM insurance_policies p
                       WHERE p.item_id = i.id AND p.consumed_by_run = i.dropped_from_run
                         AND NOT p.looted_by_another) AS insured
         FROM items i
        WHERE i.dropped_in = $1 AND i.location = 'floor'
        ORDER BY i.minted_at, i.id
          FOR UPDATE OF i`,
      [instanceId],
    );
    const insured = rows.filter((row) => row.insured && row.dropped_from_run !== null);
    const rest = rows.filter((row) => !insured.includes(row));
    if (rest.length > 0) {
      await tx.query(
        `UPDATE items SET location = 'lost', dropped_in = NULL, updated_at = now()
          WHERE id = ANY($1::uuid[])`,
        [rest.map((row) => row.id)],
      );
    }
    // Home under cover: back with the run they fell from first, so anything the stash has no
    // room for stays there, as a settlement leaves it, rather than being lost.
    const byOwner = new Map<string, string[]>();
    for (const row of insured) {
      await tx.query(
        `UPDATE items SET location = 'run', run_id = dropped_from_run, dropped_in = NULL,
                          updated_at = now()
          WHERE id = $1`,
        [row.id],
      );
      byOwner.set(row.account_id, [...(byOwner.get(row.account_id) ?? []), row.id]);
    }
    for (const [owner, ids] of byOwner) await bankIntoStash(tx, catalogue, owner, ids);
    return { returned: insured.length, lost: rest.length };
  });
  return { abandoned, cancelled, ...settled };
}

async function safeBoxOf(db: Database, runId: string): Promise<string[]> {
  const { rows } = await db.query<{ id: string }>(
    `SELECT id FROM items WHERE run_id = $1 AND location = 'run' AND in_safe_box`,
    [runId],
  );
  return rows.map((row) => row.id);
}
