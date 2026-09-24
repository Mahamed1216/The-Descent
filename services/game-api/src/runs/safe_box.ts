/**
 * The two-by-two box a run can bank into without reaching the gate.
 *
 * Deliberately tiny, per `CarriedLoadout`: the design bible makes weight and
 * space the real currency of a run, and a generous safe box would answer the
 * extraction question before it was asked. Which is exactly why the server has
 * to own the bound. A client that can declare six items banked has turned the
 * only decision in the game off.
 *
 * The check is by area rather than by placement. The box is four cells and the
 * client arranges them; what matters to settlement is only how much is in
 * there, and refusing on area is a rule a client cannot satisfy by claiming a
 * different arrangement.
 */

import type { Catalogue } from '../content/catalogue.js';
import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';

/** Matching `CarriedLoadout.SAFE_BOX_WIDTH` and `SAFE_BOX_HEIGHT`. */
export const SAFE_BOX_WIDTH = 2;
export const SAFE_BOX_HEIGHT = 2;
export const SAFE_BOX_CELLS = SAFE_BOX_WIDTH * SAFE_BOX_HEIGHT;

export type SafeBoxRefusal = 'not_yours' | 'not_carried' | 'too_much';

export class SafeBoxRefused extends Error {
  constructor(readonly refusal: SafeBoxRefusal) {
    super(refusal);
    this.name = 'SafeBoxRefused';
  }
}

/**
 * Declares exactly what is in the safe box, replacing whatever was there.
 *
 * A set rather than an add, so the client's state and the server's cannot drift
 * into disagreeing about one item: whatever the client sends is what the box
 * holds afterwards, and anything omitted is back at risk.
 */
export async function setSafeBox(
  db: Database,
  catalogue: Catalogue,
  accountId: string,
  runId: string,
  itemIds: readonly string[],
): Promise<string[]> {
  const unique = [...new Set(itemIds)];

  return inTransaction(db, async (tx) => {
    const carried = await lockCarried(tx, accountId, runId);
    const byId = new Map(carried.map((row) => [row.id, row]));

    let cells = 0;
    for (const id of unique) {
      const row = byId.get(id);
      // One refusal for an item that is not theirs and one that is not on this
      // run, because neither answer should confirm the other exists.
      if (row === undefined) throw new SafeBoxRefused('not_carried');
      const definition = catalogue.items.get(row.definition);
      if (definition === undefined) throw new SafeBoxRefused('not_yours');
      cells += definition.gridSize[0] * definition.gridSize[1];
    }

    if (cells > SAFE_BOX_CELLS) throw new SafeBoxRefused('too_much');

    await tx.query(
      `UPDATE items SET in_safe_box = (id = ANY($2::uuid[])), updated_at = now()
        WHERE run_id = $1 AND location = 'run'`,
      [runId, unique],
    );
    return unique;
  });
}

async function lockCarried(
  tx: Transaction,
  accountId: string,
  runId: string,
): Promise<{ id: string; definition: string }[]> {
  const { rows } = await tx.query<{ id: string; definition: string }>(
    `SELECT i.id, i.definition FROM items i
       JOIN runs r ON r.id = i.run_id
      WHERE i.run_id = $1 AND i.location = 'run'
        AND i.account_id = $2 AND r.account_id = $2 AND r.state = 'active'
        FOR UPDATE OF i`,
    [runId, accountId],
  );
  return rows;
}
