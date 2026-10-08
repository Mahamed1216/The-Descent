/**
 * What a settled run did, and how far it moved each contract on the board.
 *
 * Called from inside the settlement's own transaction and only for an extraction, so a run
 * counts once (settling a settled run does nothing) and a death counts for nothing: the
 * contract pays for proof brought home. Everything here is read from rows the server wrote
 * itself (the floors declared, the sources claimed, the items banked), never from the client.
 */

import type { Transaction } from '../db.js';
import { targetOf, type Cadence, type ContractBook, type Goal } from './book.js';
import { boardFor, periodOf } from './board.js';

/** What one extracted run did. */
export interface RunFacts {
  /** The deepest floor reached. */
  readonly depth: number;
  /** Every biome the run declared a floor in. */
  readonly biomes: ReadonlySet<string>;
  /** Bodies searched, by creature: a kill counts when its body is searched. */
  readonly slain: ReadonlyMap<string, number>;
  /** Containers searched. */
  readonly opened: number;
  /** The rarity of every item found on this run and banked by it. */
  readonly finds: readonly number[];
}

/** One contract moved by a run, for the outcome screen. */
export interface ContractAdvance {
  readonly id: string;
  readonly title: string;
  readonly cadence: Cadence;
  readonly period: string;
  readonly progress: number;
  readonly target: number;
  /** True when this run is the one that finished it: a finished contract is not moved. */
  readonly completed: boolean;
}

/** Reads what run `runId` did. `banked` is the items its settlement brought home. */
export async function factsOf(
  tx: Transaction,
  runId: string,
  banked: readonly string[],
): Promise<RunFacts> {
  const { rows: runRows } = await tx.query<{
    depth: number;
    started_at: Date;
    instance_id: string | null;
  }>(`SELECT depth, started_at, instance_id FROM runs WHERE id = $1`, [runId]);
  const run = runRows[0];
  if (run === undefined) throw new Error(`no run ${runId}`);

  // A run in an instance (decision 0055) went down the instance's floors as far as it reached,
  // and opened what its instance server says it opened.
  const { rows: biomeRows } = await tx.query<{ biome: string }>(
    run.instance_id === null
      ? `SELECT DISTINCT biome FROM run_floors WHERE run_id = $1`
      : `SELECT DISTINCT biome FROM instance_floors WHERE instance_id = $1 AND depth <= $2`,
    run.instance_id === null ? [runId] : [run.instance_id, run.depth],
  );
  const { rows: claimRows } = await tx.query<{ kind: string; creature: string | null; n: string }>(
    run.instance_id === null
      ? `SELECT s.kind, s.creature, count(*)::text AS n
           FROM run_loot_claims c
           JOIN run_floor_sources s
             ON s.run_id = c.run_id AND s.depth = c.depth AND s.source_index = c.claim_index
          WHERE c.run_id = $1 AND s.kind IN ('container', 'creature')
          GROUP BY s.kind, s.creature`
      : `SELECT s.kind, s.creature, count(*)::text AS n
           FROM instance_claims c
           JOIN instance_floor_sources s USING (instance_id, depth, source_index)
          WHERE c.run_id = $1 AND s.kind IN ('container', 'creature')
          GROUP BY s.kind, s.creature`,
    [runId],
  );
  // Found on this run: minted by one of its claims, which is after it started. What was
  // carried in was minted before, by an earlier run or the quartermaster.
  const { rows: findRows } = await tx.query<{ rarity: number }>(
    `SELECT rarity FROM items
      WHERE id = ANY($1::uuid[]) AND minted_from LIKE 'loot:%' AND minted_at >= $2`,
    [banked, run.started_at],
  );

  const slain = new Map<string, number>();
  let opened = 0;
  for (const row of claimRows) {
    if (row.kind === 'container') opened += Number(row.n);
    else if (row.creature !== null) slain.set(row.creature, Number(row.n));
  }
  return {
    depth: run.depth,
    biomes: new Set(biomeRows.map((row) => row.biome)),
    slain,
    opened,
    finds: findRows.map((row) => row.rarity),
  };
}

/** How much one extracted run moves a goal. */
export function advanceOf(goal: Goal, facts: RunFacts): number {
  if (goal.min_depth !== undefined && facts.depth < goal.min_depth) return 0;
  switch (goal.kind) {
    case 'slay':
      return goal.creatures.reduce((sum, id) => sum + (facts.slain.get(id) ?? 0), 0);
    case 'reach':
      return facts.depth >= goal.depth ? 1 : 0;
    case 'explore':
      return facts.biomes.has(goal.biome) ? 1 : 0;
    case 'open':
      return facts.opened;
    case 'extract':
      return 1;
    case 'find':
      return facts.finds.filter((rarity) => rarity >= goal.rarity).length;
  }
}

/** Moves every contract on today's and this week's boards by what the run did. */
export async function creditRun(
  tx: Transaction,
  book: ContractBook,
  accountId: string,
  facts: RunFacts,
  now: Date,
): Promise<ContractAdvance[]> {
  const advances: ContractAdvance[] = [];
  for (const cadence of ['daily', 'weekly'] as const) {
    const period = periodOf(cadence, now);
    for (const contract of boardFor(book, cadence, period)) {
      const add = advanceOf(contract.goal, facts);
      if (add <= 0) continue;
      const target = targetOf(contract.goal);
      const { rows: before } = await tx.query<{ progress: number }>(
        `SELECT progress FROM contract_progress
          WHERE account_id = $1 AND contract = $2 AND period = $3 FOR UPDATE`,
        [accountId, contract.id, period],
      );
      const was = before[0]?.progress ?? 0;
      if (was >= target) continue;
      // A single-run goal keeps the best run; any other adds runs together.
      const progress = Math.min(
        target,
        contract.goal.single_run === true ? Math.max(was, add) : was + add,
      );
      if (progress === was) continue;
      await tx.query(
        `INSERT INTO contract_progress
             (account_id, contract, period, progress, target, completed_at)
         VALUES ($1, $2, $3, $4::integer, $5::integer, CASE WHEN $4::integer >= $5::integer THEN now() END)
         ON CONFLICT (account_id, contract, period) DO UPDATE
            SET progress = EXCLUDED.progress,
                completed_at = EXCLUDED.completed_at,
                updated_at = now()`,
        [accountId, contract.id, period, progress, target],
      );
      advances.push({
        id: contract.id,
        title: contract.title,
        cadence,
        period,
        progress,
        target,
        completed: progress >= target,
      });
    }
  }
  return advances;
}
