/**
 * The premium acts (decision 0040): binding, dyes, and the split between the basic repair in
 * gold and the high-tier repair in coin.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  declareTypicalFloor,
  registerDevice,
  startHarness,
  testCatalogue,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import type { Catalogue } from '../src/content/catalogue.js';
import { linkWallet, recordHolding } from '../src/economy/entry.js';
import { audit, balanceOf, purseFor, record, systemPurse } from '../src/economy/ledger.js';
import { goldOf } from '../src/economy/gold.js';
import { repairCost } from '../src/economy/pricing.js';
import { bindingCost } from '../src/economy/sinks.js';

const ONE = 10n ** 18n;
const BIOME = 'forgotten_catacombs';

let harness: Harness;
let catalogue: Catalogue;

beforeAll(async () => {
  catalogue = await testCatalogue();
  harness = await startHarness();
});
afterAll(async () => harness.close());
beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

/** A player who may play, with coin to spend. */
async function player(coin = 100_000n): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  if (coin > 0n) {
    await record(harness.db, {
      from: { purseId: await systemPurse(harness.db, 'treasury') },
      to: { purseId: await purseFor(harness.db, device.accountId) },
      amount: String(coin * ONE),
      reason: 'test:funding',
    });
  }
  return device;
}

let corner = 0;
async function give(
  device: RegisteredDevice,
  definition: string,
  overrides: { rarity?: number; condition?: number; quality?: number } = {},
): Promise<string> {
  corner = (corner + 1) % 100;
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                        location, stash_x, stash_y, minted_from)
     VALUES ($1, $2, $3, $4, $5, '[]'::jsonb, 'stash', $6, $7, 'test') RETURNING id`,
    [
      device.accountId,
      definition,
      overrides.rarity ?? 4,
      overrides.quality ?? 0.5,
      overrides.condition ?? 1,
      corner % 12,
      Math.floor(corner / 12) % 10,
    ],
  );
  return rows[0]?.id ?? '';
}

async function post(
  device: RegisteredDevice,
  url: string,
  payload: Record<string, unknown> = {},
  key: string | null = randomUUID(),
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'POST',
    url,
    headers: { ...asDevice(device), ...(key === null ? {} : { 'idempotency-key': key }) },
    payload,
  });
  return { status: response.statusCode, body: response.json() };
}

async function row(id: string): Promise<Record<string, unknown>> {
  const { rows } = await harness.db.query(
    `SELECT location, condition, bound, dye FROM items WHERE id = $1`,
    [id],
  );
  return rows[0] as Record<string, unknown>;
}

async function coinOf(device: RegisteredDevice): Promise<bigint> {
  return BigInt(await balanceOf(harness.db, await purseFor(harness.db, device.accountId)));
}

describe('binding', () => {
  it('binds a piece of gear for its price, half burnt and half to the treasury', async () => {
    const device = await player();
    const sword = await give(device, 'iron_sword', { rarity: 5 });
    const before = await coinOf(device);
    const bound = await post(device, `/v1/items/${sword}/bind`);
    expect(bound.status).toBe(200);
    const cost = bindingCost(catalogue, { rarity: 5, quality: 0.5, condition: 1 });
    expect(await coinOf(device)).toBe(before - BigInt(cost) * ONE);
    expect(
      BigInt(bound.body['burned'] as string) + BigInt(bound.body['toTreasury'] as string),
    ).toBe(BigInt(cost) * ONE);
    expect((await row(sword))['bound']).toBe(true);
    expect(await audit(harness.db)).toBe(true);
  });

  it('refuses what is not gear, and what is bound already', async () => {
    const device = await player();
    const draught = await give(device, 'healing_draught', { rarity: 1 });
    expect((await post(device, `/v1/items/${draught}/bind`)).body['error']).toBe('wrong_kind');
    const sword = await give(device, 'iron_sword');
    await post(device, `/v1/items/${sword}/bind`);
    const again = await post(device, `/v1/items/${sword}/bind`);
    expect(again).toMatchObject({ status: 409, body: { error: 'already_bound' } });
  });

  it('sends a bound item home broken from a death, while the unbound is lost', async () => {
    const device = await player();
    const boundSword = await give(device, 'iron_sword');
    const plainSword = await give(device, 'iron_sword');
    await post(device, `/v1/items/${boundSword}/bind`);
    const started = await post(
      device,
      '/v1/runs',
      { biome: BIOME, carry: [boundSword, plainSword] },
      null,
    );
    const runId = (started.body['run'] as { id: string }).id;
    await declareTypicalFloor(harness.app, device, runId, BIOME);
    const died = await post(device, `/v1/runs/${runId}/die`, {}, null);
    expect(died.status).toBe(200);
    expect(await row(boundSword)).toMatchObject({ location: 'stash', bound: true });
    expect(Number((await row(boundSword))['condition'])).toBe(0);
    expect((await row(plainSword))['location']).toBe('lost');
  });

  it('brings a bound item home whole through the gate', async () => {
    const device = await player();
    const sword = await give(device, 'iron_sword', { condition: 0.9 });
    await post(device, `/v1/items/${sword}/bind`);
    const started = await post(device, '/v1/runs', { biome: BIOME, carry: [sword] }, null);
    const runId = (started.body['run'] as { id: string }).id;
    await declareTypicalFloor(harness.app, device, runId, BIOME);
    await post(device, `/v1/runs/${runId}/extract`, {}, null);
    expect(Number((await row(sword))['condition'])).toBeCloseTo(0.9, 5);
  });
});

describe('repairing', () => {
  it('mends anything below Epic for gold, and charges once for a retry', async () => {
    const device = await player();
    const sword = await give(device, 'iron_sword', { rarity: 3, condition: 0.2 });
    await harness.db.query(`INSERT INTO gold_wallets (account_id, gold) VALUES ($1, 1000)`, [
      device.accountId,
    ]);
    const price = repairCost({ rarity: 3, quality: 0.5, condition: 0.2 });
    const key = randomUUID();
    const mended = await post(device, '/v1/store/repair', { itemId: sword }, key);
    const again = await post(device, '/v1/store/repair', { itemId: sword }, key);
    expect(mended.status).toBe(200);
    expect(again.body['duplicate']).toBe(true);
    expect(await goldOf(harness.db, device.accountId)).toBe(1000 - price);
    expect(Number((await row(sword))['condition'])).toBe(1);
  });

  it('refuses to mend Epic and above for gold, and below Epic for coin', async () => {
    const device = await player();
    await harness.db.query(`INSERT INTO gold_wallets (account_id, gold) VALUES ($1, 1000)`, [
      device.accountId,
    ]);
    const epic = await give(device, 'iron_sword', { rarity: 4, condition: 0.3 });
    const rare = await give(device, 'iron_sword', { rarity: 3, condition: 0.3 });
    expect((await post(device, '/v1/store/repair', { itemId: epic })).body['error']).toBe(
      'high_tier_is_coin',
    );
    expect((await post(device, `/v1/items/${rare}/repair`)).body['error']).toBe(
      'basic_repair_is_gold',
    );
    expect((await post(device, `/v1/items/${epic}/repair`)).status).toBe(200);
  });

  it('refuses a gold repair the player cannot afford', async () => {
    const device = await player();
    const sword = await give(device, 'iron_sword', { rarity: 3, condition: 0.1 });
    const refused = await post(device, '/v1/store/repair', { itemId: sword });
    expect(refused).toMatchObject({ status: 402, body: { error: 'too_poor' } });
    expect(Number((await row(sword))['condition'])).toBeCloseTo(0.1, 5);
  });
});

describe('dyes', () => {
  it('colours gear for the dye s price and nothing about what it does', async () => {
    const device = await player();
    const sword = await give(device, 'iron_sword');
    const before = await coinOf(device);
    const dyed = await post(device, `/v1/items/${sword}/dye`, { dye: 'blood_crimson' });
    expect(dyed.status).toBe(200);
    const price = catalogue.premium.dyes.get('blood_crimson')?.price ?? 0;
    expect(await coinOf(device)).toBe(before - BigInt(price) * ONE);
    expect(await row(sword)).toMatchObject({ dye: 'blood_crimson', bound: false });
  });

  it('refuses a dye that does not exist, the dye it already wears, and what is not gear', async () => {
    const device = await player();
    const sword = await give(device, 'iron_sword');
    expect((await post(device, `/v1/items/${sword}/dye`, { dye: 'tartan' })).status).toBe(404);
    await post(device, `/v1/items/${sword}/dye`, { dye: 'ash_grey' });
    expect((await post(device, `/v1/items/${sword}/dye`, { dye: 'ash_grey' })).body['error']).toBe(
      'already_that_dye',
    );
    const draught = await give(device, 'healing_draught', { rarity: 1 });
    expect(
      (await post(device, `/v1/items/${draught}/dye`, { dye: 'ash_grey' })).body['error'],
    ).toBe('wrong_kind');
  });

  it('washes a dye out for nothing', async () => {
    const device = await player();
    const sword = await give(device, 'iron_sword');
    await post(device, `/v1/items/${sword}/dye`, { dye: 'moss_green' });
    const before = await coinOf(device);
    const washed = await post(device, `/v1/items/${sword}/wash`, {}, null);
    expect(washed.status).toBe(200);
    expect((await row(sword))['dye']).toBeNull();
    expect(await coinOf(device)).toBe(before);
    expect((await post(device, `/v1/items/${sword}/wash`, {}, null)).status).toBe(409);
  });
});
