/**
 * Gold on the server, gear carried into a run, and one of a kind items (decisions 0035, 0036).
 *
 * Gold is the game's soft currency: earned by playing, banked through the gate, lost with a
 * death, spent at the quartermaster, and never the token.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { randomUUID } from 'node:crypto';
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
import { linkWallet, recordHolding } from '../src/economy/entry.js';
import { goldOf, sellPrice } from '../src/economy/gold.js';
import { rollItem, RARITY_NAMED_UNIQUE } from '../src/items/roll.js';
import { Rng } from '../src/content/rng.js';
import { stashItems } from '../src/runs/store.js';

const ONE = 10n ** 18n;
const BIOME = 'forgotten_catacombs';

let harness: Harness;

beforeAll(async () => {
  harness = await startHarness();
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

async function player(): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  return device;
}

async function startRun(
  device: RegisteredDevice,
  carry: string[] = [],
): Promise<{ status: number; id: string; sources: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'POST',
    url: '/v1/runs',
    headers: asDevice(device),
    payload: { biome: BIOME, carry },
  });
  const body = response.json() as { run?: { id: string } };
  if (response.statusCode !== 201 || body.run === undefined) {
    return { status: response.statusCode, id: '', sources: 0, body };
  }
  const sources = await declareTypicalFloor(harness.app, device, body.run.id, BIOME);
  return { status: 201, id: body.run.id, sources, body };
}

async function post(
  device: RegisteredDevice,
  url: string,
  payload: Record<string, unknown> = {},
  key: string | null = null,
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'POST',
    url,
    headers: { ...asDevice(device), ...(key === null ? {} : { 'idempotency-key': key }) },
    payload,
  });
  return { status: response.statusCode, body: response.json() };
}

/** Claims every gold pile of the floor, which the typical floor puts last. */
async function takeGold(device: RegisteredDevice, runId: string, sources: number): Promise<number> {
  let taken = 0;
  for (const index of [sources - 2, sources - 1]) {
    const claim = await post(device, `/v1/runs/${runId}/claims`, { index });
    taken += Number(claim.body['gold'] ?? 0);
  }
  return taken;
}

async function give(device: RegisteredDevice, amount: number): Promise<void> {
  await harness.db.query(
    `INSERT INTO gold_wallets (account_id, gold) VALUES ($1, $2)
     ON CONFLICT (account_id) DO UPDATE SET gold = $2`,
    [device.accountId, amount],
  );
}

describe('gold from a run', () => {
  it('comes home through the gate, once', async () => {
    const device = await player();
    const run = await startRun(device);
    const taken = await takeGold(device, run.id, run.sources);
    expect(taken).toBeGreaterThan(0);
    for (let attempt = 0; attempt < 3; attempt += 1) {
      await post(device, `/v1/runs/${run.id}/extract`);
    }
    expect(await goldOf(harness.db, device.accountId)).toBe(taken);
  });

  it('is lost with a death', async () => {
    const device = await player();
    const run = await startRun(device);
    expect(await takeGold(device, run.id, run.sources)).toBeGreaterThan(0);
    await post(device, `/v1/runs/${run.id}/die`);
    expect(await goldOf(harness.db, device.accountId)).toBe(0);
  });

  it('is also lost by walking away', async () => {
    const device = await player();
    const run = await startRun(device);
    await takeGold(device, run.id, run.sources);
    await post(device, `/v1/runs/${run.id}/abandon`);
    expect(await goldOf(harness.db, device.accountId)).toBe(0);
  });
});

describe('the quartermaster', () => {
  it('sells a supply for its price, into the stash', async () => {
    const device = await player();
    await give(device, 100);
    const bought = await post(
      device,
      '/v1/store/buy',
      { definition: 'healing_draught' },
      randomUUID(),
    );
    expect(bought.status).toBe(201);
    expect(await goldOf(harness.db, device.accountId)).toBe(70);
    const stash = await stashItems(harness.db, device.accountId);
    expect(stash.map((item) => item.definition)).toContain('healing_draught');
  });

  it('charges once however many times one purchase is sent', async () => {
    const device = await player();
    await give(device, 100);
    const key = randomUUID();
    for (let attempt = 0; attempt < 3; attempt += 1) {
      await post(device, '/v1/store/buy', { definition: 'healing_draught' }, key);
    }
    expect(await goldOf(harness.db, device.accountId)).toBe(70);
    expect(await stashItems(harness.db, device.accountId)).toHaveLength(1);
  });

  it('refuses the poor, and what he does not sell', async () => {
    const device = await player();
    await give(device, 10);
    const poor = await post(device, '/v1/store/buy', { definition: 'climbing_rope' }, randomUUID());
    expect(poor.status).toBe(402);
    const absent = await post(device, '/v1/store/buy', { definition: 'sunblade' }, randomUUID());
    expect(absent.status).toBe(404);
    expect(await goldOf(harness.db, device.accountId)).toBe(10);
  });

  it('buys back for a third of the shelf price, so trading round never makes gold', async () => {
    const device = await player();
    await give(device, 150);
    const bought = await post(
      device,
      '/v1/store/buy',
      { definition: 'climbing_rope' },
      randomUUID(),
    );
    const sold = await post(
      device,
      '/v1/store/sell',
      { itemId: String(bought.body['itemId']) },
      randomUUID(),
    );
    expect(sold.status).toBe(200);
    expect(sold.body['price']).toBe(50);
    expect(await goldOf(harness.db, device.accountId)).toBe(50);
    expect(await stashItems(harness.db, device.accountId)).toHaveLength(0);
  });

  it('prices gear by tier, rarity and condition, and refuses organs', async () => {
    const catalogue = await testCatalogue();
    expect(sellPrice(catalogue, 'iron_sword', 1, 1)).toBe(6);
    expect(sellPrice(catalogue, 'iron_sword', 5, 1)).toBeGreaterThan(
      sellPrice(catalogue, 'iron_sword', 1, 1),
    );
    expect(sellPrice(catalogue, 'iron_sword', 1, 0)).toBeLessThan(6);
    expect(sellPrice(catalogue, 'eye_of_cthulhu', 1, 1)).toBe(0);
  });

  it('never touches the token', async () => {
    const device = await player();
    await give(device, 100);
    const before = await harness.db.query(`SELECT count(*)::text FROM ledger_entries`);
    await post(device, '/v1/store/buy', { definition: 'healing_draught' }, randomUUID());
    const after = await harness.db.query(`SELECT count(*)::text FROM ledger_entries`);
    expect(after.rows[0]).toEqual(before.rows[0]);
  });
});

describe('carrying gear in', () => {
  it('takes it out of the stash and brings it home with the run', async () => {
    const device = await player();
    await give(device, 100);
    const bought = await post(
      device,
      '/v1/store/buy',
      { definition: 'healing_draught' },
      randomUUID(),
    );
    const itemId = String(bought.body['itemId']);
    const run = await startRun(device, [itemId]);
    expect(run.status).toBe(201);
    expect(await stashItems(harness.db, device.accountId)).toHaveLength(0);
    await post(device, `/v1/runs/${run.id}/extract`);
    expect((await stashItems(harness.db, device.accountId)).map((item) => item.id)).toContain(
      itemId,
    );
  });

  it('loses it with a death', async () => {
    const device = await player();
    await give(device, 100);
    const bought = await post(
      device,
      '/v1/store/buy',
      { definition: 'healing_draught' },
      randomUUID(),
    );
    const run = await startRun(device, [String(bought.body['itemId'])]);
    await post(device, `/v1/runs/${run.id}/die`);
    expect(await stashItems(harness.db, device.accountId)).toHaveLength(0);
  });

  it('refuses gear from another stash, and starts no run', async () => {
    const owner = await player();
    const thief = await player();
    await give(owner, 100);
    const bought = await post(
      owner,
      '/v1/store/buy',
      { definition: 'healing_draught' },
      randomUUID(),
    );
    const run = await startRun(thief, [String(bought.body['itemId'])]);
    expect(run.status).toBe(409);
    expect(await stashItems(harness.db, owner.accountId)).toHaveLength(1);
    const again = await startRun(thief);
    expect(again.status).toBe(201);
  });
});

describe('one of a kind', () => {
  it('always rolls whole, at its best, and plain', async () => {
    const catalogue = await testCatalogue();
    for (let seed = 1; seed <= 20; seed += 1) {
      const item = rollItem(catalogue, 'sunblade', 19, ['keen', 'honed'], new Rng(seed));
      expect(item.rarity).toBe(RARITY_NAMED_UNIQUE);
      expect(item.quality).toBe(1);
      expect(item.condition).toBe(1);
      expect(item.affixes).toEqual([]);
    }
  });
});

describe('a floor over the wire', () => {
  it('refuses a floor of nothing but tombs', async () => {
    const device = await player();
    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: BIOME },
    });
    const runId = (response.json() as { run: { id: string } }).run.id;
    const tombs = Array.from({ length: 500 }, () => ({ kind: 'container', table: 'tomb_loot' }));
    const declared = await post(device, `/v1/runs/${runId}/floor`, { sources: tombs });
    expect(declared.status).toBe(409);
    expect(declared.body['reason']).toBe('too_many_of_a_container');
  });
});

describe('what leaves a player', () => {
  it('does not come home once it was used up on the run', async () => {
    const device = await player();
    await give(device, 100);
    const bought = await post(
      device,
      '/v1/store/buy',
      { definition: 'healing_draught' },
      randomUUID(),
    );
    const itemId = String(bought.body['itemId']);
    const run = await startRun(device, [itemId]);
    const used = await post(device, `/v1/runs/${run.id}/use`, { itemId });
    expect(used.status).toBe(200);
    await post(device, `/v1/runs/${run.id}/extract`);
    expect(await stashItems(harness.db, device.accountId)).toHaveLength(0);
  });

  it('cannot use what another player carries', async () => {
    const owner = await player();
    const other = await player();
    await give(owner, 100);
    const bought = await post(
      owner,
      '/v1/store/buy',
      { definition: 'healing_draught' },
      randomUUID(),
    );
    const itemId = String(bought.body['itemId']);
    const run = await startRun(owner, [itemId]);
    const used = await post(other, `/v1/runs/${run.id}/use`, { itemId });
    expect(used.status).toBe(404);
  });

  it('is thrown away from the stash for good', async () => {
    const device = await player();
    await give(device, 100);
    const bought = await post(
      device,
      '/v1/store/buy',
      { definition: 'healing_draught' },
      randomUUID(),
    );
    const thrown = await post(device, '/v1/stash/discard', {
      itemId: String(bought.body['itemId']),
    });
    expect(thrown.status).toBe(200);
    expect(await stashItems(harness.db, device.accountId)).toHaveLength(0);
    const again = await post(device, '/v1/stash/discard', {
      itemId: String(bought.body['itemId']),
    });
    expect(again.status).toBe(404);
  });
});
