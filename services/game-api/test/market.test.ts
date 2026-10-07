/**
 * The Night Market (decision 0043): listing into escrow, buying, bidding with escrowed bids,
 * auctions that settle themselves, the fee's split, and an item's history, decided on the
 * server, with the ledger adding up after every trade.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { randomUUID } from 'node:crypto';
import {
  asDevice,
  registerDevice,
  startHarness,
  testCatalogue,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { linkWallet, recordHolding } from '../src/economy/entry.js';
import {
  audit,
  balanceOf,
  purseFor,
  record,
  supplyOf,
  systemPurse,
} from '../src/economy/ledger.js';
import { createListing, MarketRefused, settleEnded } from '../src/market/market.js';
import { forgetOldMarks, markOf } from '../src/accounts/marks.js';
import { DEVELOPMENT_MARK_KEY } from '../src/config.js';
import { MOST_OPEN_LISTINGS } from '../src/market/rules.js';
import { settleBurnsOnChain } from '../src/economy/burns.js';
import type { Catalogue } from '../src/content/catalogue.js';

const ONE = 10n ** 18n;

let harness: Harness;
let catalogue: Catalogue;

beforeAll(async () => {
  catalogue = await testCatalogue();
  harness = await startHarness();
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
  placed = 0;
  origins.clear();
});

/** Where each account's requests come from, for the tests of related accounts (decision 0044). */
const origins = new Map<string, { address?: string; install?: string }>();

/** Has `device`'s requests come from `address`, with the game's install id `install`. */
function playsFrom(device: RegisteredDevice, origin: { address?: string; install?: string }): void {
  origins.set(device.accountId, origin);
}

/** An install id as the game makes one: 32 hex digits, here from a letter. */
function install(letter: string): string {
  return letter.repeat(32);
}

/** A player who may play, with `coin` whole tokens in their purse. */
async function player(coin = 10_000n, registeredFrom?: string): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app, registeredFrom);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  if (coin > 0n) {
    await record(harness.db, {
      from: { purseId: await systemPurse(harness.db, 'treasury') },
      to: { purseId: await purseFor(harness.db, device.accountId) },
      amount: String(coin * ONE),
      reason: 'bounty',
    });
  }
  return device;
}

let placed = 0;

/** Puts an item in the stash, in the next free cell of the bottom rows. */
async function giveItem(
  device: RegisteredDevice,
  definition = 'iron_sword',
  extra: { mintedFrom?: string; bound?: boolean; rarity?: number } = {},
): Promise<string> {
  const x = placed % 12;
  const y = 7 + (Math.floor(placed / 12) % 3);
  placed += 1;
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                        charges_remaining, location, stash_x, stash_y, minted_from, bound)
     VALUES ($1, $2, $7, 0.6, 1, '[]'::jsonb, -1, 'stash', $3, $4, $5, $6) RETURNING id`,
    [
      device.accountId,
      definition,
      x,
      y,
      extra.mintedFrom ?? 'loot:4:2',
      extra.bound ?? false,
      extra.rarity ?? 3,
    ],
  );
  return rows[0]?.id ?? '';
}

async function call(
  device: RegisteredDevice,
  method: 'GET' | 'POST',
  url: string,
  payload?: Record<string, unknown>,
  key: string | null = randomUUID(),
): Promise<{ status: number; body: Record<string, unknown> }> {
  const origin = origins.get(device.accountId);
  const response = await harness.app.inject({
    method,
    url,
    headers: {
      ...asDevice(device),
      ...(key === null ? {} : { 'idempotency-key': key }),
      ...(origin?.install === undefined ? {} : { 'x-install-id': origin.install }),
    },
    ...(origin?.address === undefined ? {} : { remoteAddress: origin.address }),
    ...(payload === undefined ? {} : { payload }),
  });
  return { status: response.statusCode, body: response.json() };
}

interface ListingView {
  id: string;
  status: string;
  price?: number;
  highBid?: number;
  leastBid?: number;
  endsAt: string;
  mine: boolean;
  winning: boolean;
  item: { id: string; definition: string };
  history?: { origin: Record<string, unknown>; events: { kind: string; price?: number }[] };
}

async function list(
  device: RegisteredDevice,
  item: string,
  terms: Record<string, unknown> = { format: 'fixed', price: 1_000 },
  key: string = randomUUID(),
): Promise<{ status: number; listing: ListingView; error?: string }> {
  const answer = await call(
    device,
    'POST',
    '/v1/market/listings',
    { item, hours: 24, ...terms },
    key,
  );
  return {
    status: answer.status,
    listing: answer.body['listing'] as ListingView,
    ...(typeof answer.body['error'] === 'string' ? { error: answer.body['error'] } : {}),
  };
}

async function coinOf(device: RegisteredDevice): Promise<bigint> {
  return BigInt(await balanceOf(harness.db, await purseFor(harness.db, device.accountId)));
}

async function treasury(): Promise<bigint> {
  return BigInt(await balanceOf(harness.db, await systemPurse(harness.db, 'treasury')));
}

async function escrow(): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE kind = 'escrow'`,
  );
  return BigInt(rows[0]?.balance ?? '0');
}

async function burned(): Promise<bigint> {
  return BigInt((await supplyOf(harness.db)).burned);
}

async function itemRow(id: string): Promise<{ account_id: string; location: string }> {
  const { rows } = await harness.db.query<{ account_id: string; location: string }>(
    `SELECT account_id, location FROM items WHERE id = $1`,
    [id],
  );
  if (rows[0] === undefined) throw new Error(`no item ${id}`);
  return rows[0];
}

/** Moves a listing's end into the past, as time would. */
async function endNow(listingId: string): Promise<void> {
  await harness.db.query(
    `UPDATE market_listings SET ends_at = now() - interval '1 second' WHERE id = $1`,
    [listingId],
  );
}

describe('listing', () => {
  it('takes an item out of the stash into the market, still its seller’s', async () => {
    const seller = await player();
    const sword = await giveItem(seller);
    const answer = await list(seller, sword);
    expect(answer.status).toBe(201);
    expect(answer.listing.status).toBe('open');
    expect(answer.listing.mine).toBe(true);
    expect(await itemRow(sword)).toEqual({ account_id: seller.accountId, location: 'market' });
    expect(answer.listing.history?.events.map((event) => event.kind)).toEqual(['listed']);
  });

  it('lists once for one key, however often it is asked', async () => {
    const seller = await player();
    const sword = await giveItem(seller);
    const key = randomUUID();
    const first = await list(seller, sword, undefined, key);
    const again = await list(seller, sword, undefined, key);
    expect(again.status).toBe(200);
    expect(again.listing.id).toBe(first.listing.id);
  });

  it('refuses what cannot be sold', async () => {
    const seller = await player();
    const other = await player();
    const bound = await giveItem(seller, 'iron_sword', { bound: true });
    expect((await list(seller, bound)).error).toBe('bound');
    const theirs = await giveItem(other);
    expect((await list(seller, theirs)).status).toBe(404);
    const sword = await giveItem(seller);
    await list(seller, sword);
    expect((await list(seller, sword)).error).toBe('already_listed');
    const organ = await giveItem(seller, 'eye_of_cthulhu');
    await harness.db.query(`UPDATE accounts SET installed_organ_item = $2 WHERE id = $1`, [
      seller.accountId,
      organ,
    ]);
    expect((await list(seller, organ)).error).toBe('installed');
  });

  it('refuses what the quartermaster sold for gold, but not the same thing found below', async () => {
    const seller = await player();
    const bought = await giveItem(seller, 'healing_draught', { mintedFrom: 'quartermaster' });
    const refused = await list(seller, bought);
    expect(refused.status).toBe(409);
    expect(refused.error).toBe('store_goods');
    expect(await itemRow(bought)).toEqual({ account_id: seller.accountId, location: 'stash' });
    const found = await giveItem(seller, 'healing_draught', { mintedFrom: 'loot:3:7' });
    expect((await list(seller, found)).status).toBe(201);
  });

  it('refuses a price or a length the market does not take', async () => {
    const seller = await player();
    const sword = await giveItem(seller);
    expect((await list(seller, sword, { format: 'fixed', price: 0 })).status).toBe(400);
    expect((await list(seller, sword, { format: 'fixed' })).error).toBe('bad_price');
    expect(
      (await list(seller, sword, { format: 'auction', start_bid: 100, buy_now: 90 })).error,
    ).toBe('bad_price');
    const odd = await call(seller, 'POST', '/v1/market/listings', {
      item: sword,
      format: 'fixed',
      price: 10,
      hours: 5,
    });
    expect(odd.status).toBe(400);
  });

  it(`holds a seller to ${MOST_OPEN_LISTINGS} open listings`, async () => {
    const seller = await player();
    for (let one = 0; one < MOST_OPEN_LISTINGS; one += 1) {
      const item = await giveItem(seller, 'healing_draught');
      expect((await list(seller, item)).status).toBe(201);
    }
    const more = await giveItem(seller, 'healing_draught');
    await expect(
      createListing(
        harness.db,
        catalogue,
        seller.accountId,
        { itemId: more, format: 'fixed', price: 5, hours: 24 },
        randomUUID(),
      ),
    ).rejects.toThrow(MarketRefused);
  });

  it('ends the item’s insurance, so its buyer can insure it', async () => {
    const seller = await player();
    const buyer = await player();
    const sword = await giveItem(seller);
    await harness.db.query(
      `INSERT INTO insurance_policies (account_id, item_id, premium) VALUES ($1, $2, 1)`,
      [seller.accountId, sword],
    );
    const { listing } = await list(seller, sword);
    const { rows } = await harness.db.query<{ ended_by_listing: string | null }>(
      `SELECT ended_by_listing FROM insurance_policies WHERE item_id = $1`,
      [sword],
    );
    expect(rows[0]?.ended_by_listing).toBe(listing.id);
    expect((await call(buyer, 'POST', `/v1/market/listings/${listing.id}/buy`)).status).toBe(201);
    await harness.db.query(
      `INSERT INTO insurance_policies (account_id, item_id, premium) VALUES ($1, $2, 1)`,
      [buyer.accountId, sword],
    );
  });
});

/** What waits in burn_pending for the vault to burn it (decision 0050). */
async function pendingBurn(): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE kind = 'burn_pending' AND account_id IS NULL`,
  );
  return BigInt(rows[0]?.balance ?? '0');
}

describe('buying', () => {
  it('pays the seller the price less 5%, burns half the fee and sends half to the treasury', async () => {
    const seller = await player(0n);
    const buyer = await player(5_000n);
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'fixed', price: 1_000 });
    const before = { treasury: await treasury(), burned: await burned() };

    const bought = await call(buyer, 'POST', `/v1/market/listings/${listing.id}/buy`);
    expect(bought.status).toBe(201);
    expect(await coinOf(buyer)).toBe(4_000n * ONE);
    expect(await coinOf(seller)).toBe(950n * ONE);
    expect((await burned()) - before.burned).toBe(25n * ONE);
    expect((await treasury()) - before.treasury).toBe(25n * ONE);
    expect(await itemRow(sword)).toEqual({ account_id: buyer.accountId, location: 'stash' });
    const view = bought.body['listing'] as ListingView;
    expect(view.status).toBe('sold');
    expect(view.history?.events.map((event) => [event.kind, event.price])).toEqual([
      ['listed', 1_000],
      ['sold', 1_000],
    ]);
    expect(await audit(harness.db)).toBe(true);
  });

  it('holds the burnt half of the fee in burn_pending, with a vault, until the vault burns it', async () => {
    settleBurnsOnChain(true);
    try {
      const seller = await player(0n);
      const buyer = await player(5_000n);
      const sword = await giveItem(seller);
      const { listing } = await list(seller, sword, { format: 'fixed', price: 1_000 });
      const burnedBefore = await burned();

      const bought = await call(buyer, 'POST', `/v1/market/listings/${listing.id}/buy`);
      expect(bought.status).toBe(201);
      expect(await pendingBurn()).toBe(25n * ONE);
      expect(await burned()).toBe(burnedBefore);
      expect(await audit(harness.db)).toBe(true);
    } finally {
      settleBurnsOnChain(false);
    }
  });

  it('refuses the seller, the poor and the full, and moves nothing', async () => {
    const seller = await player();
    const poor = await player(0n);
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'fixed', price: 1_000 });
    const url = `/v1/market/listings/${listing.id}/buy`;
    expect((await call(seller, 'POST', url)).body['error']).toBe('own_listing');
    const refused = await call(poor, 'POST', url);
    expect(refused.status).toBe(402);
    expect(await itemRow(sword)).toEqual({ account_id: seller.accountId, location: 'market' });

    const full = await player();
    for (let y = 0; y < 10; y += 1) {
      for (let x = 0; x < 12; x += 1) {
        await harness.db.query(
          `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                              charges_remaining, location, stash_x, stash_y, minted_from)
           VALUES ($1, 'healing_draught', 1, 0.5, 1, '[]'::jsonb, -1, 'stash', $2, $3, 'test')`,
          [full.accountId, x, y],
        );
      }
    }
    expect((await call(full, 'POST', url)).body['error']).toBe('no_room');
    expect(await audit(harness.db)).toBe(true);
  });

  it('sells to one of two buyers who ask at once', async () => {
    const seller = await player();
    const first = await player();
    const second = await player();
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'fixed', price: 500 });
    const url = `/v1/market/listings/${listing.id}/buy`;
    const answers = await Promise.all([call(first, 'POST', url), call(second, 'POST', url)]);
    expect(answers.map((answer) => answer.status).sort()).toEqual([201, 409]);
    expect((await coinOf(first)) + (await coinOf(second))).toBe(19_500n * ONE);
    expect(await audit(harness.db)).toBe(true);
  });

  it('charges once for a purchase asked twice with one key', async () => {
    const seller = await player();
    const buyer = await player(2_000n);
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'fixed', price: 500 });
    const key = randomUUID();
    const url = `/v1/market/listings/${listing.id}/buy`;
    expect((await call(buyer, 'POST', url, undefined, key)).status).toBe(201);
    expect((await call(buyer, 'POST', url, undefined, key)).status).toBe(200);
    expect(await coinOf(buyer)).toBe(1_500n * ONE);
  });
});

describe('bidding', () => {
  it('holds the highest bid in escrow and returns the bid it beats', async () => {
    const seller = await player();
    const first = await player(1_000n);
    const second = await player(1_000n);
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, {
      format: 'auction',
      start_bid: 100,
      buy_now: 400,
    });
    const url = `/v1/market/listings/${listing.id}/bids`;

    expect((await call(first, 'POST', url, { amount: 99 })).body['error']).toBe('bid_too_low');
    const opened = await call(first, 'POST', url, { amount: 100 });
    expect(opened.status).toBe(201);
    expect((opened.body['listing'] as ListingView).leastBid).toBe(105);
    expect(await coinOf(first)).toBe(900n * ONE);
    expect(await escrow()).toBe(100n * ONE);

    expect((await call(second, 'POST', url, { amount: 104 })).body['error']).toBe('bid_too_low');
    expect((await call(second, 'POST', url, { amount: 105 })).status).toBe(201);
    expect(await coinOf(first)).toBe(1_000n * ONE);
    expect(await coinOf(second)).toBe(895n * ONE);
    expect(await escrow()).toBe(105n * ONE);

    expect((await call(seller, 'POST', url, { amount: 200 })).body['error']).toBe('own_listing');
    expect((await call(first, 'POST', url, { amount: 400 })).body['error']).toBe('use_buy_now');
    expect(await audit(harness.db)).toBe(true);
  });

  it('lets a bidder raise their own winning bid with only the new amount', async () => {
    const seller = await player();
    const bidder = await player(150n);
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'auction', start_bid: 100 });
    const url = `/v1/market/listings/${listing.id}/bids`;
    expect((await call(bidder, 'POST', url, { amount: 100 })).status).toBe(201);
    expect((await call(bidder, 'POST', url, { amount: 140 })).status).toBe(201);
    expect(await coinOf(bidder)).toBe(10n * ONE);
    expect(await escrow()).toBe(140n * ONE);
    expect((await call(bidder, 'POST', url, { amount: 160 })).status).toBe(402);
    expect(await escrow()).toBe(140n * ONE);
    expect(await audit(harness.db)).toBe(true);
  });

  it('pushes the end back for a bid in the last five minutes', async () => {
    const seller = await player();
    const bidder = await player();
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'auction', start_bid: 10 });
    await harness.db.query(
      `UPDATE market_listings SET ends_at = now() + interval '1 minute' WHERE id = $1`,
      [listing.id],
    );
    const bid = await call(bidder, 'POST', `/v1/market/listings/${listing.id}/bids`, {
      amount: 10,
    });
    const ends = Date.parse((bid.body['listing'] as ListingView).endsAt);
    expect(ends - Date.now()).toBeGreaterThan(4 * 60 * 1000);
  });

  it('returns the winning bid when someone buys the item outright', async () => {
    const seller = await player(0n);
    const bidder = await player(1_000n);
    const buyer = await player(1_000n);
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, {
      format: 'auction',
      start_bid: 100,
      buy_now: 300,
    });
    await call(bidder, 'POST', `/v1/market/listings/${listing.id}/bids`, { amount: 150 });
    expect((await call(buyer, 'POST', `/v1/market/listings/${listing.id}/buy`)).status).toBe(201);
    expect(await coinOf(bidder)).toBe(1_000n * ONE);
    expect(await coinOf(buyer)).toBe(700n * ONE);
    expect(await coinOf(seller)).toBe(285n * ONE);
    expect(await escrow()).toBe(0n);
    expect(await audit(harness.db)).toBe(true);
  });
});

describe('an auction that ends', () => {
  it('sells to its highest bidder, whose item waits to be collected', async () => {
    const seller = await player(0n);
    const winner = await player(1_000n);
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'auction', start_bid: 200 });
    await call(winner, 'POST', `/v1/market/listings/${listing.id}/bids`, { amount: 200 });
    await endNow(listing.id);

    const view = await call(winner, 'GET', '/v1/market/mine', undefined, null);
    const collect = view.body['collect'] as { item: { id: string }; reason: string }[];
    expect(collect).toEqual([expect.objectContaining({ reason: 'won' })]);
    expect(await coinOf(seller)).toBe(190n * ONE);
    expect(await escrow()).toBe(0n);
    expect(await itemRow(sword)).toEqual({ account_id: winner.accountId, location: 'market' });

    const taken = await call(winner, 'POST', '/v1/market/collect', { item: sword }, null);
    expect(taken.status).toBe(200);
    expect(await itemRow(sword)).toEqual({ account_id: winner.accountId, location: 'stash' });
    expect(await audit(harness.db)).toBe(true);
  });

  it('returns an item nobody bid on to its seller', async () => {
    const seller = await player();
    const sword = await giveItem(seller);
    const { listing } = await list(seller, sword, { format: 'auction', start_bid: 50 });
    await endNow(listing.id);
    expect(await settleEnded(harness.db, 18)).toBe(1);
    const view = await call(seller, 'GET', '/v1/market/mine', undefined, null);
    expect(view.body['collect']).toEqual([expect.objectContaining({ reason: 'returned' })]);
    const detail = await call(seller, 'GET', `/v1/market/listings/${listing.id}`, undefined, null);
    expect((detail.body['listing'] as ListingView).status).toBe('expired');
  });

  it('will not hand over an item still listed', async () => {
    const seller = await player();
    const sword = await giveItem(seller);
    await list(seller, sword);
    expect(
      (await call(seller, 'POST', '/v1/market/collect', { item: sword }, null)).body['error'],
    ).toBe('still_listed');
  });
});

describe('withdrawing', () => {
  it('takes a listing down while nobody has bid, and not after', async () => {
    const seller = await player();
    const bidder = await player();
    const other = await player();
    const fixed = await giveItem(seller);
    const { listing } = await list(seller, fixed);
    const url = `/v1/market/listings/${listing.id}/withdraw`;
    expect((await call(other, 'POST', url, undefined, null)).status).toBe(403);
    const taken = await call(seller, 'POST', url, undefined, null);
    expect(taken.body['placed']).toBe(true);
    expect(await itemRow(fixed)).toEqual({ account_id: seller.accountId, location: 'stash' });

    const auctioned = await giveItem(seller);
    const auction = (await list(seller, auctioned, { format: 'auction', start_bid: 10 })).listing;
    await call(bidder, 'POST', `/v1/market/listings/${auction.id}/bids`, { amount: 10 });
    const late = await call(
      seller,
      'POST',
      `/v1/market/listings/${auction.id}/withdraw`,
      undefined,
      null,
    );
    expect(late.body['error']).toBe('has_bids');
  });
});

describe('what the market shows', () => {
  it('tells where an item came from and what it has sold for', async () => {
    const seller = await player();
    const buyer = await player();
    const sword = await giveItem(seller, 'iron_sword', { mintedFrom: 'loot:7:3' });
    const { listing } = await list(seller, sword, { format: 'fixed', price: 300 });
    await call(buyer, 'POST', `/v1/market/listings/${listing.id}/buy`);
    const detail = await call(buyer, 'GET', `/v1/market/listings/${listing.id}`, undefined, null);
    const history = (detail.body['listing'] as ListingView).history;
    expect(history?.origin).toEqual(expect.objectContaining({ kind: 'found', depth: 7 }));
    expect(history?.events.map((event) => event.kind)).toEqual(['listed', 'sold']);
  });

  it('browses by kind, rarity and name, and never names the seller', async () => {
    const seller = await player();
    const viewer = await player();
    await list(seller, await giveItem(seller, 'iron_sword'), { format: 'fixed', price: 300 });
    await list(seller, await giveItem(seller, 'healing_draught'), { format: 'fixed', price: 10 });
    await list(seller, await giveItem(seller, 'bone_dagger'), { format: 'auction', start_bid: 50 });

    const all = await call(viewer, 'GET', '/v1/market/listings?sort=price_low', undefined, null);
    const listings = all.body['listings'] as ListingView[];
    expect(listings.map((each) => each.item.definition)).toEqual([
      'healing_draught',
      'bone_dagger',
      'iron_sword',
    ]);
    expect(JSON.stringify(all.body)).not.toContain(seller.accountId);
    const weapons = await call(viewer, 'GET', '/v1/market/listings?kind=weapon', undefined, null);
    expect((weapons.body['listings'] as ListingView[]).length).toBe(2);
    const named = await call(viewer, 'GET', '/v1/market/listings?q=dagger', undefined, null);
    expect((named.body['listings'] as ListingView[]).map((each) => each.item.definition)).toEqual([
      'bone_dagger',
    ]);
    const auctions = await call(
      viewer,
      'GET',
      '/v1/market/listings?format=auction',
      undefined,
      null,
    );
    expect((auctions.body['listings'] as ListingView[]).length).toBe(1);
  });
});

describe('trading between accounts that look like one player’s', () => {
  /** Lists an iron sword at 1,000 for `seller`. */
  async function swordFor(seller: RegisteredDevice): Promise<ListingView> {
    return (await list(seller, await giveItem(seller))).listing;
  }

  it('refuses a purchase or a bid between accounts from one install of the game', async () => {
    const seller = await player();
    const alt = await player();
    const stranger = await player();
    playsFrom(seller, { address: '203.0.113.1', install: install('a') });
    playsFrom(alt, { address: '198.51.100.9', install: install('a') });
    playsFrom(stranger, { address: '192.0.2.7', install: install('b') });
    const fixed = await swordFor(seller);
    const auction = (
      await list(seller, await giveItem(seller, 'bone_dagger'), {
        format: 'auction',
        start_bid: 100,
      })
    ).listing;
    const coin = await coinOf(alt);

    const bought = await call(alt, 'POST', `/v1/market/listings/${fixed.id}/buy`);
    expect(bought.status).toBe(403);
    expect(bought.body['error']).toBe('related_account');
    const bid = await call(alt, 'POST', `/v1/market/listings/${auction.id}/bids`, {
      amount: 100,
    });
    expect(bid.body['error']).toBe('related_account');
    expect(await coinOf(alt)).toBe(coin);
    expect(await escrow()).toBe(0n);

    // A stranger is not caught by it.
    expect((await call(stranger, 'POST', `/v1/market/listings/${fixed.id}/buy`)).status).toBe(201);
  });

  it('refuses a trade between accounts that played from one home network lately', async () => {
    const seller = await player();
    const alt = await player();
    playsFrom(seller, { address: '203.0.113.1', install: install('a') });
    playsFrom(alt, { address: '203.0.113.1', install: install('b') });
    const listing = await swordFor(seller);
    const refused = await call(alt, 'POST', `/v1/market/listings/${listing.id}/buy`);
    expect(refused.body['error']).toBe('related_account');

    // Thirty days on from the seller's last trade there, the network no longer ties them.
    await harness.db.query(
      `UPDATE account_marks SET last_seen = now() - interval '31 days'
        WHERE account_id = $1 AND kind = 'address'`,
      [seller.accountId],
    );
    expect((await call(alt, 'POST', `/v1/market/listings/${listing.id}/buy`)).status).toBe(201);
  });

  it('counts an IPv6 household by its /64, however the address within it changes', async () => {
    const seller = await player();
    const alt = await player();
    playsFrom(seller, { address: '2001:db8:aa:1::10', install: install('a') });
    playsFrom(alt, { address: '2001:db8:aa:1:dead:beef:1:2', install: install('b') });
    const listing = await swordFor(seller);
    const refused = await call(alt, 'POST', `/v1/market/listings/${listing.id}/buy`);
    expect(refused.body['error']).toBe('related_account');
  });

  it('lets strangers trade on a network shared by many accounts', async () => {
    // A mobile carrier or a university puts thousands behind one address; past five accounts
    // trading from it, an address says nothing about who anybody is.
    const crowd: RegisteredDevice[] = [];
    for (let index = 0; index < 6; index += 1) {
      const each = await player(10_000n, `192.0.2.${index + 10}`);
      playsFrom(each, { address: '100.64.0.1', install: install(String(index)) });
      crowd.push(each);
    }
    const listings: ListingView[] = [];
    for (const each of crowd) listings.push(await swordFor(each));
    const bought = await call(
      crowd[0] as RegisteredDevice,
      'POST',
      `/v1/market/listings/${listings[1]?.id}/buy`,
    );
    expect(bought.status).toBe(201);
  });

  it('voids an auction its seller’s other account won, noticed after the bid', async () => {
    const seller = await player();
    const alt = await player();
    playsFrom(seller, { address: '203.0.113.1', install: install('a') });
    playsFrom(alt, { address: '198.51.100.9', install: install('b') });
    const dagger = await giveItem(seller, 'bone_dagger');
    const { listing } = await list(seller, dagger, { format: 'auction', start_bid: 100 });
    const before = await coinOf(alt);
    const bid = await call(alt, 'POST', `/v1/market/listings/${listing.id}/bids`, { amount: 100 });
    expect(bid.status).toBe(201);

    // The bidder then trades from the seller's network, and the auction ends.
    playsFrom(alt, { address: '203.0.113.1', install: install('b') });
    await list(alt, await giveItem(alt));
    await endNow(listing.id);
    await settleEnded(harness.db, 18);

    const { rows } = await harness.db.query<{ status: string; voided: string | null }>(
      `SELECT status, voided FROM market_listings WHERE id = $1`,
      [listing.id],
    );
    expect(rows[0]).toEqual({ status: 'expired', voided: 'address' });
    expect(await coinOf(alt)).toBe(before);
    expect(await escrow()).toBe(0n);
    expect(await itemRow(dagger)).toEqual({ account_id: seller.accountId, location: 'market' });
    const mine = await call(seller, 'GET', '/v1/market/mine', undefined, null);
    expect(mine.body['collect']).toEqual([
      expect.objectContaining({
        reason: 'returned',
        item: expect.objectContaining({ id: dagger }),
      }),
    ]);
    expect(await audit(harness.db)).toBe(true);
  });

  it('keeps what it notices as keyed hashes, and only from real addresses', async () => {
    const trader = await player();
    playsFrom(trader, { address: '203.0.113.44', install: install('c') });
    await swordFor(trader);
    const local = await player();
    playsFrom(local, { install: 'not-an-install-id' });
    await swordFor(local);

    const { rows } = await harness.db.query<{ account_id: string; kind: string; mark: string }>(
      `SELECT account_id, kind, mark FROM account_marks ORDER BY kind`,
    );
    expect(rows).toEqual([
      {
        account_id: trader.accountId,
        kind: 'address',
        mark: markOf(DEVELOPMENT_MARK_KEY, 'address', '203.0.113.44'),
      },
      {
        account_id: trader.accountId,
        kind: 'install',
        mark: markOf(DEVELOPMENT_MARK_KEY, 'install', install('c')),
      },
    ]);
    expect(JSON.stringify(rows)).not.toContain('203.0.113.44');
    expect(JSON.stringify(rows)).not.toContain(install('c'));

    await harness.db.query(`UPDATE account_marks SET last_seen = now() - interval '181 days'`);
    expect(await forgetOldMarks(harness.db)).toBe(2);
  });
});

describe('price history', () => {
  /** Sells `definition` at `rarity` from `seller` to `buyer` at `price`, and answers the listing. */
  async function sell(
    seller: RegisteredDevice,
    buyer: RegisteredDevice,
    price: number,
    definition = 'iron_sword',
    rarity = 3,
  ): Promise<string> {
    const item = await giveItem(seller, definition, { rarity });
    const { listing } = await list(seller, item, { format: 'fixed', price });
    expect((await call(buyer, 'POST', `/v1/market/listings/${listing.id}/buy`)).status).toBe(201);
    return listing.id;
  }

  interface Prices {
    sold: number;
    median?: number;
    low?: number;
    high?: number;
    recent: { price: number; at: string }[];
  }

  async function pricesFor(viewer: RegisteredDevice, query: string): Promise<Prices> {
    const answer = await call(viewer, 'GET', `/v1/market/prices?${query}`, undefined, null);
    expect(answer.status).toBe(200);
    return answer.body['prices'] as Prices;
  }

  it('tells what a kind of item has sold for lately, and never who', async () => {
    const seller = await player();
    const buyer = await player();
    for (const price of [100, 600, 200]) await sell(seller, buyer, price);
    await sell(seller, buyer, 5_000, 'iron_sword', 4);
    await sell(seller, buyer, 50, 'bone_dagger');
    const unsold = await list(seller, await giveItem(seller), { format: 'fixed', price: 9_999 });
    await call(seller, 'POST', `/v1/market/listings/${unsold.listing.id}/withdraw`);

    const prices = await pricesFor(buyer, 'definition=iron_sword&rarity=3');
    expect(prices).toEqual(expect.objectContaining({ sold: 3, median: 200, low: 100, high: 600 }));
    expect(prices.recent.map((sale) => sale.price)).toEqual([200, 600, 100]);
    const raw = JSON.stringify(prices);
    expect(raw).not.toContain(seller.accountId);
    expect(raw).not.toContain(buyer.accountId);

    // A listing's own page carries its kind's history.
    const detail = await call(
      buyer,
      'GET',
      `/v1/market/listings/${unsold.listing.id}`,
      undefined,
      null,
    );
    expect((detail.body['listing'] as { prices: Prices }).prices.sold).toBe(3);
  });

  it('forgets sales older than thirty days, and says nothing of a kind never sold', async () => {
    const seller = await player();
    const buyer = await player();
    const old = await sell(seller, buyer, 400);
    await sell(seller, buyer, 800);
    await harness.db.query(
      `UPDATE market_listings SET closed_at = now() - interval '31 days' WHERE id = $1`,
      [old],
    );
    expect(await pricesFor(buyer, 'definition=iron_sword&rarity=3')).toEqual(
      expect.objectContaining({ sold: 1, median: 800, low: 800, high: 800 }),
    );
    const none = await pricesFor(buyer, 'definition=healing_draught&rarity=1');
    expect(none.sold).toBe(0);
    expect(none.median).toBeUndefined();
    expect(none.recent).toEqual([]);
  });

  it('refuses an item nobody has heard of, or a question asked wrong', async () => {
    const viewer = await player();
    const unknown = await call(
      viewer,
      'GET',
      '/v1/market/prices?definition=excalibur&rarity=3',
      undefined,
      null,
    );
    expect(unknown.status).toBe(404);
    for (const query of ['definition=iron_sword', 'definition=Iron%20Sword&rarity=3', 'rarity=3']) {
      const asked = await call(viewer, 'GET', `/v1/market/prices?${query}`, undefined, null);
      expect(asked.status).toBe(400);
    }
  });
});
