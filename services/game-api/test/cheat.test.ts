/**
 * Everything a modified client would try, and the answer it gets.
 *
 * This suite is the acceptance criterion written out: *the client cannot
 * manufacture loot or alter its own balance*. Every test here is an attack, and
 * every one of them must fail. If one of these ever starts passing, the service
 * has stopped doing the only job it exists for.
 *
 * It is deliberately written from the attacker's side rather than the feature's.
 * The other suites check that the game works; this one checks that the ways
 * round it do not, which is a different question and needs asking separately.
 *
 * **What this suite does not claim.** A modified client can still lie about the
 * *journey*: claim a container it never walked to, or survive a fight it should
 * have lost. It gains time, not value, because the loot for a run is decided
 * before the client can ask for any of it. Closing that needs server-side
 * simulation, which is Phase 11. `docs/THREAT_MODEL.md` says so plainly rather
 * than leaving an impression that this is airtight.
 */

import { randomUUID } from 'node:crypto';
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
import { ASSET, balanceOf, purseFor, record, systemPurse } from '../src/economy/ledger.js';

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

async function player(tokens = 100_000n): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(tokens * ONE), 'chain');
  await record(harness.db, {
    from: { purseId: await systemPurse(harness.db, 'treasury') },
    to: { purseId: await purseFor(harness.db, device.accountId) },
    amount: String(1_000n * ONE),
    reason: 'test:funding',
  });
  return device;
}

async function openRun(device: RegisteredDevice): Promise<{ id: string; sources: number }> {
  const response = await harness.app.inject({
    method: 'POST',
    url: '/v1/runs',
    headers: asDevice(device),
    payload: { biome: BIOME },
  });
  const run = (response.json() as { run: { id: string } }).run;
  return { id: run.id, sources: await declareTypicalFloor(harness.app, device, run.id, BIOME) };
}

async function balance(accountId: string): Promise<bigint> {
  return BigInt(await balanceOf(harness.db, await purseFor(harness.db, accountId, ASSET)));
}

describe('forging an identity', () => {
  it('cannot name another account in the body', async () => {
    // The single rule that makes altering *another* player's state impossible
    // rather than merely hard: the account comes from the session and never
    // from the request.
    const attacker = await player();
    const victim = await player();

    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(attacker),
      payload: { biome: BIOME, accountId: victim.accountId, account_id: victim.accountId },
    });

    // Refused outright rather than silently ignored, because a field nobody
    // designed for arriving is worth hearing about.
    expect(response.statusCode).toBe(400);
  });

  it('cannot act with no session at all', async () => {
    const response = await harness.app.inject({ method: 'GET', url: '/v1/stash' });
    expect(response.statusCode).toBe(401);
  });

  it('cannot act with a token it made up', async () => {
    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/stash',
      headers: { authorization: `Bearer ${randomUUID()}${randomUUID()}` },
    });
    expect(response.statusCode).toBe(401);
  });

  it('cannot keep using a session after it is revoked', async () => {
    const device = await player();
    await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/logout',
      headers: asDevice(device),
      payload: {},
    });

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/stash',
      headers: asDevice(device),
    });
    expect(response.statusCode).toBe(401);
  });
});

describe('reaching another account', () => {
  it('cannot read another player s stash', async () => {
    const attacker = await player();
    const victim = await player();
    await harness.db.query(
      `INSERT INTO items (account_id, definition, rarity, quality, condition,
                          location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 9, 1.0, 1.0, 'stash', 0, 0, 'test')`,
      [victim.accountId, [...catalogue.items.keys()][0]],
    );

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/stash',
      headers: asDevice(attacker),
    });
    expect(response.statusCode).toBe(200);
    expect((response.json() as { items: unknown[] }).items).toHaveLength(0);
  });

  it('cannot claim from another player s run, and is not told it exists', async () => {
    const attacker = await player();
    const victim = await player();
    const run = await openRun(victim);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/claims`,
      headers: asDevice(attacker),
      payload: { index: 0 },
    });
    // 404 rather than 403. A 403 confirms the run exists, which is itself a
    // fact about somebody else's account.
    expect(response.statusCode).toBe(404);
  });

  it('cannot extract another player s run into its own stash', async () => {
    const attacker = await player();
    const victim = await player();
    const run = await openRun(victim);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/extract`,
      headers: asDevice(attacker),
    });
    expect(response.statusCode).toBe(404);

    const { rows } = await harness.db.query<{ state: string }>(
      'SELECT state FROM runs WHERE id = $1',
      [run.id],
    );
    expect(rows[0]?.state).toBe('active');
  });

  it('cannot spend from another player s purse', async () => {
    const attacker = await player();
    const victim = await player();
    const { rows } = await harness.db.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition,
                          location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 5, 0.5, 0.3, 'stash', 0, 0, 'test') RETURNING id`,
      [victim.accountId, [...catalogue.items.keys()][0]],
    );
    const victimItem = rows[0]?.id;
    const before = await balance(victim.accountId);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/items/${victimItem}/repair`,
      headers: { ...asDevice(attacker), 'idempotency-key': randomUUID() },
      payload: {},
    });

    expect(response.statusCode).toBe(404);
    expect(await balance(victim.accountId)).toEqual(before);
  });
});

describe('manufacturing loot', () => {
  it('cannot claim past the floor s own budget', async () => {
    const device = await player();
    const run = await openRun(device);

    for (const index of [run.sources, run.sources + 1, 4000]) {
      const response = await harness.app.inject({
        method: 'POST',
        url: `/v1/runs/${run.id}/claims`,
        headers: asDevice(device),
        payload: { index },
      });
      expect(response.statusCode).toBeGreaterThanOrEqual(400);
    }
  });

  it('cannot mint twice by replaying one claim', async () => {
    const device = await player();
    const run = await openRun(device);

    const replies = [];
    for (let attempt = 0; attempt < 8; attempt += 1) {
      const response = await harness.app.inject({
        method: 'POST',
        url: `/v1/runs/${run.id}/claims`,
        headers: asDevice(device),
        payload: { index: 0 },
      });
      replies.push(response.json() as { items: { id: string }[] });
    }

    const minted = new Set(replies.flatMap((reply) => reply.items.map((item) => item.id)));
    const { rows } = await harness.db.query<{ count: string }>(
      'SELECT count(*)::text FROM items WHERE account_id = $1',
      [device.accountId],
    );
    expect(Number(rows[0]?.count)).toBe(minted.size);
  });

  it('cannot multiply the budget by opening many runs', async () => {
    // The single-active-run rule. Without it a client starts twenty runs and
    // claims from all of them, which multiplies the floor's loot budget by
    // twenty, and the budget is the whole protection.
    const device = await player();
    await openRun(device);

    for (let attempt = 0; attempt < 5; attempt += 1) {
      const response = await harness.app.inject({
        method: 'POST',
        url: '/v1/runs',
        headers: asDevice(device),
        payload: { biome: BIOME },
      });
      expect(response.statusCode).toBe(409);
    }

    const { rows } = await harness.db.query<{ count: string }>(
      `SELECT count(*)::text FROM runs WHERE account_id = $1 AND state = 'active'`,
      [device.accountId],
    );
    expect(Number(rows[0]?.count)).toBe(1);
  });

  it('cannot ask for the loot it wants', async () => {
    // Nothing in a claim names an item, a rarity or a table. The only thing the
    // client says is which index, and it cannot see what any index holds.
    const device = await player();
    const run = await openRun(device);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/claims`,
      headers: asDevice(device),
      payload: { index: 0, rarity: 9, definition: [...catalogue.items.keys()][0] },
    });
    expect(response.statusCode).toBe(400);
  });

  it('cannot go deeper without descending', async () => {
    // Depth drives loot quality and what the floor yields, and it was a client
    // value before this.
    const device = await player();
    const run = await openRun(device);

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/descend`,
      headers: asDevice(device),
      payload: { depth: 40 },
    });
    expect(response.statusCode).toBe(400);

    const { rows } = await harness.db.query<{ depth: number }>(
      'SELECT depth FROM runs WHERE id = $1',
      [run.id],
    );
    expect(rows[0]?.depth).toBe(1);
  });

  it('cannot claim from a run it already finished', async () => {
    const device = await player();
    const run = await openRun(device);
    await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/extract`,
      headers: asDevice(device),
    });

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${run.id}/claims`,
      headers: asDevice(device),
      payload: { index: 1 },
    });
    expect(response.statusCode).toBe(409);
  });

  it('cannot bank more than the safe box holds', async () => {
    const device = await player();
    const run = await openRun(device);
    const carried: string[] = [];
    for (let index = 0; index < run.sources && carried.length < 10; index += 1) {
      const reply = await harness.app.inject({
        method: 'POST',
        url: `/v1/runs/${run.id}/claims`,
        headers: asDevice(device),
        payload: { index },
      });
      carried.push(...(reply.json() as { items: { id: string }[] }).items.map((i) => i.id));
    }

    const response = await harness.app.inject({
      method: 'PUT',
      url: `/v1/runs/${run.id}/safe-box`,
      headers: asDevice(device),
      payload: { items: carried },
    });
    expect(response.statusCode).toBe(400);
  });
});

describe('altering its own balance', () => {
  it('cannot name the price of anything', async () => {
    const device = await player();
    const { rows } = await harness.db.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition,
                          location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 8, 0.9, 0.2, 'stash', 0, 0, 'test') RETURNING id`,
      [device.accountId, [...catalogue.items.keys()][0]],
    );

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/items/${rows[0]?.id}/repair`,
      headers: { ...asDevice(device), 'idempotency-key': randomUUID() },
      payload: { price: 0, amount: '0', cost: 0 },
    });
    expect(response.statusCode).toBe(400);
  });

  it('cannot spend past its balance', async () => {
    const device = await registerDevice(harness.app);
    const { rows } = await harness.db.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition,
                          location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 9, 1.0, 0.1, 'stash', 0, 0, 'test') RETURNING id`,
      [device.accountId, [...catalogue.items.keys()][0]],
    );

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/items/${rows[0]?.id}/repair`,
      headers: { ...asDevice(device), 'idempotency-key': randomUUID() },
      payload: {},
    });
    expect(response.statusCode).toBe(402);
    expect(await balance(device.accountId)).toEqual(0n);
  });

  it('cannot get a third re-roll at any price', async () => {
    // The load-bearing anti pay-to-win rule. Without the cap, the route from
    // buying tokens to owning the best sword in the game is to re-roll one item
    // until it is perfect.
    const device = await player();
    const { rows } = await harness.db.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition,
                          location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 1, 0.5, 1.0, 'stash', 0, 0, 'test') RETURNING id`,
      [device.accountId, [...catalogue.items.keys()][0]],
    );
    const item = rows[0]?.id;

    for (let attempt = 0; attempt < 6; attempt += 1) {
      await harness.app.inject({
        method: 'POST',
        url: `/v1/items/${item}/reroll`,
        headers: { ...asDevice(device), 'idempotency-key': randomUUID() },
        payload: {},
      });
    }

    const { rows: after } = await harness.db.query<{ reroll_count: number }>(
      'SELECT reroll_count FROM items WHERE id = $1',
      [item],
    );
    expect(after[0]?.reroll_count).toBeLessThanOrEqual(2);
  });

  it('cannot rewrite the ledger it has already written', async () => {
    // Enforced by database grant rather than by the application being careful.
    // Rewriting history is not something this service is capable of doing
    // wrong, which is a stronger claim than "it does not".
    const device = await player();
    await expect(
      harness.db.query(
        `UPDATE ledger_entries SET amount = 0 WHERE id = (SELECT min(id) FROM ledger_entries)`,
      ),
    ).rejects.toThrow();
    expect(device).toBeDefined();
  });

  it('cannot make currency appear by repeating a request', async () => {
    const device = await player();
    const before = await balance(device.accountId);
    const { rows } = await harness.db.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition,
                          location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 4, 0.5, 0.3, 'stash', 0, 0, 'test') RETURNING id`,
      [device.accountId, [...catalogue.items.keys()][0]],
    );
    const key = randomUUID();

    let charged = 0n;
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const response = await harness.app.inject({
        method: 'POST',
        url: `/v1/items/${rows[0]?.id}/repair`,
        headers: { ...asDevice(device), 'idempotency-key': key },
        payload: {},
      });
      if (response.statusCode === 200) {
        charged = BigInt((response.json() as { charged: string }).charged);
      }
    }

    expect(before - (await balance(device.accountId))).toEqual(charged);
  });
});

describe('breaking the stash', () => {
  it('cannot declare a footprint smaller than the item has', async () => {
    const device = await player();
    let big = '';
    let cells = 0;
    for (const [id, item] of catalogue.items) {
      const area = item.gridSize[0] * item.gridSize[1];
      if (area > cells) {
        cells = area;
        big = id;
      }
    }
    if (cells < 2) return;

    const made: string[] = [];
    for (let index = 0; index < 2; index += 1) {
      const { rows } = await harness.db.query<{ id: string }>(
        `INSERT INTO items (account_id, definition, rarity, quality, condition,
                            location, stash_x, stash_y, minted_from)
         VALUES ($1, $2, 1, 0.5, 1.0, 'stash', $3, 8, 'test') RETURNING id`,
        [device.accountId, big, index * 4],
      );
      const id = rows[0]?.id;
      if (id !== undefined) made.push(id);
    }

    const response = await harness.app.inject({
      method: 'PUT',
      url: '/v1/stash/placements',
      headers: asDevice(device),
      payload: {
        placements: [
          { itemId: made[0], x: 0, y: 0, gridSize: [1, 1] },
          { itemId: made[1], x: 0, y: 0 },
        ],
      },
    });
    // The declared size is refused by the schema; the overlap would be refused
    // by the footprint from the server's own copy of the definition.
    expect(response.statusCode).toBeGreaterThanOrEqual(400);
  });

  it('cannot place an item outside the grid', async () => {
    const device = await player();
    const { rows } = await harness.db.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition,
                          location, stash_x, stash_y, minted_from)
       VALUES ($1, $2, 1, 0.5, 1.0, 'stash', 0, 0, 'test') RETURNING id`,
      [device.accountId, [...catalogue.items.keys()][0]],
    );

    for (const cell of [
      { x: 99, y: 0 },
      { x: 0, y: 99 },
      { x: -1, y: 0 },
    ]) {
      const response = await harness.app.inject({
        method: 'PUT',
        url: '/v1/stash/placements',
        headers: asDevice(device),
        payload: { placements: [{ itemId: rows[0]?.id, ...cell }] },
      });
      expect(response.statusCode).toBeGreaterThanOrEqual(400);
    }
  });
});
