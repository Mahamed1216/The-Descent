/**
 * Gold: the game's own soft currency, owned by the server.
 *
 * Earned by playing (loot, piles on the floor, selling to the quartermaster) and spent on
 * supplies. Never the token: nothing here reads or moves a purse, and gold is never traded
 * between players or exchanged for the token in either direction (decisions 0019 and 0035).
 *
 * Every change is a row in `gold_entries`, which the service may insert into and never update
 * or delete, and every change that a retry could repeat carries an idempotency key that makes
 * the second attempt a no-op.
 */

import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';
import type { Catalogue } from '../content/catalogue.js';
import { firstFreeCell, footprintOf, type Occupant } from '../runs/stash.js';
import { canRepair, repairCost } from './pricing.js';

/** What worn gear fetches for each rung of rarity, against a common piece. The game's
 *  `Store.RARITY_WORTH`. */
const RARITY_WORTH = [0.5, 1.0, 1.6, 2.6, 4.0, 6.5, 9.0, 12.0, 15.0, 20.0] as const;
/** Gold a common piece of gear fetches per tier, in perfect condition. */
const GEAR_PER_TIER = 6;
/** What a supply fetches against its shelf price, so buying and selling back never makes gold. */
const RESALE_SHARE = 1 / 3;

/** This account's gold. */
export async function goldOf(db: Database | Transaction, accountId: string): Promise<number> {
  const { rows } = await db.query<{ gold: string }>(
    `SELECT gold::text AS gold FROM gold_wallets WHERE account_id = $1`,
    [accountId],
  );
  return rows[0] === undefined ? 0 : Number(rows[0].gold);
}

/**
 * Moves this account's gold by `delta` and records why. Refuses to go below nothing. With a
 * key, a second call carrying it changes nothing and reports that it was a repeat.
 */
export async function changeGold(
  tx: Transaction,
  accountId: string,
  delta: number,
  reason: string,
  key: string | null,
  detail: Record<string, unknown> = {},
): Promise<{ applied: boolean; gold: number }> {
  if (delta === 0) return { applied: false, gold: await goldOf(tx, accountId) };
  const recorded = await tx.query(
    `INSERT INTO gold_entries (account_id, delta, reason, idempotency_key, detail)
     VALUES ($1, $2, $3, $4, $5::jsonb)
     ON CONFLICT (idempotency_key) DO NOTHING
     RETURNING id`,
    [accountId, delta, reason, key, JSON.stringify(detail)],
  );
  if (recorded.rowCount === 0) return { applied: false, gold: await goldOf(tx, accountId) };
  if (delta < 0) {
    // Taken only from gold that is there. An account with no wallet has no gold, and a spend
    // from it is refused rather than written against a balance of nothing; the throw rolls
    // back the entry above with everything else in the caller's transaction.
    const { rows } = await tx.query<{ gold: string }>(
      `UPDATE gold_wallets SET gold = gold + $2::bigint, updated_at = now()
        WHERE account_id = $1 AND gold >= $3::bigint
       RETURNING gold::text AS gold`,
      [accountId, delta, -delta],
    );
    if (rows[0] === undefined) throw new GoldRefused('too_poor');
    return { applied: true, gold: Number(rows[0].gold) };
  }
  const { rows } = await tx.query<{ gold: string }>(
    `INSERT INTO gold_wallets (account_id, gold) VALUES ($1, $2::bigint)
     ON CONFLICT (account_id) DO UPDATE
        SET gold = gold_wallets.gold + $2::bigint, updated_at = now()
     RETURNING gold::text AS gold`,
    [accountId, delta],
  );
  return { applied: true, gold: Number(rows[0]?.gold ?? 0) };
}

export class GoldRefused extends Error {
  constructor(
    readonly refusal:
      | 'too_poor'
      | 'not_for_sale'
      | 'no_room'
      | 'not_in_stash'
      | 'not_bought'
      | 'nothing_to_repair'
      | 'high_tier_is_coin',
  ) {
    super(refusal);
    this.name = 'GoldRefused';
  }
}

/** What the quartermaster pays for `definition` at `rarity` and `condition`. Nought for what
 *  he will not buy. The game's `Store.sell_price`, rule for rule. */
export function sellPrice(
  catalogue: Catalogue,
  definition: string,
  rarity: number,
  condition: number,
): number {
  const base = catalogue.items.get(definition);
  if (base === undefined) return 0;
  if (base.kind === 'organ' || base.kind === 'relic') return 0;
  if (base.kind === 'trophy') return Math.max(0, base.value ?? 0);
  if (!base.wearable) {
    const shelf = catalogue.store.find((offer) => offer.definition === definition)?.price ?? 0;
    return shelf > 0 ? Math.max(1, Math.floor(shelf * RESALE_SHARE)) : 1;
  }
  let worth = GEAR_PER_TIER * Math.max(1, base.tier);
  worth *= RARITY_WORTH[Math.min(Math.max(rarity, 0), RARITY_WORTH.length - 1)] ?? 1;
  worth *= 0.5 + 0.5 * Math.min(Math.max(condition, 0), 1);
  return Math.max(1, Math.round(worth));
}

/**
 * Buys one of the quartermaster's offers into the stash: a common, whole one. Gold is only
 * taken once the item has a place, so a full stash refuses rather than charging for nothing.
 */
export async function buy(
  db: Database,
  catalogue: Catalogue,
  accountId: string,
  definition: string,
  key: string,
): Promise<{ itemId: string | null; gold: number; duplicate: boolean }> {
  const offer = catalogue.store.find((each) => each.definition === definition);
  if (offer === undefined) throw new GoldRefused('not_for_sale');
  return inTransaction(db, async (tx) => {
    const earlier = await tx.query<{ detail: { itemId?: string } }>(
      `SELECT detail FROM gold_entries WHERE idempotency_key = $1`,
      [key],
    );
    if (earlier.rows[0] !== undefined) {
      return {
        itemId: earlier.rows[0].detail.itemId ?? null,
        gold: await goldOf(tx, accountId),
        duplicate: true,
      };
    }
    if ((await goldOf(tx, accountId)) < offer.price) throw new GoldRefused('too_poor');
    const cell = await freeCellFor(tx, catalogue, accountId, definition);
    if (cell === null) throw new GoldRefused('no_room');
    const { rows } = await tx.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                          charges_remaining, location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 1, 0.5, 1, '[]'::jsonb, -1, 'stash', $3, $4, 'quartermaster')
       RETURNING id`,
      [accountId, definition, cell.x, cell.y],
    );
    const itemId = rows[0]!.id;
    const { gold } = await changeGold(tx, accountId, -offer.price, 'buy', key, {
      itemId,
      definition,
    });
    return { itemId, gold, duplicate: false };
  });
}

/** Sells an item from the stash to the quartermaster for its price. */
export async function sell(
  db: Database,
  catalogue: Catalogue,
  accountId: string,
  itemId: string,
  key: string,
): Promise<{ price: number; gold: number; duplicate: boolean }> {
  return inTransaction(db, async (tx) => {
    const earlier = await tx.query<{ delta: string }>(
      `SELECT delta::text AS delta FROM gold_entries WHERE idempotency_key = $1`,
      [key],
    );
    if (earlier.rows[0] !== undefined) {
      return {
        price: Number(earlier.rows[0].delta),
        gold: await goldOf(tx, accountId),
        duplicate: true,
      };
    }
    const { rows } = await tx.query<{ definition: string; rarity: number; condition: number }>(
      `SELECT definition, rarity, condition FROM items
        WHERE id = $1 AND account_id = $2 AND location = 'stash' FOR UPDATE`,
      [itemId, accountId],
    );
    const item = rows[0];
    if (item === undefined) throw new GoldRefused('not_in_stash');
    const price = sellPrice(catalogue, item.definition, item.rarity, item.condition);
    if (price <= 0) throw new GoldRefused('not_bought');
    await tx.query(
      `UPDATE items SET location = 'sold', stash_x = NULL, stash_y = NULL, updated_at = now()
        WHERE id = $1`,
      [itemId],
    );
    const { gold } = await changeGold(tx, accountId, price, 'sell', key, { itemId });
    return { price, gold, duplicate: false };
  });
}

/**
 * The basic repair: mends an item below Epic for gold, as the quartermaster does, priced as a
 * coin repair is. Epic and above is the high-tier repair, paid in coin. Decision 0040.
 */
export async function repairForGold(
  db: Database,
  catalogue: Catalogue,
  accountId: string,
  itemId: string,
  key: string,
): Promise<{ price: number; gold: number; duplicate: boolean }> {
  return inTransaction(db, async (tx) => {
    const earlier = await tx.query<{ delta: string }>(
      `SELECT delta::text AS delta FROM gold_entries WHERE idempotency_key = $1`,
      [key],
    );
    if (earlier.rows[0] !== undefined) {
      return {
        price: -Number(earlier.rows[0].delta),
        gold: await goldOf(tx, accountId),
        duplicate: true,
      };
    }
    const { rows } = await tx.query<{ rarity: number; quality: number; condition: number }>(
      `SELECT rarity, quality, condition FROM items
        WHERE id = $1 AND account_id = $2 AND location = 'stash' FOR UPDATE`,
      [itemId, accountId],
    );
    const item = rows[0];
    if (item === undefined) throw new GoldRefused('not_in_stash');
    if (item.rarity >= catalogue.premium.highTierRepairFrom) {
      throw new GoldRefused('high_tier_is_coin');
    }
    if (!canRepair(item)) throw new GoldRefused('nothing_to_repair');
    const price = repairCost(item);
    const { gold } = await changeGold(tx, accountId, -price, 'repair', key, { itemId });
    await tx.query(`UPDATE items SET condition = 1.0, updated_at = now() WHERE id = $1`, [itemId]);
    return { price, gold, duplicate: false };
  });
}

async function freeCellFor(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
  definition: string,
): Promise<{ x: number; y: number } | null> {
  const { rows } = await tx.query<{
    id: string;
    definition: string;
    stash_x: number;
    stash_y: number;
    rotated: boolean;
  }>(
    `SELECT id, definition, stash_x, stash_y, rotated FROM items
      WHERE account_id = $1 AND location = 'stash'`,
    [accountId],
  );
  const occupied: Occupant[] = rows.map((row) => ({
    itemId: row.id,
    x: row.stash_x,
    y: row.stash_y,
    ...footprintOf(catalogue, row.definition, row.rotated),
  }));
  const size = footprintOf(catalogue, definition, false);
  return firstFreeCell(occupied, size.width, size.height);
}
