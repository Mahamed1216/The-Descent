/**
 * Reagents on the server: counted, never minted as items, like gold. Decision 0039.
 *
 * A wallet per account holds the count of each, and an append-only record holds every change
 * and why: banked through the gate, or put into the crucible. Keyed, so a retry changes
 * nothing.
 */

import type { Database, Transaction } from '../db.js';

export class ReagentShort extends Error {
  constructor(readonly reagent: string) {
    super('not_enough');
    this.name = 'ReagentShort';
  }
}

/** This account's reagents at home, by id. */
export async function reagentsOf(
  db: Database | Transaction,
  accountId: string,
): Promise<Record<string, number>> {
  const { rows } = await db.query<{ reagent: string; count: number }>(
    `SELECT reagent, count FROM reagent_wallets WHERE account_id = $1 AND count > 0`,
    [accountId],
  );
  return Object.fromEntries(rows.map((row) => [row.reagent, row.count]));
}

/**
 * Moves this account's count of `reagent` by `delta` and records why. Refuses to go below
 * nothing, throwing [ReagentShort]. With a key already recorded for this reagent, changes
 * nothing and returns false.
 */
export async function changeReagent(
  tx: Transaction,
  accountId: string,
  reagent: string,
  delta: number,
  reason: string,
  key: string,
  detail: Record<string, unknown> = {},
): Promise<boolean> {
  if (delta === 0) return false;
  const recorded = await tx.query(
    `INSERT INTO reagent_entries (account_id, reagent, delta, reason, idempotency_key, detail)
     VALUES ($1, $2, $3, $4, $5, $6::jsonb)
     ON CONFLICT (idempotency_key, reagent) DO NOTHING
     RETURNING id`,
    [accountId, reagent, delta, reason, key, JSON.stringify(detail)],
  );
  if (recorded.rowCount === 0) return false;
  if (delta > 0) {
    await tx.query(
      `INSERT INTO reagent_wallets (account_id, reagent, count) VALUES ($1, $2, $3)
       ON CONFLICT (account_id, reagent) DO UPDATE
          SET count = reagent_wallets.count + EXCLUDED.count, updated_at = now()`,
      [accountId, reagent, delta],
    );
    return true;
  }
  const taken = await tx.query(
    `UPDATE reagent_wallets SET count = count + $3, updated_at = now()
      WHERE account_id = $1 AND reagent = $2 AND count >= $4`,
    [accountId, reagent, delta, -delta],
  );
  if (taken.rowCount === 0) throw new ReagentShort(reagent);
  return true;
}

/** Banks everything run `runId` carried into the wallet at home. What was banked, by id. */
export async function bankRunReagents(
  tx: Transaction,
  accountId: string,
  runId: string,
): Promise<Record<string, number>> {
  const { rows } = await tx.query<{ reagent: string; count: number }>(
    `SELECT reagent, count FROM run_reagents WHERE run_id = $1 ORDER BY reagent`,
    [runId],
  );
  const banked: Record<string, number> = {};
  for (const row of rows) {
    if (
      await changeReagent(tx, accountId, row.reagent, row.count, 'run', `run:${runId}`, { runId })
    ) {
      banked[row.reagent] = row.count;
    }
  }
  return banked;
}
