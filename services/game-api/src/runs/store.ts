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
import type { Biome, Catalogue } from '../content/catalogue.js';
import { lootAt, manifestSize, mintRunSeed } from './manifest.js';
import type { RolledItem } from '../items/roll.js';

/** How long a run may stay open before the sweeper closes it. */
export const RUN_LIFETIME_MINUTES = 180;

export type RunState = 'active' | 'extracted' | 'died' | 'abandoned';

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
  readonly location: 'stash' | 'run' | 'lost';
}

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
  };
}

const RUN_COLUMNS = `id, account_id, biome, seed::text AS seed, depth, state,
                     manifest_size, started_at, expires_at`;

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
): Promise<Run> {
  const { rows } = await db
    .query<RunRow>(
      `INSERT INTO runs (account_id, biome, seed, depth, manifest_size, expires_at)
     VALUES ($1, $2, $3, 1, $4, now() + ($5 || ' minutes')::interval)
     RETURNING ${RUN_COLUMNS}`,
      [accountId, biomeName, mintRunSeed().toString(), manifestSize(biome), RUN_LIFETIME_MINUTES],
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
  state: Exclude<RunState, 'active'>,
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
    const { rows } = await tx.query<{ id: string }>(
      `UPDATE runs SET state = 'abandoned', ended_at = now()
        WHERE state = 'active' AND expires_at <= now()
        RETURNING id`,
    );
    if (rows.length === 0) return 0;

    await tx.query(
      `UPDATE items SET location = 'lost', run_id = NULL, updated_at = now()
        WHERE run_id = ANY($1::uuid[]) AND location = 'run'`,
      [rows.map((row) => row.id)],
    );
    return rows.length;
  });
}

export interface ClaimResult {
  readonly items: StoredItem[];
  /** True when this index had already been claimed and nothing new was minted. */
  readonly wasDuplicate: boolean;
  readonly kind: 'container' | 'creature';
}

/**
 * Opens one of a run's loot sources.
 *
 * Idempotent by `(run_id, claim_index)`: asking twice mints once and the second
 * answer is the first one. That matters more here than anywhere else in the
 * service, because a retry after a dropped connection is otherwise a duplicated
 * Legendary.
 */
export async function claimLoot(
  db: Database,
  catalogue: Catalogue,
  run: Run,
  biome: Biome,
  index: number,
): Promise<ClaimResult> {
  // Rolled outside the transaction because it is pure and reads nothing. The
  // same call made again tomorrow produces the same items.
  const { source, items: rolled } = lootAt(catalogue, biome, run.seed, run.depth, index);

  return inTransaction(db, async (tx) => {
    const claimed = await tx.query(
      `INSERT INTO run_loot_claims (run_id, claim_index) VALUES ($1, $2)
       ON CONFLICT (run_id, claim_index) DO NOTHING
       RETURNING claim_index`,
      [run.id, index],
    );

    if (claimed.rowCount === 0) {
      return {
        items: await itemsFromClaim(tx, run.id, index),
        wasDuplicate: true,
        kind: source.kind,
      };
    }

    const stored: StoredItem[] = [];
    for (const item of rolled) {
      stored.push(await insertItem(tx, run.accountId, run.id, item, index));
    }
    return { items: stored, wasDuplicate: false, kind: source.kind };
  });
}

/**
 * The items a repeated claim already produced.
 *
 * Read back rather than re-rolled, so the second answer is the same rows the
 * first one created rather than an equal-looking set of new ones.
 */
async function itemsFromClaim(
  tx: Transaction,
  runId: string,
  index: number,
): Promise<StoredItem[]> {
  const { rows } = await tx.query<ItemRow>(
    `SELECT ${ITEM_COLUMNS} FROM items
      WHERE run_id = $1 AND minted_from = $2
      ORDER BY minted_at, id`,
    [runId, `loot:${index}`],
  );
  return rows.map(toItem);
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
  location: 'stash' | 'run' | 'lost';
}

const ITEM_COLUMNS = `id, definition, rarity, quality, condition, affixes,
                      charges_remaining, reroll_count, location`;

function toItem(row: ItemRow): StoredItem {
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
  };
}

/**
 * Writes one minted item.
 *
 * `minted_from` records which claim produced it, which is what lets a repeated
 * claim find the rows it made the first time instead of minting a second set.
 */
async function insertItem(
  tx: Transaction,
  accountId: string,
  runId: string,
  item: RolledItem,
  claimIndex: number,
): Promise<StoredItem> {
  const { rows } = await tx.query<ItemRow>(
    `INSERT INTO items
         (account_id, definition, rarity, quality, condition, affixes,
          charges_remaining, location, run_id, minted_from)
     VALUES ($1, $2, $3, $4, $5, $6::jsonb, $7, 'run', $8, $9)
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
      `loot:${claimIndex}`,
    ],
  );
  const stored = rows[0];
  if (stored === undefined) throw new Error('item insert returned nothing');
  return toItem(stored);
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
