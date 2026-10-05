/**
 * A run from the gate to the stash, over the wire.
 *
 * This suite is the readable form of "the client cannot manufacture loot". It
 * plays the game the way the game plays it - start, claim, bank, extract or die
 * - and then tries every way a modified client would try to do better, which is
 * the only way to tell whether the rules hold or merely look like they do.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  declareTypicalFloor,
  asDevice,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { linkWallet, recordHolding } from '../src/economy/entry.js';
import { loadCatalogue, type Catalogue } from '../src/content/catalogue.js';
import { stashItems } from '../src/runs/store.js';

const ONE = 10n ** 18n;
const BIOME = 'forgotten_catacombs';

let harness: Harness;
let catalogue: Catalogue;

beforeAll(async () => {
  harness = await startHarness();
  catalogue = await loadCatalogue();
});
afterAll(async () => harness.close());
beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

/** A device that holds enough to be let in. */
async function player(): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  // A uuid is 32 hex characters and an address is 40, so it is padded rather
  // than sliced. Distinct per account, which is what the test needs.
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  return device;
}

async function startRun(device: RegisteredDevice): Promise<{ id: string; sources: number }> {
  const response = await harness.app.inject({
    method: 'POST',
    url: '/v1/runs',
    headers: asDevice(device),
    payload: { biome: BIOME },
  });
  expect(response.statusCode).toBe(201);
  const run = (response.json() as { run: { id: string } }).run;
  return { id: run.id, sources: await declareTypicalFloor(harness.app, device, run.id, BIOME) };
}

async function claim(
  device: RegisteredDevice,
  runId: string,
  index: number,
): Promise<{ status: number; body: { items?: { id: string }[]; duplicate?: boolean } }> {
  const response = await harness.app.inject({
    method: 'POST',
    url: `/v1/runs/${runId}/claims`,
    headers: asDevice(device),
    payload: { index },
  });
  return { status: response.statusCode, body: response.json() };
}

/** Claims until something is actually found: a table may roll nothing. */
async function claimSomething(
  device: RegisteredDevice,
  runId: string,
  sources: number,
): Promise<string[]> {
  for (let index = 0; index < sources; index += 1) {
    const result = await claim(device, runId, index);
    const items = result.body.items ?? [];
    if (items.length > 0) return items.map((item) => item.id);
  }
  throw new Error('a whole floor yielded nothing, which the loot tables should not allow');
}

describe('starting a run', () => {
  it('issues the id, the seed and the depth itself', async () => {
    const device = await player();
    const run = await startRun(device);

    const { rows } = await harness.db.query<{ seed: string; depth: number }>(
      'SELECT seed::text, depth FROM runs WHERE id = $1',
      [run.id],
    );
    expect(rows[0]?.depth).toBe(1);
    expect(BigInt(rows[0]?.seed ?? '0')).toBeGreaterThan(0n);
  });

  it('never tells the client the seed', async () => {
    // The whole reason claiming in a clever order buys nothing. A client that
    // knows the seed derives the entire manifest and opens the best one first.
    const device = await player();
    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: BIOME },
    });
    expect(response.body).not.toContain('seed');
  });

  it('turns away a connected wallet holding under the minimum', async () => {
    const device = await registerDevice(harness.app);
    const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
    await linkWallet(harness.db, device.accountId, wallet);
    await recordHolding(harness.db, wallet, String(49_999n * ONE), 'chain');

    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: BIOME },
    });
    expect(response.statusCode).toBe(403);
    expect((response.json() as { reason: string }).reason).toBe('holding_too_small');
  });

  it('still lets in an account with no wallet at all, which Phase 10 closes', async () => {
    // `allowAccountsWithoutWallet` is deliberately on: development and CI
    // accounts have no wallet, and Phase 10 makes a wallet the only way to
    // obtain an account at all. Asserted rather than left implicit, so the day
    // it is turned off this test is what says so.
    const device = await registerDevice(harness.app);
    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: BIOME },
    });
    expect(response.statusCode).toBe(201);
  });

  it('refuses a second run while one is open, and says which', async () => {
    const device = await player();
    const first = await startRun(device);

    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: BIOME },
    });
    expect(response.statusCode).toBe(409);
    expect((response.json() as { run: { id: string } }).run.id).toEqual(first.id);
  });

  it('refuses a biome nobody has authored', async () => {
    const device = await player();
    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: 'the_gold_room' },
    });
    expect(response.statusCode).toBe(404);
  });
});

describe('claiming', () => {
  it('mints once however many times one index is asked for', async () => {
    const device = await player();
    const run = await startRun(device);

    const first = await claim(device, run.id, 0);
    const second = await claim(device, run.id, 0);
    const third = await claim(device, run.id, 0);

    expect(first.status).toBe(201);
    expect(second.status).toBe(200);
    expect(second.body.duplicate).toBe(true);
    expect(second.body.items).toEqual(first.body.items);
    expect(third.body.items).toEqual(first.body.items);
  });

  it('refuses an index past the floor it issued', async () => {
    const device = await player();
    const run = await startRun(device);

    const response = await claim(device, run.id, run.sources);
    expect(response.status).toBe(409);
  });

  it('gives a whole floor no more than the floor had', async () => {
    // The budget is the protection. Claiming as fast as possible must yield
    // exactly what playing properly yields, only sooner.
    const device = await player();
    const run = await startRun(device);

    for (let index = 0; index < run.sources; index += 1) await claim(device, run.id, index);
    await claim(device, run.id, run.sources);

    const { rows } = await harness.db.query<{ count: string }>(
      'SELECT count(*)::text FROM run_loot_claims WHERE run_id = $1',
      [run.id],
    );
    expect(Number(rows[0]?.count)).toBe(run.sources);
  });

  it('will not let one player claim from another player s run', async () => {
    const owner = await player();
    const thief = await player();
    const run = await startRun(owner);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/claims`,
      headers: asDevice(thief),
      payload: { index: 0 },
    });
    // 404, not 403. A 403 confirms the run exists.
    expect(response.statusCode).toBe(404);
  });
});

describe('the safe box', () => {
  it('refuses more than the two by two box holds', async () => {
    const device = await player();
    const run = await startRun(device);

    // Everything the floor yields, which is far more than four cells.
    const carried: string[] = [];
    for (let index = 0; index < run.sources && carried.length < 4; index += 1) {
      const result = await claim(device, run.id, index);
      carried.push(...(result.body.items ?? []).map((item) => item.id));
    }

    const response = await harness.app.inject({
      method: 'PUT',
      url: `/v1/runs/${run.id}/safe-box`,
      headers: asDevice(device),
      payload: { items: carried.slice(0, 4) },
    });

    // Four one-cell items fit; anything bigger does not. Either answer is
    // correct - what must never happen is a 500 or a silent acceptance of more
    // than four cells.
    expect([200, 409]).toContain(response.statusCode);
    const { rows } = await harness.db.query<{ definition: string }>(
      `SELECT definition FROM items WHERE run_id = $1 AND in_safe_box`,
      [run.id],
    );
    const cells = rows.reduce((total, row) => {
      const size = catalogue.items.get(row.definition)?.gridSize ?? [1, 1];
      return total + size[0] * size[1];
    }, 0);
    expect(cells).toBeLessThanOrEqual(4);
  });

  it('refuses a list longer than the box could ever hold', async () => {
    const device = await player();
    const run = await startRun(device);
    const response = await harness.app.inject({
      method: 'PUT',
      url: `/v1/runs/${run.id}/safe-box`,
      headers: asDevice(device),
      payload: { items: Array.from({ length: 5 }, () => run.id) },
    });
    expect(response.statusCode).toBe(400);
  });
});

describe('extracting', () => {
  it('brings everything home', async () => {
    const device = await player();
    const run = await startRun(device);
    const looted = await claimSomething(device, run.id, run.sources);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/extract`,
      headers: asDevice(device),
    });
    expect(response.statusCode).toBe(200);

    const stashed = (await stashItems(harness.db, device.accountId)).map((item) => item.id);
    for (const id of looted) expect(stashed).toContain(id);
  });

  it('banks once however many times it is asked', async () => {
    const device = await player();
    const run = await startRun(device);
    await claimSomething(device, run.id, run.sources);

    for (let attempt = 0; attempt < 3; attempt += 1) {
      const response = await harness.app.inject({
        method: 'POST',
        url: `/v1/runs/${run.id}/extract`,
        headers: asDevice(device),
      });
      expect(response.statusCode).toBe(200);
    }

    const { rows } = await harness.db.query<{ count: string }>(
      `SELECT count(*)::text FROM items WHERE account_id = $1 AND location = 'stash'`,
      [device.accountId],
    );
    const first = Number(rows[0]?.count);
    expect(first).toBeGreaterThan(0);

    // And nothing was minted a second time by the repeats.
    const { rows: total } = await harness.db.query<{ count: string }>(
      'SELECT count(*)::text FROM items WHERE account_id = $1',
      [device.accountId],
    );
    expect(Number(total[0]?.count)).toBe(first);
  });

  it('frees the account to start another run', async () => {
    const device = await player();
    const first = await startRun(device);
    await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${first.id}/extract`,
      headers: asDevice(device),
    });
    const second = await startRun(device);
    expect(second.id).not.toEqual(first.id);
  });
});

describe('dying', () => {
  it('forfeits everything that was at risk', async () => {
    const device = await player();
    const run = await startRun(device);
    const carried = await claimSomething(device, run.id, run.sources);

    await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/die`,
      headers: asDevice(device),
    });

    const { rows } = await harness.db.query<{ id: string; location: string }>(
      'SELECT id, location FROM items WHERE id = ANY($1::uuid[])',
      [carried],
    );
    for (const row of rows) expect(row.location).toBe('lost');
  });

  it('brings the safe box home anyway', async () => {
    const device = await player();
    const run = await startRun(device);
    const carried = await claimSomething(device, run.id, run.sources);
    const banked = carried[0];
    if (banked === undefined) throw new Error('nothing to bank');

    const put = await harness.app.inject({
      method: 'PUT',
      url: `/v1/runs/${run.id}/safe-box`,
      headers: asDevice(device),
      payload: { items: [banked] },
    });
    expect(put.statusCode).toBe(200);

    await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/die`,
      headers: asDevice(device),
    });

    const stashed = (await stashItems(harness.db, device.accountId)).map((item) => item.id);
    expect(stashed).toContain(banked);
  });

  it('keeps a lost item rather than erasing it', async () => {
    // A player asking where their sword went deserves an answer.
    const device = await player();
    const run = await startRun(device);
    const carried = await claimSomething(device, run.id, run.sources);

    await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/die`,
      headers: asDevice(device),
    });

    const { rows } = await harness.db.query<{ count: string }>(
      'SELECT count(*)::text FROM items WHERE id = ANY($1::uuid[])',
      [carried],
    );
    expect(Number(rows[0]?.count)).toBe(carried.length);
  });
});

describe('descending', () => {
  it('moves the depth, and only the server moves it', async () => {
    const device = await player();
    const run = await startRun(device);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/descend`,
      headers: asDevice(device),
    });
    expect(response.statusCode).toBe(200);
    expect((response.json() as { run: { depth: number } }).run.depth).toBe(2);
  });

  it('refuses to descend a run that is over', async () => {
    const device = await player();
    const run = await startRun(device);
    await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/extract`,
      headers: asDevice(device),
    });

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/descend`,
      headers: asDevice(device),
    });
    expect(response.statusCode).toBe(409);
  });
});

describe('abandoning', () => {
  it('settles the run rather than leaving it open for ever', async () => {
    // The game never had a way to say this: RunOutcome.ABANDONED exists and no
    // production code ever passed it, so quitting mid-run settled nothing and
    // the open run then blocked every future one.
    const device = await player();
    const run = await startRun(device);
    await claimSomething(device, run.id, run.sources);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/abandon`,
      headers: asDevice(device),
    });
    expect(response.statusCode).toBe(200);
    expect((response.json() as { outcome: string }).outcome).toBe('abandoned');

    // And the player can descend again.
    await expect(startRun(device)).resolves.toBeDefined();
  });

  it('costs the player what dying costs them', async () => {
    const device = await player();
    const run = await startRun(device);
    const carried = await claimSomething(device, run.id, run.sources);

    await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/abandon`,
      headers: asDevice(device),
    });

    const { rows } = await harness.db.query<{ location: string }>(
      'SELECT location FROM items WHERE id = ANY($1::uuid[])',
      [carried],
    );
    for (const row of rows) expect(row.location).toBe('lost');
  });
});
