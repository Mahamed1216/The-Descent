/**
 * Spending, and the two things it must never get wrong.
 *
 * **A charge and its effect are one act.** A repair that lands without the
 * charge is free; a charge that lands without the repair takes a player's money
 * for nothing. Both halves live in one transaction and these tests are what
 * says so.
 *
 * **A retry is not a second act.** Subtler than it looks, and the first attempt
 * at these routes was wrong about it twice over. The ledger's own idempotency
 * would have refused the second *charge* while the effect went through anyway,
 * so a retried re-roll would have spent an attempt for free. And deriving the
 * key on the server - from the account, the sink and the item's version - made
 * it worse rather than better: a genuine retry arrives *after* the first call
 * committed and bumped the version, so it would have computed a fresh key and
 * charged again. The client sends the key; the server only scopes it.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { loadCatalogue, type Catalogue } from '../src/content/catalogue.js';
import {
  ASSET,
  audit,
  balanceOf,
  purseFor,
  record,
  supplyOf,
  systemPurse,
} from '../src/economy/ledger.js';
import { MAX_REROLLS } from '../src/economy/sinks.js';
import { settleBurnsOnChain } from '../src/economy/burns.js';

const ONE = 10n ** 18n;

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

/** A player with money, and no wallet gate in the way. */
async function funded(tokens: bigint = 5_000_000n): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  await record(harness.db, {
    from: { purseId: await systemPurse(harness.db, 'treasury') },
    to: { purseId: await purseFor(harness.db, device.accountId) },
    amount: String(tokens * ONE),
    reason: 'test:funding',
  });
  return device;
}

/**
 * Puts a specific item in a player's stash, as the server would have.
 *
 * Each one lands in its own corner, because the stash has a unique index on
 * (account, x, y) and two items given to one player would otherwise collide.
 */
let corner = 0;
async function give(
  accountId: string,
  definition: string,
  overrides: { condition?: number; rarity?: number; quality?: number } = {},
): Promise<string> {
  corner = (corner + 1) % 100;
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                        location, stash_x, stash_y, minted_from)
     VALUES ($1, $2, $3, $4, $5, '[]'::jsonb, 'stash', $6, $7, 'test')
     RETURNING id`,
    [
      accountId,
      definition,
      // Epic by default: the coin repair is only for the high tier now (decision 0040).
      overrides.rarity ?? 4,
      overrides.quality ?? 0.5,
      overrides.condition ?? 1.0,
      corner % 10,
      Math.floor(corner / 10),
    ],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('could not give the item');
  return id;
}

/** Any weapon the catalogue has, so the tests do not hard-code content. */
function someWeapon(): string {
  for (const [id, item] of catalogue.items) if (item.kind === 'weapon') return id;
  throw new Error('the catalogue has no weapon');
}

function someLight(): { id: string; into: string } {
  for (const [id, item] of catalogue.items) {
    const into = item.upgradesTo ?? '';
    if (item.kind === 'light' && into !== '' && catalogue.items.has(into)) return { id, into };
  }
  throw new Error('the catalogue has no upgradeable light');
}

/**
 * One request. `key` is the client's idempotency key: passing the same one
 * twice is a retry, and a fresh one is a new act.
 */
async function post(
  device: RegisteredDevice,
  itemId: string,
  path: string,
  key: string = randomUUID(),
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'POST',
    url: `/v1/items/${itemId}/${path}`,
    headers: { ...asDevice(device), 'idempotency-key': key },
    payload: {},
  });
  return { status: response.statusCode, body: response.json() as Record<string, unknown> };
}

async function balance(accountId: string): Promise<bigint> {
  return BigInt(await balanceOf(harness.db, await purseFor(harness.db, accountId, ASSET)));
}

/** What waits in burn_pending for the vault to burn it (decision 0050). */
async function pendingBurn(): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE kind = 'burn_pending' AND account_id IS NULL`,
  );
  return BigInt(rows[0]?.balance ?? '0');
}

describe('repairing', () => {
  it('charges and mends together', async () => {
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { condition: 0.4 });
    const before = await balance(device.accountId);

    const result = await post(device, item, 'repair');
    expect(result.status).toBe(200);

    const { rows } = await harness.db.query<{ condition: number }>(
      'SELECT condition FROM items WHERE id = $1',
      [item],
    );
    expect(rows[0]?.condition).toBe(1);
    expect(await balance(device.accountId)).toBeLessThan(before);
  });

  it('holds the burnt half in burn_pending, with a vault, until the vault burns it', async () => {
    settleBurnsOnChain(true);
    try {
      const device = await funded();
      const item = await give(device.accountId, someWeapon(), { condition: 0.4 });
      const burnedBefore = (await supplyOf(harness.db)).burned;

      const result = await post(device, item, 'repair');
      expect(result.status).toBe(200);
      expect(BigInt(result.body['burned'] as string)).toBeGreaterThan(0n);
      expect(await pendingBurn()).toBe(BigInt(result.body['burned'] as string));
      expect((await supplyOf(harness.db)).burned).toBe(burnedBefore);
      expect(await audit(harness.db)).toBe(true);
    } finally {
      settleBurnsOnChain(false);
    }
  });

  it('refuses an item that is barely worn', async () => {
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { condition: 0.99 });
    const before = await balance(device.accountId);

    const result = await post(device, item, 'repair');
    expect(result.status).toBe(409);
    expect(result.body['error']).toBe('nothing_to_repair');
    expect(await balance(device.accountId)).toEqual(before);
  });

  it('charges once for a request sent twice', async () => {
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { condition: 0.4 });
    const before = await balance(device.accountId);
    const key = randomUUID();

    const first = await post(device, item, 'repair', key);
    const second = await post(device, item, 'repair', key);

    expect(second.body['wasDuplicate']).toBe(true);
    expect(second.body['charged']).toEqual(first.body['charged']);
    expect(before - (await balance(device.accountId))).toEqual(
      BigInt(first.body['charged'] as string),
    );
  });

  it('lets an item be repaired again after it wears again', async () => {
    // A new act carries a new key, so it is not mistaken for a retry and
    // refused for ever.
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { condition: 0.4 });
    await post(device, item, 'repair');

    await harness.db.query('UPDATE items SET condition = 0.4 WHERE id = $1', [item]);
    const again = await post(device, item, 'repair');

    expect(again.status).toBe(200);
    expect(again.body['wasDuplicate']).toBe(false);
  });

  it('refuses a request that does not say which act it is', async () => {
    // A spend endpoint with no way to recognise a retry double-charges on any
    // dropped connection, so the key is required rather than optional.
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { condition: 0.4 });

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/items/${item}/repair`,
      headers: asDevice(device),
      payload: {},
    });
    expect(response.statusCode).toBe(400);
  });

  it('will not let one player s key reach another player s charge', async () => {
    // The key is scoped to the account, so the same string from two players is
    // two different acts.
    const first = await funded();
    const second = await funded();
    const shared = randomUUID();
    const mine = await give(first.accountId, someWeapon(), { condition: 0.4 });
    const theirs = await give(second.accountId, someWeapon(), { condition: 0.4 });

    const a = await post(first, mine, 'repair', shared);
    const b = await post(second, theirs, 'repair', shared);

    expect(a.status).toBe(200);
    expect(b.status).toBe(200);
    expect(b.body['wasDuplicate']).toBe(false);
  });

  it('will not repair somebody else s sword', async () => {
    const owner = await funded();
    const thief = await funded();
    const item = await give(owner.accountId, someWeapon(), { condition: 0.4 });

    const result = await post(thief, item, 'repair');
    // 404, not 403: a 403 confirms the item exists.
    expect(result.status).toBe(404);
  });

  it('refuses a player who cannot afford it, and takes nothing', async () => {
    const device = await registerDevice(harness.app);
    const item = await give(device.accountId, someWeapon(), { condition: 0.1 });

    const result = await post(device, item, 'repair');
    expect(result.status).toBe(402);
    expect(await balance(device.accountId)).toEqual(0n);

    const { rows } = await harness.db.query<{ condition: number }>(
      'SELECT condition FROM items WHERE id = $1',
      [item],
    );
    expect(rows[0]?.condition).toBeCloseTo(0.1);
  });
});

describe('insuring', () => {
  it('writes a policy bound to the item', async () => {
    const device = await funded();
    const item = await give(device.accountId, someWeapon());

    const result = await post(device, item, 'insure');
    expect(result.status).toBe(200);

    const { rows } = await harness.db.query<{ item_id: string; premium: string }>(
      'SELECT item_id, premium::text FROM insurance_policies WHERE account_id = $1',
      [device.accountId],
    );
    expect(rows).toHaveLength(1);
    expect(rows[0]?.item_id).toEqual(item);
  });

  it('refuses a second live policy on one item', async () => {
    // The game's own guard fell open after a restart and a player could buy the
    // same policy over and over while never being able to claim on it.
    const device = await funded();
    const item = await give(device.accountId, someWeapon());
    await post(device, item, 'insure');

    // A fresh key, so this is a real second purchase rather than a retry of the
    // first, and the refusal has to come from the policy rule itself.
    const second = await post(device, item, 'insure');

    expect(second.status).toBe(409);
    expect(second.body['error']).toBe('already_insured');
  });
});

describe('upgrading a light', () => {
  it('turns it into what it upgrades to, keeping the same row', async () => {
    const device = await funded();
    const light = someLight();
    const item = await give(device.accountId, light.id);

    const result = await post(device, item, 'upgrade-light');
    expect(result.status).toBe(200);

    const { rows } = await harness.db.query<{ definition: string }>(
      'SELECT definition FROM items WHERE id = $1',
      [item],
    );
    expect(rows[0]?.definition).toEqual(light.into);
  });

  it('refuses to upgrade something that is not a light', async () => {
    const device = await funded();
    const item = await give(device.accountId, someWeapon());
    const result = await post(device, item, 'upgrade-light');
    expect(result.status).toBe(409);
    expect(result.body['error']).toBe('wrong_kind');
  });
});

describe('re-rolling', () => {
  it('changes the item without changing how rare it is', async () => {
    // The cap is the anti pay-to-win rule; holding the rarity is the other half
    // of it. A re-roll that could move the rarity is a way to buy a Legendary.
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { rarity: 4 });

    const result = await post(device, item, 'reroll');
    expect(result.status).toBe(200);

    const { rows } = await harness.db.query<{ rarity: number; reroll_count: number }>(
      'SELECT rarity, reroll_count FROM items WHERE id = $1',
      [item],
    );
    expect(rows[0]?.rarity).toBe(4);
    expect(rows[0]?.reroll_count).toBe(1);
  });

  it('re-rolls gear only, never a thing that is not worn or a named unique', async () => {
    // A trophy keeps the weapon slot it was minted with, so a re-roll could have handed it a
    // weapon's affixes; a named unique has no band of its own, so it fell back to the lowest
    // and was spoiled, at a price set by what it had been worth.
    const device = await funded();
    const balance = await balanceOf(harness.db, await purseFor(harness.db, device.accountId));
    const unworn = [...catalogue.items.values()].find((item) => !item.wearable);
    const unique = [...catalogue.items.values()].find((item) => item.unique);
    if (unworn === undefined || unique === undefined) throw new Error('the catalogue lacks one');
    for (const [definition, rarity] of [
      [unworn.id, 1],
      [unique.id, 9],
    ] as const) {
      const item = await give(device.accountId, definition, { rarity, quality: 1 });
      const refused = await post(device, item, 'reroll');
      expect(refused.status).toBe(409);
      expect(refused.body['error']).toBe('wrong_kind');
      const { rows } = await harness.db.query<{ quality: number; reroll_count: number }>(
        'SELECT quality, reroll_count FROM items WHERE id = $1',
        [item],
      );
      expect(rows[0]).toEqual({ quality: 1, reroll_count: 0 });
    }
    expect(await balanceOf(harness.db, await purseFor(harness.db, device.accountId))).toBe(balance);
  });

  it('allows exactly two, at any price', async () => {
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { rarity: 2 });

    for (let attempt = 0; attempt < MAX_REROLLS; attempt += 1) {
      const result = await post(device, item, 'reroll');
      expect(result.status).toBe(200);
    }

    const third = await post(device, item, 'reroll');
    expect(third.status).toBe(409);
    expect(third.body['error']).toBe('out_of_rerolls');
  });

  it('does not spend an attempt on a retry', async () => {
    // The hole the ledger alone would not have closed: the charge dedupes and
    // the effect does not, so a retry costs nothing and burns an attempt.
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { rarity: 2 });

    const key = randomUUID();
    await post(device, item, 'reroll', key);
    const retry = await post(device, item, 'reroll', key);
    expect(retry.body['wasDuplicate']).toBe(true);

    const { rows } = await harness.db.query<{ reroll_count: number }>(
      'SELECT reroll_count FROM items WHERE id = $1',
      [item],
    );
    expect(rows[0]?.reroll_count).toBe(1);
  });

  it('cannot be pushed past two by the database either', async () => {
    const device = await funded();
    const item = await give(device.accountId, someWeapon());
    await expect(
      harness.db.query('UPDATE items SET reroll_count = 3 WHERE id = $1', [item]),
    ).rejects.toThrow();
  });
});

describe('what every sink takes', () => {
  it('burns half and returns half to the treasury', async () => {
    // Decision 0013 closes the loop: a hard-capped supply with no faucet cannot
    // afford a sink that only destroys.
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { condition: 0.3 });
    const treasury = await systemPurse(harness.db, 'treasury');
    const before = BigInt(await balanceOf(harness.db, treasury));

    const result = await post(device, item, 'repair');
    const charged = BigInt(result.body['charged'] as string);
    const burned = BigInt(result.body['burned'] as string);
    const toTreasury = BigInt(result.body['toTreasury'] as string);

    expect(burned + toTreasury).toEqual(charged);
    expect(BigInt(await balanceOf(harness.db, treasury)) - before).toEqual(toTreasury);
  });

  it('refuses a body carrying anything at all', async () => {
    // No mass-assignment path. A body naming a price, an account or a key is
    // refused rather than quietly ignored.
    const device = await funded();
    const item = await give(device.accountId, someWeapon(), { condition: 0.3 });

    const response = await harness.app.inject({
      method: 'POST',
      url: `/v1/items/${item}/repair`,
      headers: asDevice(device),
      payload: { price: 0, accountId: device.accountId },
    });
    expect(response.statusCode).toBe(400);
  });

  it('never lets a client name the price', async () => {
    const device = await funded();
    const cheap = await give(device.accountId, someWeapon(), { rarity: 4, condition: 0.3 });
    const dear = await give(device.accountId, someWeapon(), { rarity: 8, condition: 0.3 });

    const first = await post(device, cheap, 'repair');
    const second = await post(device, dear, 'repair');

    // Priced from the rows, so the rare one costs more. Nothing in either
    // request said anything about value.
    expect(BigInt(second.body['charged'] as string)).toBeGreaterThan(
      BigInt(first.body['charged'] as string),
    );
  });
});

describe('organ surgery', () => {
  function someOrgan(): string {
    for (const [id, item] of catalogue.items) if (item.kind === 'organ') return id;
    throw new Error('the catalogue has no organ');
  }

  /** A one-cell thing, to fill a stash with. */
  function smallThing(): string {
    for (const [id, item] of catalogue.items) {
      if (item.gridSize[0] === 1 && item.gridSize[1] === 1 && !item.wearable) return id;
    }
    throw new Error('the catalogue has nothing one cell big');
  }

  async function stashOf(
    device: RegisteredDevice,
  ): Promise<{ items: { id: string }[]; installed_organ: { id: string } | null }> {
    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/stash',
      headers: asDevice(device),
    });
    return response.json() as { items: { id: string }[]; installed_organ: { id: string } | null };
  }

  async function locationOf(itemId: string): Promise<string | undefined> {
    const { rows } = await harness.db.query<{ location: string }>(
      'SELECT location FROM items WHERE id = $1',
      [itemId],
    );
    return rows[0]?.location;
  }

  it('fits an organ into the body, out of the stash, and the stash says which', async () => {
    const device = await funded();
    const organ = await give(device.accountId, someOrgan());
    expect((await post(device, organ, 'install-organ')).status).toBe(200);

    expect(await locationOf(organ)).toBe('body');
    const stash = await stashOf(device);
    expect(stash.items.map((item) => item.id)).not.toContain(organ);
    expect(stash.installed_organ?.id).toBe(organ);
  });

  it('keeps a fitted organ from anything that moves an item out of the stash', async () => {
    // It stayed in the stash once, where it could be carried into a run, thrown away or fitted a
    // second time for a second fee while it was still fitted.
    const device = await funded();
    const organ = await give(device.accountId, someOrgan());
    await post(device, organ, 'install-organ');
    const balance = await balanceOf(harness.db, await purseFor(harness.db, device.accountId));

    expect((await post(device, organ, 'install-organ')).body['error']).toBe('not_in_stash');
    const discarded = await harness.app.inject({
      method: 'POST',
      url: '/v1/stash/discard',
      headers: asDevice(device),
      payload: { itemId: organ },
    });
    expect(discarded.statusCode).toBe(404);
    const carried = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: 'forgotten_catacombs', carry: [organ] },
    });
    expect(carried.statusCode).toBe(409);
    expect(await locationOf(organ)).toBe('body');
    expect(await balanceOf(harness.db, await purseFor(harness.db, device.accountId))).toBe(balance);
  });

  it('puts an organ taken out back in the stash', async () => {
    const device = await funded();
    const organ = await give(device.accountId, someOrgan());
    await post(device, organ, 'install-organ');
    expect((await post(device, organ, 'remove-organ')).status).toBe(200);

    expect(await locationOf(organ)).toBe('stash');
    const stash = await stashOf(device);
    expect(stash.items.map((item) => item.id)).toContain(organ);
    expect(stash.installed_organ).toBeNull();
  });

  it('refuses to take an organ out into a full stash, before charging for it', async () => {
    const device = await funded();
    const organ = await give(device.accountId, someOrgan());
    await post(device, organ, 'install-organ');
    // Every cell filled with something one cell big.
    const thing = smallThing();
    for (let y = 0; y < 10; y += 1) {
      for (let x = 0; x < 12; x += 1) {
        await harness.db.query(
          `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                              location, stash_x, stash_y, minted_from)
           VALUES ($1, $2, 1, 0.5, 1, '[]'::jsonb, 'stash', $3, $4, 'test')`,
          [device.accountId, thing, x, y],
        );
      }
    }
    const balance = await balanceOf(harness.db, await purseFor(harness.db, device.accountId));

    const refused = await post(device, organ, 'remove-organ');
    expect(refused.status).toBe(409);
    expect(refused.body['error']).toBe('no_room');
    expect(await locationOf(organ)).toBe('body');
    expect(await balanceOf(harness.db, await purseFor(harness.db, device.accountId))).toBe(balance);
  });
});
