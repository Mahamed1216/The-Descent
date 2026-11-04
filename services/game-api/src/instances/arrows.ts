/**
 * Arrows in an instance (decision 0070, milestone 13b of the Phase 13 plan).
 *
 * A bundle of arrows is one item whose `charges_remaining` is how many arrows it holds, up to its
 * stack. The instance server decides every shot; the service keeps the count honest:
 *
 * - **Spent.** The instance server says how many a bundle a player carries holds now. The count is
 *   only ever lowered, so a word that arrives late or twice changes nothing it should not. What
 *   it falls by is added to the run's arrows spent, and a bundle spent to nothing is consumed.
 * - **Fallen.** About a third of the arrows loosed fall whole. The instance server asks for them to
 *   be laid on its floor, as a bundle of their own or added to one lying close by, and the service
 *   lays no more than the run has loosed and not yet had laid again.
 * - **Gathered.** A bundle picked up into one carried with room for all of it is merged into it,
 *   whole, never split: it is consumed and says which bundle took its arrows.
 *
 * A word about the end of a run comes with the settlement (its `ammo`), applied the same way in
 * the same transaction, so a run never settles on a count a second out of date.
 */

import { chargesWhenMade, type Catalogue } from '../content/catalogue.js';
import { inTransaction, type Database, type Transaction } from '../db.js';
import {
  instanceRun,
  ITEM_COLUMNS,
  toItem,
  type ItemRow,
  type Run,
  type StoredItem,
} from '../runs/store.js';
import { InstanceRefused } from './runs.js';

/** The bundle [itemId] that [run]'s player carries holds [remaining] now, if that is fewer: what
 *  it fell by is spent. The bundle as it is afterwards, or null when it was spent to nothing. */
export async function lowerAmmo(
  tx: Transaction,
  catalogue: Catalogue,
  run: Run,
  itemId: string,
  remaining: number,
): Promise<StoredItem | null> {
  const { rows } = await tx.query<ItemRow>(
    `SELECT ${ITEM_COLUMNS} FROM items
      WHERE id = $1 AND run_id = $2 AND location = 'run' FOR UPDATE`,
    [itemId, run.id],
  );
  const held = rows[0];
  if (held === undefined) throw new InstanceRefused('not_carried');
  if (catalogue.items.get(held.definition)?.kind !== 'ammo') throw new InstanceRefused('not_ammo');
  const left = Math.max(0, Math.trunc(remaining));
  if (left >= held.charges_remaining) return toItem(held);
  await tx.query('UPDATE runs SET ammo_spent = ammo_spent + $2 WHERE id = $1', [
    run.id,
    held.charges_remaining - left,
  ]);
  if (left === 0) {
    await tx.query(
      `UPDATE items SET location = 'consumed', run_id = NULL, in_safe_box = false,
                        charges_remaining = 0, updated_at = now()
        WHERE id = $1`,
      [itemId],
    );
    return null;
  }
  const { rows: lowered } = await tx.query<ItemRow>(
    `UPDATE items SET charges_remaining = $2, updated_at = now() WHERE id = $1
     RETURNING ${ITEM_COLUMNS}`,
    [itemId, left],
  );
  return toItem(lowered[0]!);
}

/** [accountId]'s bundle [itemId] in [instanceId] holds [remaining] now; see [lowerAmmo]. */
export async function spendAmmo(
  db: Database,
  catalogue: Catalogue,
  instanceId: string,
  accountId: string,
  itemId: string,
  remaining: number,
): Promise<StoredItem | null> {
  return inTransaction(db, async (tx) => {
    const run = await instanceRun(tx, instanceId, accountId, true);
    if (run === null) throw new InstanceRefused('no_run');
    return lowerAmmo(tx, catalogue, run, itemId, remaining);
  });
}

/** Every bundle the ending of [run] says the count of, lowered as [lowerAmmo] lowers one. */
export async function lowerAmmoAtEnd(
  tx: Transaction,
  catalogue: Catalogue,
  run: Run,
  counts: Readonly<Record<string, number>> | undefined,
): Promise<void> {
  for (const [itemId, remaining] of Object.entries(counts ?? {})) {
    try {
      await lowerAmmo(tx, catalogue, run, itemId, remaining);
    } catch (error) {
      // A bundle no longer carried (dropped, or never theirs) has nothing to settle.
      if (!(error instanceof InstanceRefused)) throw error;
    }
  }
}

/**
 * [count] arrows of [definition] that [accountId] loosed in [instanceId] fell whole: laid on its
 * floor as a bundle of their own, or added to the bundle [into] lying there if it is the same
 * arrows with room for them. Never more than the run has loosed and not yet had laid again.
 */
export async function layFallenArrows(
  db: Database,
  catalogue: Catalogue,
  instanceId: string,
  accountId: string,
  definition: string,
  count: number,
  into: string | null,
): Promise<StoredItem> {
  const ammo = catalogue.items.get(definition);
  if (ammo?.kind !== 'ammo') throw new InstanceRefused('not_ammo');
  const stack = chargesWhenMade(ammo);
  return inTransaction(db, async (tx) => {
    const run = await instanceRun(tx, instanceId, accountId, true);
    if (run === null) throw new InstanceRefused('no_run');
    const { rows: counted } = await tx.query<{ ammo_spent: number; ammo_fallen: number }>(
      'SELECT ammo_spent, ammo_fallen FROM runs WHERE id = $1',
      [run.id],
    );
    const tally = counted[0]!;
    if (tally.ammo_fallen + count > tally.ammo_spent) throw new InstanceRefused('too_many_arrows');
    await tx.query('UPDATE runs SET ammo_fallen = ammo_fallen + $2 WHERE id = $1', [run.id, count]);
    if (into !== null) {
      const { rows: added } = await tx.query<ItemRow>(
        `UPDATE items SET charges_remaining = charges_remaining + $3, updated_at = now()
          WHERE id = $1 AND location = 'floor' AND dropped_in = $2 AND definition = $4
            AND kit_of IS NULL AND charges_remaining + $3 <= $5
         RETURNING ${ITEM_COLUMNS}`,
        [into, instanceId, count, definition, stack],
      );
      if (added[0] !== undefined) return toItem(added[0]);
    }
    const { rows: laid } = await tx.query<ItemRow>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                          charges_remaining, location, dropped_in, minted_from)
       VALUES ($1, $2, 1, 0.5, 1, '[]'::jsonb, $3, 'floor', $4, $5)
       RETURNING ${ITEM_COLUMNS}`,
      [accountId, definition, count, instanceId, `fallen:${run.id}:${tally.ammo_fallen}`],
    );
    return toItem(laid[0]!);
  });
}

/**
 * Merges the bundle [lyingId], being picked up from the floor of [instanceId], into the bundle
 * [into] that [run]'s player carries: whole, when they are the same arrows, both kit of the same
 * character or neither, and there is room for every arrow. The bundle that took them.
 */
export async function mergeIntoCarried(
  tx: Transaction,
  catalogue: Catalogue,
  run: Run,
  instanceId: string,
  lyingId: string,
  into: string,
): Promise<StoredItem> {
  const { rows } = await tx.query<ItemRow & { location: string; dropped_in: string | null }>(
    `SELECT ${ITEM_COLUMNS}, dropped_in FROM items
      WHERE (id = $1 AND location = 'floor' AND dropped_in = $3)
         OR (id = $2 AND location = 'run' AND run_id = $4)
      FOR UPDATE`,
    [lyingId, into, instanceId, run.id],
  );
  const lying = rows.find((row) => row.id === lyingId);
  const carried = rows.find((row) => row.id === into);
  if (lying === undefined) throw new InstanceRefused('not_on_floor');
  const ammo = catalogue.items.get(lying.definition);
  if (
    carried === undefined ||
    ammo?.kind !== 'ammo' ||
    carried.definition !== lying.definition ||
    carried.kit_of !== lying.kit_of ||
    carried.charges_remaining + lying.charges_remaining > chargesWhenMade(ammo)
  ) {
    throw new InstanceRefused('cannot_merge');
  }
  await tx.query(
    `UPDATE items SET location = 'consumed', dropped_in = NULL, merged_into = $2,
                      updated_at = now()
      WHERE id = $1`,
    [lyingId, into],
  );
  const { rows: merged } = await tx.query<ItemRow>(
    `UPDATE items SET charges_remaining = charges_remaining + $2, updated_at = now()
      WHERE id = $1
     RETURNING ${ITEM_COLUMNS}`,
    [into, lying.charges_remaining],
  );
  return toItem(merged[0]!);
}
