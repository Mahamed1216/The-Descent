/**
 * What the Night Market shows: listings to browse, one listing with its item's history, and a
 * player's own listings, bids and collections. Decision 0043.
 *
 * Nothing here names another player. A listing says whether it is the viewer's own and whether
 * the viewer's bid is winning, never who the seller or the other bidders are: the market is a
 * place to trade items, not to find people.
 */

import type { Catalogue } from '../content/catalogue.js';
import type { Database } from '../db.js';
import { publicItem } from '../runs/routes.js';
import { itemsById } from '../runs/store.js';
import { type Format, settleEnded } from './market.js';
import { leastNextBid, PRICE_DAYS, PRICE_RECENT } from './rules.js';

export type Sort = 'ending' | 'newest' | 'price_low' | 'price_high';

export interface Filters {
  readonly format?: Format;
  readonly kind?: string;
  readonly slot?: number;
  readonly rarityMin?: number;
  readonly rarityMax?: number;
  /** Words to find in an item's name. */
  readonly q?: string;
  readonly sort?: Sort;
  readonly limit?: number;
  readonly offset?: number;
}

interface ViewRow {
  id: string;
  item_id: string;
  seller_id: string;
  format: Format;
  price: string | null;
  start_bid: string | null;
  high_bid: string | null;
  high_bidder: string | null;
  bid_count: number;
  status: string;
  created_at: Date;
  ends_at: Date;
  closed_at: Date | null;
  buyer_id: string | null;
  sale_price: string | null;
  definition: string;
  rarity: number;
}

const VIEW_COLUMNS = `l.id, l.item_id, l.seller_id, l.format, l.price, l.start_bid, l.high_bid,
                      l.high_bidder, l.bid_count, l.status, l.created_at, l.ends_at,
                      l.closed_at, l.buyer_id, l.sale_price, l.definition, l.rarity`;

const ORDER: Readonly<Record<Sort, string>> = {
  ending: 'l.ends_at ASC',
  newest: 'l.created_at DESC',
  price_low: 'asking ASC, l.ends_at ASC',
  price_high: 'asking DESC, l.ends_at ASC',
};

function whole(value: string | null): number | null {
  return value === null ? null : Number(value);
}

/** The listings open now that match, with their items. */
export async function browse(
  db: Database,
  catalogue: Catalogue,
  decimals: number,
  viewer: string,
  filters: Filters,
): Promise<Record<string, unknown>[]> {
  await settleEnded(db, decimals);
  let definitions: string[] | null = null;
  if (filters.q !== undefined && filters.q.trim() !== '') {
    const words = filters.q
      .toLowerCase()
      .split(/\s+/)
      .filter((word) => word !== '');
    definitions = [...catalogue.items.values()]
      .filter((item) => words.every((word) => item.displayName.toLowerCase().includes(word)))
      .map((item) => item.id);
    if (definitions.length === 0) return [];
  }
  const { rows } = await db.query<ViewRow>(
    `SELECT ${VIEW_COLUMNS},
            CASE WHEN l.format = 'fixed' THEN l.price ELSE COALESCE(l.high_bid, l.start_bid) END
              AS asking
       FROM market_listings l
      WHERE l.status = 'open' AND l.ends_at > now()
        AND ($1::text IS NULL OR l.format = $1)
        AND ($2::text IS NULL OR l.item_kind = $2)
        AND ($3::int IS NULL OR l.slot = $3)
        AND ($4::int IS NULL OR l.rarity >= $4)
        AND ($5::int IS NULL OR l.rarity <= $5)
        AND ($6::text[] IS NULL OR l.definition = ANY($6))
      ORDER BY ${ORDER[filters.sort ?? 'ending']}
      LIMIT $7 OFFSET $8`,
    [
      filters.format ?? null,
      filters.kind ?? null,
      filters.slot ?? null,
      filters.rarityMin ?? null,
      filters.rarityMax ?? null,
      definitions,
      Math.min(Math.max(filters.limit ?? 40, 1), 50),
      Math.min(Math.max(filters.offset ?? 0, 0), 1000),
    ],
  );
  return withItems(db, rows, viewer);
}

/** One listing, open or closed, with its item and the item's history. */
export async function detail(
  db: Database,
  decimals: number,
  viewer: string,
  listingId: string,
): Promise<Record<string, unknown> | null> {
  await settleEnded(db, decimals, {}, 20);
  const { rows } = await db.query<ViewRow>(
    `SELECT ${VIEW_COLUMNS} FROM market_listings l WHERE l.id = $1`,
    [listingId],
  );
  const row = rows[0];
  if (row === undefined) return null;
  const [view] = await withItems(db, [row], viewer);
  if (view === undefined) return null;
  return {
    ...view,
    history: await historyOf(db, row.item_id),
    prices: await pricesOf(db, row.definition, row.rarity),
  };
}

/**
 * What a kind of item, one definition at one rarity, has sold for lately: how many sold in the
 * last [PRICE_DAYS] days, their median, lowest and highest price, and the latest few with when.
 * A price history says what things fetched, never who paid it. The median, not the average, so
 * one sale at a made-up price moves it little.
 */
export async function pricesOf(
  db: Database,
  definition: string,
  rarity: number,
): Promise<Record<string, unknown>> {
  const summary = await db.query<{
    sold: number;
    median: string | null;
    low: string | null;
    high: string | null;
  }>(
    `SELECT count(*)::int AS sold,
            percentile_cont(0.5) WITHIN GROUP (ORDER BY sale_price)::text AS median,
            min(sale_price)::text AS low,
            max(sale_price)::text AS high
       FROM market_listings
      WHERE status = 'sold' AND definition = $1 AND rarity = $2
        AND closed_at > now() - make_interval(days => $3)`,
    [definition, rarity, PRICE_DAYS],
  );
  const recent = await db.query<{ sale_price: string; closed_at: Date }>(
    `SELECT sale_price, closed_at
       FROM market_listings
      WHERE status = 'sold' AND definition = $1 AND rarity = $2
        AND closed_at > now() - make_interval(days => $3)
      ORDER BY closed_at DESC
      LIMIT $4`,
    [definition, rarity, PRICE_DAYS, PRICE_RECENT],
  );
  const row = summary.rows[0];
  const sold = row?.sold ?? 0;
  return {
    definition,
    rarity,
    days: PRICE_DAYS,
    sold,
    ...(sold === 0 || row === undefined
      ? {}
      : {
          median: Math.round(Number(row.median)),
          low: Number(row.low),
          high: Number(row.high),
        }),
    recent: recent.rows.map((sale) => ({
      price: Number(sale.sale_price),
      at: sale.closed_at.toISOString(),
    })),
  };
}

/**
 * Where an item came from, and everything that has happened to it at the market since. Read
 * from the item and its events; who owned it is never told.
 */
export async function historyOf(db: Database, itemId: string): Promise<Record<string, unknown>> {
  const { rows } = await db.query<{
    minted_from: string;
    minted_at: Date;
    crafted_from: string | null;
    serial: number | null;
  }>(`SELECT minted_from, minted_at, crafted_from, serial FROM items WHERE id = $1`, [itemId]);
  const item = rows[0];
  const events = await db.query<{ kind: string; at: Date; price: string | null }>(
    `SELECT kind, at, price FROM item_events WHERE item_id = $1 ORDER BY at, id`,
    [itemId],
  );
  return {
    origin: item === undefined ? { kind: 'unknown' } : originOf(item),
    events: events.rows.map((event) => ({
      kind: event.kind,
      at: event.at.toISOString(),
      ...(event.price === null ? {} : { price: Number(event.price) }),
    })),
  };
}

function originOf(item: {
  minted_from: string;
  minted_at: Date;
  crafted_from: string | null;
  serial: number | null;
}): Record<string, unknown> {
  const at = item.minted_at.toISOString();
  const serial = item.serial === null ? {} : { serial: item.serial };
  const found = /^loot:(\d+):/.exec(item.minted_from);
  if (found !== null) return { kind: 'found', depth: Number(found[1]), at, ...serial };
  if (item.crafted_from !== null) {
    return { kind: 'crafted', recipe: item.crafted_from, at, ...serial };
  }
  if (item.minted_from === 'quartermaster') return { kind: 'quartermaster', at };
  return { kind: 'other', at, ...serial };
}

/**
 * A player's own side of the market: what they are selling and have sold, what they are bidding
 * on and have won or lost, and what waits at the market for them to collect.
 */
export async function mine(
  db: Database,
  decimals: number,
  viewer: string,
): Promise<Record<string, unknown>> {
  await settleEnded(db, decimals, { account: viewer });
  const selling = await db.query<ViewRow>(
    `SELECT ${VIEW_COLUMNS} FROM market_listings l
      WHERE l.seller_id = $1 AND (l.status = 'open' OR l.closed_at > now() - interval '30 days')
      ORDER BY (l.status = 'open') DESC, l.created_at DESC
      LIMIT 100`,
    [viewer],
  );
  const bidding = await db.query<ViewRow & { my_bid: string }>(
    `SELECT ${VIEW_COLUMNS}, b.my_bid
       FROM (SELECT listing_id, max(amount) AS my_bid FROM market_bids
              WHERE bidder_id = $1 GROUP BY listing_id) b
       JOIN market_listings l ON l.id = b.listing_id
      WHERE l.status = 'open' OR l.closed_at > now() - interval '30 days'
      ORDER BY (l.status = 'open') DESC, l.ends_at DESC
      LIMIT 100`,
    [viewer],
  );
  const waiting = await db.query<{ id: string; won: boolean }>(
    `SELECT i.id,
            EXISTS (SELECT 1 FROM market_listings l
                     WHERE l.item_id = i.id AND l.status = 'sold' AND l.buyer_id = $1) AS won
       FROM items i
      WHERE i.account_id = $1 AND i.location = 'market'
        AND NOT EXISTS (SELECT 1 FROM market_listings l
                         WHERE l.item_id = i.id AND l.status = 'open')
      ORDER BY i.updated_at`,
    [viewer],
  );
  const myBids = new Map(bidding.rows.map((row) => [row.id, Number(row.my_bid)]));
  const collectable = await itemsById(
    db,
    waiting.rows.map((row) => row.id),
  );
  const won = new Map(waiting.rows.map((row) => [row.id, row.won]));
  return {
    selling: await withItems(db, selling.rows, viewer),
    bidding: (await withItems(db, bidding.rows, viewer)).map((view) => ({
      ...view,
      myBid: myBids.get(String(view['id'])) ?? null,
    })),
    collect: collectable.map((item) => ({
      item: publicItem(item),
      reason: won.get(item.id) === true ? 'won' : 'returned',
    })),
  };
}

/** Listings as a client sees them, each with its item. */
async function withItems(
  db: Database,
  rows: readonly ViewRow[],
  viewer: string,
): Promise<Record<string, unknown>[]> {
  const items = new Map(
    (
      await itemsById(
        db,
        rows.map((row) => row.item_id),
      )
    ).map((item) => [item.id, item]),
  );
  return rows.flatMap((row) => {
    const item = items.get(row.item_id);
    if (item === undefined) return [];
    const highBid = whole(row.high_bid);
    const startBid = whole(row.start_bid);
    const open = row.status === 'open';
    return [
      {
        id: row.id,
        format: row.format,
        status: row.status,
        ...(row.price === null ? {} : { price: Number(row.price) }),
        ...(startBid === null ? {} : { startBid }),
        ...(highBid === null ? {} : { highBid }),
        bids: row.bid_count,
        ...(open && row.format === 'auction' && startBid !== null
          ? { leastBid: leastNextBid(startBid, highBid) }
          : {}),
        createdAt: row.created_at.toISOString(),
        endsAt: row.ends_at.toISOString(),
        ...(row.closed_at === null ? {} : { closedAt: row.closed_at.toISOString() }),
        ...(row.sale_price === null ? {} : { salePrice: Number(row.sale_price) }),
        mine: row.seller_id === viewer,
        winning: row.high_bidder === viewer,
        bought: row.buyer_id === viewer,
        item: publicItem(item),
      },
    ];
  });
}
