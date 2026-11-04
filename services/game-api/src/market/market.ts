/**
 * The Night Market: listing, buying, bidding, withdrawing, collecting and settling. Decision
 * 0043.
 *
 * Players sell items to each other for the token, at a fixed price or at auction. Everything a
 * trade moves goes through the ledger's one door, inside the transaction that moves the item, so
 * a buyer never pays for an item they do not get and a seller is never paid for one they keep.
 *
 * - A listed item leaves its owner's stash for the market and stays theirs until it sells.
 * - A bid's tokens leave the bidder's purse for the market's escrow purse, and go back when the
 *   bid is beaten or bought out from under. Only the highest bid is ever held.
 * - A sale pays its fee from the price: half burnt, half to the treasury.
 * - An auction that ends is settled by whoever looks at it first, or by the sweep: its winner's
 *   item waits at the market to be collected, and an item that did not sell waits for its seller.
 *
 * Every listing row is locked before it is read for a change, so two buyers, or a buyer and a
 * bidder, are decided one after the other and only one of them wins.
 */

import { randomUUID } from 'node:crypto';
import type { Catalogue } from '../content/catalogue.js';
import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';
import { relation } from '../accounts/marks.js';
import { InsufficientFunds, playerPurseIn, recordIn, systemPurseIn } from '../economy/ledger.js';
import { burnDestination } from '../economy/burns.js';
import { freeCellFor } from '../runs/stash.js';
import {
  DURATIONS,
  isPrice,
  leastNextBid,
  MOST_OPEN_LISTINGS,
  SNIPE_WINDOW_MS,
  splitSale,
} from './rules.js';

export type MarketRefusal =
  | 'not_found'
  | 'not_in_stash'
  | 'bound'
  | 'installed'
  | 'already_listed'
  | 'bad_price'
  | 'bad_duration'
  | 'too_many_listings'
  | 'own_listing'
  | 'not_open'
  | 'not_auction'
  | 'no_buy_now'
  | 'bid_too_low'
  | 'use_buy_now'
  | 'too_poor'
  | 'has_bids'
  | 'not_yours'
  | 'no_room'
  | 'still_listed'
  | 'store_goods'
  | 'related_account'
  // A character's first kit is theirs alone, and never sold; decision 0069.
  | 'kit';

export class MarketRefused extends Error {
  constructor(readonly refusal: MarketRefusal) {
    super(refusal);
    this.name = 'MarketRefused';
  }
}

export type Format = 'fixed' | 'auction';
export type Status = 'open' | 'sold' | 'expired' | 'withdrawn';

export interface Listing {
  readonly id: string;
  readonly itemId: string;
  readonly sellerId: string;
  readonly format: Format;
  /** Whole tokens: a fixed listing's price, or an auction's buy-now price. */
  readonly price: number | null;
  readonly startBid: number | null;
  readonly highBid: number | null;
  readonly highBidder: string | null;
  readonly bidCount: number;
  readonly status: Status;
  readonly definition: string;
  readonly rarity: number;
  readonly itemKind: string;
  readonly slot: number;
  readonly createdAt: Date;
  readonly endsAt: Date;
  readonly closedAt: Date | null;
  readonly buyerId: string | null;
  readonly salePrice: number | null;
}

interface ListingRow {
  id: string;
  item_id: string;
  seller_id: string;
  format: Format;
  price: string | null;
  start_bid: string | null;
  high_bid: string | null;
  high_bidder: string | null;
  bid_count: number;
  status: Status;
  definition: string;
  rarity: number;
  item_kind: string;
  slot: number;
  created_at: Date;
  ends_at: Date;
  closed_at: Date | null;
  buyer_id: string | null;
  buy_key: string | null;
  sale_price: string | null;
}

const COLUMNS = `id, item_id, seller_id, format, price, start_bid, high_bid, high_bidder,
                 bid_count, status, definition, rarity, item_kind, slot, created_at, ends_at,
                 closed_at, buyer_id, buy_key, sale_price`;

function whole(value: string | null): number | null {
  return value === null ? null : Number(value);
}

function toListing(row: ListingRow): Listing {
  return {
    id: row.id,
    itemId: row.item_id,
    sellerId: row.seller_id,
    format: row.format,
    price: whole(row.price),
    startBid: whole(row.start_bid),
    highBid: whole(row.high_bid),
    highBidder: row.high_bidder,
    bidCount: row.bid_count,
    status: row.status,
    definition: row.definition,
    rarity: row.rarity,
    itemKind: row.item_kind,
    slot: row.slot,
    createdAt: row.created_at,
    endsAt: row.ends_at,
    closedAt: row.closed_at,
    buyerId: row.buyer_id,
    salePrice: whole(row.sale_price),
  };
}

/** What a seller asks to list. */
export interface ListRequest {
  readonly itemId: string;
  readonly format: Format;
  /** A fixed listing's price. */
  readonly price?: number;
  /** An auction's least first bid, and its buy-now price if it has one. */
  readonly startBid?: number;
  readonly buyNow?: number;
  readonly hours: number;
}

/** The listing's prices, checked, or a refusal. */
function priced(request: ListRequest): { price: number | null; startBid: number | null } {
  if (!DURATIONS.includes(request.hours)) throw new MarketRefused('bad_duration');
  if (request.format === 'fixed') {
    if (!isPrice(request.price)) throw new MarketRefused('bad_price');
    return { price: request.price, startBid: null };
  }
  if (!isPrice(request.startBid)) throw new MarketRefused('bad_price');
  if (request.buyNow === undefined) return { price: null, startBid: request.startBid };
  if (!isPrice(request.buyNow) || request.buyNow <= request.startBid) {
    throw new MarketRefused('bad_price');
  }
  return { price: request.buyNow, startBid: request.startBid };
}

/**
 * Lists an item from the seller's stash. Idempotent by the seller's key: asking again answers
 * with the listing the first asking made.
 */
export async function createListing(
  db: Database,
  catalogue: Catalogue,
  accountId: string,
  request: ListRequest,
  key: string,
): Promise<{ listing: Listing; duplicate: boolean }> {
  const { price, startBid } = priced(request);
  return inTransaction(db, async (tx) => {
    const earlier = await tx.query<ListingRow>(
      `SELECT ${COLUMNS} FROM market_listings WHERE seller_id = $1 AND idempotency_key = $2`,
      [accountId, key],
    );
    if (earlier.rows[0] !== undefined)
      return { listing: toListing(earlier.rows[0]), duplicate: true };

    const { rows } = await tx.query<{
      definition: string;
      rarity: number;
      location: string;
      bound: boolean;
      minted_from: string;
      kit_of: string | null;
    }>(
      `SELECT definition, rarity, location, bound, minted_from, kit_of FROM items
        WHERE id = $1 AND account_id = $2 FOR UPDATE`,
      [request.itemId, accountId],
    );
    const item = rows[0];
    if (item === undefined) throw new MarketRefused('not_found');
    if (item.location === 'market') {
      const listed = await tx.query(
        `SELECT 1 FROM market_listings WHERE item_id = $1 AND status = 'open'`,
        [request.itemId],
      );
      throw new MarketRefused(listed.rowCount === 0 ? 'not_in_stash' : 'already_listed');
    }
    if (item.location !== 'stash') throw new MarketRefused('not_in_stash');
    // A bound item never leaves its owner (decision 0040), and an organ in a body is not loose.
    if (item.bound) throw new MarketRefused('bound');
    if (item.kit_of !== null) throw new MarketRefused('kit');
    // What the quartermaster sold for gold is not sold on for the token: the quartermaster
    // never runs out, so reselling his goods would turn gold into tokens, and gold is never
    // traded (decision 0035). The same goods found below are loot like any other.
    if (item.minted_from === 'quartermaster') throw new MarketRefused('store_goods');
    const installed = await tx.query(
      `SELECT 1 FROM accounts WHERE id = $1 AND installed_organ_item = $2`,
      [accountId, request.itemId],
    );
    if (installed.rowCount !== 0) throw new MarketRefused('installed');
    const open = await tx.query<{ n: number }>(
      `SELECT count(*)::int AS n FROM market_listings WHERE seller_id = $1 AND status = 'open'`,
      [accountId],
    );
    if ((open.rows[0]?.n ?? 0) >= MOST_OPEN_LISTINGS) throw new MarketRefused('too_many_listings');
    const definition = catalogue.items.get(item.definition);
    if (definition === undefined) throw new MarketRefused('not_found');

    const inserted = await tx.query<ListingRow>(
      `INSERT INTO market_listings
           (item_id, seller_id, idempotency_key, format, price, start_bid,
            definition, rarity, item_kind, slot, ends_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, now() + make_interval(hours => $11))
       RETURNING ${COLUMNS}`,
      [
        request.itemId,
        accountId,
        key,
        request.format,
        price,
        startBid,
        item.definition,
        item.rarity,
        definition.kind,
        definition.wearable ? definition.slot : -1,
        request.hours,
      ],
    );
    const listing = toListing(inserted.rows[0] as ListingRow);
    await tx.query(
      `UPDATE items SET location = 'market', stash_x = NULL, stash_y = NULL, rotated = false,
                        version = version + 1, updated_at = now()
        WHERE id = $1`,
      [request.itemId],
    );
    // Its insurance ends: the policy covered an item its owner carried, and a live policy left
    // on a sold item would stop its buyer insuring it.
    await tx.query(
      `UPDATE insurance_policies SET consumed_at = now(), ended_by_listing = $2
        WHERE item_id = $1 AND consumed_at IS NULL`,
      [request.itemId, listing.id],
    );
    await event(tx, request.itemId, 'listed', listing.id, price ?? startBid, accountId, null);
    return { listing, duplicate: false };
  });
}

/** Buys a fixed listing, or an auction at its buy-now price, into the buyer's stash. */
export async function buyNow(
  db: Database,
  catalogue: Catalogue,
  decimals: number,
  accountId: string,
  listingId: string,
  key: string,
): Promise<{ listing: Listing; duplicate: boolean }> {
  await settleIfEnded(db, decimals, listingId);
  return inTransaction(db, async (tx) => {
    const row = await lock(tx, listingId);
    if (row.status === 'sold' && row.buyer_id === accountId && row.buy_key === key) {
      return { listing: toListing(row), duplicate: true };
    }
    if (row.status !== 'open') throw new MarketRefused('not_open');
    if (row.seller_id === accountId) throw new MarketRefused('own_listing');
    await refuseRelated(tx, accountId, row.seller_id);
    const price = whole(row.price);
    if (price === null) throw new MarketRefused('no_buy_now');
    const cell = await freeCellFor(tx, catalogue, accountId, row.definition);
    if (cell === null) throw new MarketRefused('no_room');

    const split = splitSale(price, decimals);
    const buyer = await playerPurseIn(tx, accountId);
    await pay(tx, buyer, await playerPurseIn(tx, row.seller_id), split, row.id, accountId);
    // A bid that was winning is bought out from under: its tokens go back.
    await refundHighBid(tx, row.id, decimals);

    await tx.query(
      `UPDATE items SET account_id = $2, location = 'stash', stash_x = $3, stash_y = $4,
                        rotated = false, version = version + 1, updated_at = now()
        WHERE id = $1`,
      [row.item_id, accountId, cell.x, cell.y],
    );
    const sold = await tx.query<ListingRow>(
      `UPDATE market_listings
          SET status = 'sold', buyer_id = $2, buy_key = $3, sale_price = $4,
              fee = $5::numeric, burnt = $6::numeric, to_treasury = $7::numeric, closed_at = now()
        WHERE id = $1
        RETURNING ${COLUMNS}`,
      [
        row.id,
        accountId,
        key,
        price,
        split.fee.toString(),
        split.burnt.toString(),
        split.toTreasury.toString(),
      ],
    );
    await event(tx, row.item_id, 'sold', row.id, price, row.seller_id, accountId);
    return { listing: toListing(sold.rows[0] as ListingRow), duplicate: false };
  });
}

/**
 * Bids on an auction. The bid's tokens are held in escrow, and the bid it beats has its tokens
 * returned. A bid close to the end pushes the end back. Idempotent by the bidder's key.
 */
export async function placeBid(
  db: Database,
  decimals: number,
  accountId: string,
  listingId: string,
  amount: number,
  key: string,
): Promise<{ listing: Listing; duplicate: boolean }> {
  if (!isPrice(amount)) throw new MarketRefused('bad_price');
  await settleIfEnded(db, decimals, listingId);
  return inTransaction(db, async (tx) => {
    const earlier = await tx.query<{ listing_id: string }>(
      `SELECT listing_id FROM market_bids WHERE bidder_id = $1 AND idempotency_key = $2`,
      [accountId, key],
    );
    if (earlier.rows[0] !== undefined) {
      return { listing: toListing(await lock(tx, earlier.rows[0].listing_id)), duplicate: true };
    }
    const row = await lock(tx, listingId);
    if (row.status !== 'open') throw new MarketRefused('not_open');
    if (row.format !== 'auction') throw new MarketRefused('not_auction');
    if (row.seller_id === accountId) throw new MarketRefused('own_listing');
    await refuseRelated(tx, accountId, row.seller_id);
    if (amount < leastNextBid(whole(row.start_bid) ?? 1, whole(row.high_bid))) {
      throw new MarketRefused('bid_too_low');
    }
    const buyNowPrice = whole(row.price);
    if (buyNowPrice !== null && amount >= buyNowPrice) throw new MarketRefused('use_buy_now');

    const bidId = randomUUID();
    // Raising one's own winning bid: the old bid comes back first, so the raise needs only the
    // new amount. If the raise is refused the whole transaction, refund included, is undone.
    const raising = row.high_bidder === accountId;
    if (raising) await refundHighBid(tx, row.id, decimals);
    try {
      await recordIn(tx, {
        from: { purseId: await playerPurseIn(tx, accountId) },
        to: { purseId: await systemPurseIn(tx, 'escrow') },
        amount: tokens(amount, decimals).toString(),
        reason: 'market_bid',
        idempotencyKey: `market:bid:${bidId}`,
        detail: { listing: row.id, bid: bidId },
      });
    } catch (error) {
      if (error instanceof InsufficientFunds) throw new MarketRefused('too_poor');
      throw error;
    }
    if (!raising) await refundHighBid(tx, row.id, decimals);
    await tx.query(
      `INSERT INTO market_bids (id, listing_id, bidder_id, idempotency_key, amount)
       VALUES ($1, $2, $3, $4, $5)`,
      [bidId, row.id, accountId, key, amount],
    );
    const updated = await tx.query<ListingRow>(
      `UPDATE market_listings
          SET high_bid = $2, high_bidder = $3, bid_count = bid_count + 1,
              ends_at = GREATEST(ends_at, now() + make_interval(secs => $4))
        WHERE id = $1
        RETURNING ${COLUMNS}`,
      [row.id, amount, accountId, SNIPE_WINDOW_MS / 1000],
    );
    return { listing: toListing(updated.rows[0] as ListingRow), duplicate: false };
  });
}

/**
 * Takes a listing down: a fixed one at any time, an auction only before anyone has bid. The item
 * goes back to the stash, or waits at the market when the stash has no room for it.
 */
export async function withdraw(
  db: Database,
  catalogue: Catalogue,
  accountId: string,
  listingId: string,
): Promise<{ listing: Listing; placed: boolean }> {
  return inTransaction(db, async (tx) => {
    const row = await lock(tx, listingId);
    if (row.seller_id !== accountId) throw new MarketRefused('not_yours');
    if (row.status !== 'open') throw new MarketRefused('not_open');
    if (row.bid_count > 0) throw new MarketRefused('has_bids');
    const placed = await toStash(tx, catalogue, row.item_id, accountId, row.definition);
    const closed = await tx.query<ListingRow>(
      `UPDATE market_listings SET status = 'withdrawn', closed_at = now() WHERE id = $1
       RETURNING ${COLUMNS}`,
      [row.id],
    );
    await event(tx, row.item_id, 'withdrawn', row.id, null, accountId, null);
    return { listing: toListing(closed.rows[0] as ListingRow), placed };
  });
}

/** Takes an item waiting at the market, won or returned, into its owner's stash. */
export async function collect(
  db: Database,
  catalogue: Catalogue,
  decimals: number,
  accountId: string,
  itemId: string,
): Promise<void> {
  await settleEnded(db, decimals, { item: itemId });
  await inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{ definition: string }>(
      `SELECT definition FROM items
        WHERE id = $1 AND account_id = $2 AND location = 'market' FOR UPDATE`,
      [itemId, accountId],
    );
    const item = rows[0];
    if (item === undefined) throw new MarketRefused('not_found');
    const listed = await tx.query(
      `SELECT 1 FROM market_listings WHERE item_id = $1 AND status = 'open'`,
      [itemId],
    );
    if (listed.rowCount !== 0) throw new MarketRefused('still_listed');
    if (!(await toStash(tx, catalogue, itemId, accountId, item.definition))) {
      throw new MarketRefused('no_room');
    }
    await event(tx, itemId, 'collected', null, null, null, accountId);
  });
}

/** Settles one listing if its time has run out. */
export async function settleIfEnded(
  db: Database,
  decimals: number,
  listingId: string,
): Promise<void> {
  await inTransaction(db, async (tx) => {
    const { rows } = await tx.query<ListingRow>(
      `SELECT ${COLUMNS} FROM market_listings
        WHERE id = $1 AND status = 'open' AND ends_at <= now() FOR UPDATE`,
      [listingId],
    );
    const row = rows[0];
    if (row !== undefined) await settle(tx, decimals, row);
  });
}

/**
 * Settles every listing whose time has run out, or only those of one item or one account. Rows
 * another transaction holds are skipped and left for the next look. Answers how many settled.
 */
export async function settleEnded(
  db: Database,
  decimals: number,
  only: { item?: string; account?: string } = {},
  most = 100,
): Promise<number> {
  return inTransaction(db, async (tx) => {
    const { rows } = await tx.query<ListingRow>(
      `SELECT ${COLUMNS} FROM market_listings
        WHERE status = 'open' AND ends_at <= now()
          AND ($1::uuid IS NULL OR item_id = $1)
          AND ($2::uuid IS NULL OR seller_id = $2 OR high_bidder = $2)
        ORDER BY ends_at
        LIMIT $3
        FOR UPDATE SKIP LOCKED`,
      [only.item ?? null, only.account ?? null, most],
    );
    for (const row of rows) await settle(tx, decimals, row);
    return rows.length;
  });
}

/**
 * Closes a listing whose time is up. An auction with a bid is sold to its highest bidder, paid
 * from escrow, and the item waits at the market for the winner; anything else did not sell, and
 * the item waits for its seller.
 */
async function settle(tx: Transaction, decimals: number, row: ListingRow): Promise<void> {
  const highBid = whole(row.high_bid);
  if (highBid === null || row.high_bidder === null) {
    await tx.query(
      `UPDATE market_listings SET status = 'expired', closed_at = now() WHERE id = $1`,
      [row.id],
    );
    await event(tx, row.item_id, 'expired', row.id, null, row.seller_id, null);
    return;
  }
  // A winner its seller turns out to share a machine or a network with, noticed since the bid,
  // is not paid for: the bid goes back and the item waits for its seller (decision 0044).
  const related = await relation(tx, row.seller_id, row.high_bidder);
  if (related !== null) {
    await refundHighBid(tx, row.id, decimals);
    await tx.query(
      `UPDATE market_listings SET status = 'expired', closed_at = now(), voided = $2 WHERE id = $1`,
      [row.id, related],
    );
    await event(tx, row.item_id, 'voided', row.id, null, row.seller_id, row.high_bidder);
    return;
  }
  const split = splitSale(highBid, decimals);
  await pay(
    tx,
    await systemPurseIn(tx, 'escrow'),
    await playerPurseIn(tx, row.seller_id),
    split,
    row.id,
    null,
  );
  await tx.query(
    `UPDATE items SET account_id = $2, version = version + 1, updated_at = now() WHERE id = $1`,
    [row.item_id, row.high_bidder],
  );
  await tx.query(
    `UPDATE market_listings
        SET status = 'sold', buyer_id = high_bidder, sale_price = high_bid,
            fee = $2::numeric, burnt = $3::numeric, to_treasury = $4::numeric, closed_at = now()
      WHERE id = $1`,
    [row.id, split.fee.toString(), split.burnt.toString(), split.toTreasury.toString()],
  );
  await event(tx, row.item_id, 'sold', row.id, highBid, row.seller_id, row.high_bidder);
}

/**
 * Pays a sale from `from`, a buyer's purse or the escrow: the seller's share to the seller, the
 * fee's burn to nothing, and the rest of the fee to the treasury. Keyed by the listing, so a
 * listing pays out once whichever way it sold.
 */
async function pay(
  tx: Transaction,
  from: string,
  seller: string,
  split: ReturnType<typeof splitSale>,
  listingId: string,
  buyer: string | null,
): Promise<void> {
  const detail = { listing: listingId };
  try {
    await move(tx, from, seller, split.toSeller, 'market_sale', `market:${listingId}:sale`, detail);
    // Burnt at once, or waiting in burn_pending for the vault to burn it (decision 0050).
    const burn = (await burnDestination(tx))?.purseId ?? null;
    await move(tx, from, burn, split.burnt, 'market_fee', `market:${listingId}:burn`, detail);
    await move(
      tx,
      from,
      await systemPurseIn(tx, 'treasury'),
      split.toTreasury,
      'market_fee',
      `market:${listingId}:treasury`,
      detail,
    );
  } catch (error) {
    if (error instanceof InsufficientFunds && buyer !== null) throw new MarketRefused('too_poor');
    throw error;
  }
}

async function move(
  tx: Transaction,
  from: string,
  to: string | null,
  amount: bigint,
  reason: string,
  key: string,
  detail: Record<string, unknown>,
): Promise<void> {
  if (amount <= 0n) return;
  await recordIn(tx, {
    from: { purseId: from },
    to: to === null ? null : { purseId: to },
    amount: amount.toString(),
    reason,
    idempotencyKey: key,
    detail,
  });
}

/** Returns the listing's winning bid, if any, to its bidder. */
async function refundHighBid(tx: Transaction, listingId: string, decimals: number): Promise<void> {
  const { rows } = await tx.query<{ id: string; bidder_id: string; amount: string }>(
    `SELECT id, bidder_id, amount FROM market_bids
      WHERE listing_id = $1 AND refunded_at IS NULL
      ORDER BY amount DESC LIMIT 1 FOR UPDATE`,
    [listingId],
  );
  const bid = rows[0];
  if (bid === undefined) return;
  await recordIn(tx, {
    from: { purseId: await systemPurseIn(tx, 'escrow') },
    to: { purseId: await playerPurseIn(tx, bid.bidder_id) },
    amount: tokens(Number(bid.amount), decimals).toString(),
    reason: 'market_refund',
    idempotencyKey: `market:refund:${bid.id}`,
    detail: { listing: listingId, bid: bid.id },
  });
  await tx.query(`UPDATE market_bids SET refunded_at = now() WHERE id = $1`, [bid.id]);
}

/** Puts an item at the market into its owner's stash, if it fits. Answers whether it did. */
async function toStash(
  tx: Transaction,
  catalogue: Catalogue,
  itemId: string,
  accountId: string,
  definition: string,
): Promise<boolean> {
  const cell = await freeCellFor(tx, catalogue, accountId, definition);
  if (cell === null) return false;
  await tx.query(
    `UPDATE items SET location = 'stash', stash_x = $2, stash_y = $3, rotated = false,
                      version = version + 1, updated_at = now()
      WHERE id = $1`,
    [itemId, cell.x, cell.y],
  );
  return true;
}

/**
 * Refuses a trade between accounts that look like one player's: a shared install, or a home
 * network both used lately (decision 0044).
 */
async function refuseRelated(tx: Transaction, buyer: string, seller: string): Promise<void> {
  if ((await relation(tx, buyer, seller)) !== null) throw new MarketRefused('related_account');
}

async function lock(tx: Transaction, listingId: string): Promise<ListingRow> {
  const { rows } = await tx.query<ListingRow>(
    `SELECT ${COLUMNS} FROM market_listings WHERE id = $1 FOR UPDATE`,
    [listingId],
  );
  const row = rows[0];
  if (row === undefined) throw new MarketRefused('not_found');
  return row;
}

async function event(
  tx: Transaction,
  itemId: string,
  kind: 'listed' | 'sold' | 'withdrawn' | 'expired' | 'collected' | 'voided',
  listingId: string | null,
  price: number | null,
  from: string | null,
  to: string | null,
): Promise<void> {
  await tx.query(
    `INSERT INTO item_events (item_id, kind, listing_id, price, from_account, to_account)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [itemId, kind, listingId, price, from, to],
  );
}

function tokens(whole: number, decimals: number): bigint {
  return BigInt(whole) * 10n ** BigInt(decimals);
}
