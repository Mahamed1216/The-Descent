/**
 * Runs, items and claims: the only code that writes any of them.
 *
 * Every function here scopes by `accountId`. Not because a caller might forget
 * — they might — but because a query that does not mention the account is a
 * query that could return somebody else's sword, and the cheapest place to make
 * that impossible is the only place the rows are read.
 */

import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';
import { endCharacterIn } from '../characters/characters.js';
import type { Biome } from '../content/catalogue.js';
import { manifestSize, mintRunSeed } from './manifest.js';
import type { RolledItem } from '../items/roll.js';

/** How long a run may stay open before the sweeper closes it. */
export const RUN_LIFETIME_MINUTES = 180;

export type RunState = 'active' | 'extracted' | 'died' | 'abandoned' | 'cancelled';

export interface Run {
  readonly id: string;
  readonly accountId: string;
  readonly biome: string;
  readonly seed: bigint;
  readonly depth: number;
  readonly state: RunState;
  readonly manifestSize: number;
  readonly startedAt: string;
  readonly expiresAt: string;
  /**
   * What the client builds the floor's layout from. Public, unlike [seed]: knowing where the
   * rooms are tells nobody what anything holds, which the secret seed alone decides.
   */
  readonly layoutSeed: bigint;
  /** Gold picked up on this run, at risk until the gate. */
  readonly gold: number;
  /** The instance the run is in, when it is played among others; decision 0055. */
  readonly instanceId: string | null;
}

export interface StoredItem {
  readonly id: string;
  readonly definition: string;
  readonly rarity: number;
  readonly quality: number;
  readonly condition: number;
  readonly affixes: readonly string[];
  readonly chargesRemaining: number;
  readonly rerollCount: number;
  readonly location: ItemLocation;
  /** Which copy it is, for a thing that exists in a fixed number. Decision 0039. */
  readonly serial: number | null;
  /** The recipe it was made from at the crucible, or null for a thing found. */
  readonly craftedFrom: string | null;
  /** Bound to its owner; decision 0040. */
  readonly bound: boolean;
  /** The dye it is coloured with, or null. Cosmetic only. */
  readonly dye: string | null;
  /** The character it was given to as its first kit, or null; decision 0069. */
  readonly kitOf: string | null;
}

/** Where an item can be. 'floor' is lying in an instance; decision 0055. */
export type ItemLocation =
  'stash' | 'run' | 'lost' | 'sold' | 'consumed' | 'market' | 'body' | 'floor';

export class RunConflict extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'RunConflict';
  }
}

interface RunRow {
  id: string;
  account_id: string;
  biome: string;
  seed: string;
  depth: number;
  state: RunState;
  manifest_size: number;
  started_at: Date;
  expires_at: Date;
  layout_seed: string;
  gold: number;
  instance_id: string | null;
}

function toRun(row: RunRow): Run {
  return {
    id: row.id,
    accountId: row.account_id,
    biome: row.biome,
    // bigint comes back as a string from pg for int8; parsed here rather than
    // anywhere a Number could get hold of it.
    seed: BigInt(row.seed),
    depth: row.depth,
    state: row.state,
    manifestSize: row.manifest_size,
    startedAt: row.started_at.toISOString(),
    expiresAt: row.expires_at.toISOString(),
    layoutSeed: BigInt(row.layout_seed),
    gold: row.gold,
    instanceId: row.instance_id,
  };
}

const RUN_COLUMNS = `id, account_id, biome, seed::text AS seed, depth, state,
                     manifest_size, started_at, expires_at, layout_seed::text AS layout_seed, gold,
                     instance_id`;

/** Gear asked to be carried in that is not this account's, or not in its stash. */
export class CarryRefused extends Error {
  constructor(readonly itemIds: readonly string[]) {
    super(`cannot carry ${itemIds.length} item(s) that are not in this account's stash`);
    this.name = 'CarryRefused';
  }
}

/**
 * Starts a run.
 *
 * The seed, the id, the depth and the budget are all decided here. A client
 * that wants a better floor cannot ask for one, and a client that wants a
 * deeper one cannot claim to be on it.
 */
export async function startRun(
  db: Database,
  accountId: string,
  biomeName: string,
  biome: Biome,
  carry: readonly string[] = [],
): Promise<Run> {
  return inTransaction(db, (tx) => startRunIn(tx, accountId, biomeName, biome, carry, null));
}

/**
 * Starts a run inside [tx], in [instanceId] when it is played among others (decision 0055).
 * Everything [startRun] promises, and nothing is written unless all of it is.
 */
export async function startRunIn(
  tx: Transaction,
  accountId: string,
  biomeName: string,
  biome: Biome,
  carry: readonly string[],
  instanceId: string | null,
): Promise<Run> {
  const { rows } = await tx
    .query<RunRow>(
      `INSERT INTO runs (account_id, biome, seed, layout_seed, depth, manifest_size, expires_at,
                           instance_id)
       VALUES ($1, $2, $3, $4, 1, $5, now() + ($6 || ' minutes')::interval, $7)
       RETURNING ${RUN_COLUMNS}`,
      [
        accountId,
        biomeName,
        mintRunSeed().toString(),
        mintRunSeed().toString(),
        manifestSize(biome),
        RUN_LIFETIME_MINUTES,
        instanceId,
      ],
    )
    .catch((error: unknown) => {
      // The single-active-run index. Reported as a conflict rather than a 500,
      // because "you already have a run open" is an answer, not a fault.
      if (String(error).includes('runs_one_active_per_account')) {
        throw new RunConflict('a run is already open for this account');
      }
      throw error;
    });

  const run = rows[0];
  if (run === undefined) throw new Error('run insert returned nothing');

  // What the player packed, taken out of the stash and put at risk. Only their own, only
  // from the stash, every one or none: a run that started with half its gear would be a run
  // the player did not choose.
  if (carry.length > 0) {
    const moved = await tx.query<{ id: string }>(
      `UPDATE items SET location = 'run', run_id = $1, stash_x = NULL, stash_y = NULL,
                          updated_at = now()
          WHERE id = ANY($2::uuid[]) AND account_id = $3 AND location = 'stash'
          RETURNING id`,
      [run.id, carry, accountId],
    );
    if (moved.rows.length !== new Set(carry).size) {
      const found = new Set(moved.rows.map((row) => row.id));
      throw new CarryRefused(carry.filter((id) => !found.has(id)));
    }
  }
  return toRun(run);
}

/** The run this account currently has open, if any. */
export async function activeRun(db: Database, accountId: string): Promise<Run | null> {
  const { rows } = await db.query<RunRow>(
    `SELECT ${RUN_COLUMNS} FROM runs
      WHERE account_id = $1 AND state = 'active' AND expires_at > now()`,
    [accountId],
  );
  const run = rows[0];
  return run === undefined ? null : toRun(run);
}

/**
 * The run [accountId] has open in [instanceId], if any; locked for the rest of [db]'s transaction
 * when [lock] is set. Decision 0055.
 */
export async function instanceRun(
  db: Database | Transaction,
  instanceId: string,
  accountId: string,
  lock = false,
): Promise<Run | null> {
  const { rows } = await db.query<RunRow>(
    `SELECT ${RUN_COLUMNS} FROM runs
      WHERE instance_id = $1 AND account_id = $2 AND state = 'active'
      ${lock ? 'FOR UPDATE' : ''}`,
    [instanceId, accountId],
  );
  const run = rows[0];
  return run === undefined ? null : toRun(run);
}

/** Every run still open in [instanceId]. */
export async function openInstanceRuns(db: Database, instanceId: string): Promise<Run[]> {
  const { rows } = await db.query<RunRow>(
    `SELECT ${RUN_COLUMNS} FROM runs WHERE instance_id = $1 AND state = 'active'`,
    [instanceId],
  );
  return rows.map(toRun);
}

/** One run belonging to this account. Null covers "not theirs" and "not there"
 *  alike, so a caller cannot tell one from the other and neither can a player. */
export async function runFor(db: Database, accountId: string, runId: string): Promise<Run | null> {
  const { rows } = await db.query<RunRow>(
    `SELECT ${RUN_COLUMNS} FROM runs WHERE id = $1 AND account_id = $2`,
    [runId, accountId],
  );
  const run = rows[0];
  return run === undefined ? null : toRun(run);
}

/** Going deeper. The depth is the server's, so this is the only way it moves. */
export async function descend(db: Database, accountId: string, runId: string): Promise<Run | null> {
  const { rows } = await db.query<RunRow>(
    `UPDATE runs SET depth = depth + 1
      WHERE id = $1 AND account_id = $2 AND state = 'active' AND expires_at > now()
      RETURNING ${RUN_COLUMNS}`,
    [runId, accountId],
  );
  const run = rows[0];
  return run === undefined ? null : toRun(run);
}

/** Ends a run. Idempotent: ending an ended run returns it unchanged. */
export async function endRun(
  db: Database,
  accountId: string,
  runId: string,
  state: Exclude<RunState, 'active' | 'cancelled'>,
): Promise<Run | null> {
  const { rows } = await db.query<RunRow>(
    `UPDATE runs SET state = $3, ended_at = now()
      WHERE id = $1 AND account_id = $2 AND state = 'active'
      RETURNING ${RUN_COLUMNS}`,
    [runId, accountId, state],
  );
  const updated = rows[0];
  if (updated !== undefined) return toRun(updated);
  return runFor(db, accountId, runId);
}

/**
 * Closes runs nobody finished.
 *
 * The game has no "I quit": `RunOutcome.ABANDONED` exists and no production
 * code has ever passed it, so quitting mid-run settled nothing. Without this,
 * one abandoned run would also block every future one through the
 * single-active-run rule. Items carried are lost, which is what dying does and
 * what walking away from a dungeon should do.
 */
export async function sweepExpiredRuns(db: Database): Promise<number> {
  return inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{ id: string; account_id: string }>(
      // A run in an instance is its instance server's to settle, or its instance's end's: never
      // the clock's, which would take what it carries while its player still stands in the dark.
      `UPDATE runs SET state = 'abandoned', ended_at = now()
        WHERE state = 'active' AND expires_at <= now() AND instance_id IS NULL
        RETURNING id, account_id`,
    );
    if (rows.length === 0) return 0;

    await tx.query(
      `UPDATE items SET location = 'lost', run_id = NULL, updated_at = now()
        WHERE run_id = ANY($1::uuid[]) AND location = 'run'`,
      [rows.map((row) => row.id)],
    );
    // An abandoned run is a death, and its character dies with it; decision 0069.
    for (const row of rows) {
      await endCharacterIn(tx, row.account_id, row.id);
    }
    return rows.length;
  });
}

export async function itemsFromClaim(
  tx: Transaction,
  runId: string,
  depth: number,
  index: number,
): Promise<StoredItem[]> {
  const { rows } = await tx.query<ItemRow>(
    `SELECT ${ITEM_COLUMNS} FROM items
      WHERE run_id = $1 AND minted_from = $2
      ORDER BY minted_at, id`,
    [runId, mintedFrom(depth, index)],
  );
  return rows.map(toItem);
}

export interface ItemRow {
  id: string;
  definition: string;
  rarity: number;
  quality: number;
  condition: number;
  affixes: string[];
  charges_remaining: number;
  reroll_count: number;
  location: ItemLocation;
  serial: number | null;
  crafted_from: string | null;
  bound: boolean;
  dye: string | null;
  kit_of: string | null;
}

/** Which claim minted an item: the floor and the source. Before floors were part of a claim
 *  it was the source alone, which made the second floor's sources answer with the first's. */
function mintedFrom(depth: number, index: number): string {
  return `loot:${depth}:${index}`;
}

export const ITEM_COLUMNS = `id, definition, rarity, quality, condition, affixes,
                      charges_remaining, reroll_count, location, serial, crafted_from,
                      bound, dye, kit_of`;

export function toItem(row: ItemRow): StoredItem {
  return {
    id: row.id,
    definition: row.definition,
    rarity: row.rarity,
    quality: row.quality,
    condition: row.condition,
    affixes: row.affixes,
    chargesRemaining: row.charges_remaining,
    rerollCount: row.reroll_count,
    location: row.location,
    serial: row.serial,
    craftedFrom: row.crafted_from,
    bound: row.bound,
    dye: row.dye,
    kitOf: row.kit_of ?? null,
  };
}

/**
 * Writes one minted item.
 *
 * `minted_from` records which claim produced it, which is what lets a repeated
 * claim find the rows it made the first time instead of minting a second set.
 */
export async function insertItem(
  tx: Transaction,
  accountId: string,
  runId: string,
  item: RolledItem,
  depth: number,
  claimIndex: number,
  serial: number | null = null,
): Promise<StoredItem> {
  const { rows } = await tx.query<ItemRow>(
    `INSERT INTO items
         (account_id, definition, rarity, quality, condition, affixes,
          charges_remaining, location, run_id, minted_from, serial)
     VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, 'run', $8, $9, $10)
     RETURNING ${ITEM_COLUMNS}`,
    [
      accountId,
      item.definition,
      item.rarity,
      item.quality,
      item.condition,
      JSON.stringify(item.affixes),
      item.charges,
      runId,
      mintedFrom(depth, claimIndex),
      serial,
    ],
  );
  const stored = rows[0];
  if (stored === undefined) throw new Error('item insert returned nothing');
  return toItem(stored);
}

/** The items called `ids`, in the order asked for. */
export async function itemsById(
  db: Database | Transaction,
  ids: readonly string[],
): Promise<StoredItem[]> {
  if (ids.length === 0) return [];
  const { rows } = await db.query<ItemRow>(
    `SELECT ${ITEM_COLUMNS} FROM items WHERE id = ANY($1::uuid[])`,
    [ids],
  );
  const byId = new Map(rows.map((row) => [row.id, toItem(row)]));
  return ids.flatMap((id) => {
    const item = byId.get(id);
    return item === undefined ? [] : [item];
  });
}

/** Everything this account is carrying on a run. */
export async function runItems(db: Database, runId: string): Promise<StoredItem[]> {
  const { rows } = await db.query<ItemRow>(
    `SELECT ${ITEM_COLUMNS} FROM items WHERE run_id = $1 AND location = 'run' ORDER BY minted_at`,
    [runId],
  );
  return rows.map(toItem);
}

/** Everything in this account's stash. */
export async function stashItems(db: Database, accountId: string): Promise<StoredItem[]> {
  const { rows } = await db.query<ItemRow>(
    `SELECT ${ITEM_COLUMNS} FROM items
      WHERE account_id = $1 AND location = 'stash' ORDER BY stash_y, stash_x`,
    [accountId],
  );
  return rows.map(toItem);
}
