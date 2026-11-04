/**
 * Looks (decision 0072): a character is made in a look of four choices from the fixed lists the
 * game ships, and an account keeps up to five looks by name to wear on the next one.
 *
 * - A character is made in the look asked for, and in its body's own without one, as the stash
 *   answers it (and an instance's loadout: instance_runs.test.ts).
 * - A look with a colour off its list, a part the game has not, or a choice that is not a whole
 *   number is refused, and nothing is made.
 * - Saved looks are kept by name in the order first saved; saving under a kept name replaces it
 *   in its place; a sixth name is refused; forgetting one frees its place.
 * - A name the game would not keep is refused, and the lists are the shared schema's.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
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
import { lookFrom, lookNameFrom } from '../src/characters/looks.js';

const ONE = 10n ** 18n;

let harness: Harness;

beforeAll(async () => {
  harness = await startHarness();
});
afterAll(async () => harness.close());
beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

/** A device that holds enough to be let in. */
async function player(): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  return device;
}

async function send(
  device: RegisteredDevice,
  method: 'GET' | 'POST' | 'PUT' | 'DELETE',
  url: string,
  payload?: Record<string, unknown>,
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method,
    url,
    headers: { ...asDevice(device), 'idempotency-key': randomUUID() },
    ...(payload === undefined ? {} : { payload }),
  });
  return { status: response.statusCode, body: response.json() };
}

async function lookOfLiving(device: RegisteredDevice): Promise<unknown> {
  const answer = await send(device, 'GET', '/v1/stash');
  expect(answer.status).toBe(200);
  return (answer.body['character'] as { look: unknown } | null)?.look;
}

interface SavedRow {
  name: string;
  look: Record<string, number>;
}

async function saved(device: RegisteredDevice): Promise<SavedRow[]> {
  const answer = await send(device, 'GET', '/v1/looks');
  expect(answer.status).toBe(200);
  expect(answer.body['mostSaved']).toBe(5);
  return answer.body['looks'] as SavedRow[];
}

const CRIMSON_GILT = { cloth: 1, leather: 0, metal: 4, skin: 2 };

describe('the look a character is made in', () => {
  it('is the one asked for, as the stash answers it', async () => {
    const device = await player();
    const made = await send(device, 'POST', '/v1/characters', {
      classId: 'knight',
      look: CRIMSON_GILT,
    });
    expect(made.status, JSON.stringify(made.body)).toBe(200);
    expect((made.body['character'] as { look: unknown }).look).toEqual(CRIMSON_GILT);
    expect(await lookOfLiving(device)).toEqual(CRIMSON_GILT);
  });

  it("is its body's own without one, and a part left out is its own", async () => {
    const plain = await player();
    await send(plain, 'POST', '/v1/characters', { classId: 'ranger' });
    expect(await lookOfLiving(plain)).toEqual({});
    const partial = await player();
    await send(partial, 'POST', '/v1/characters', { classId: 'mystic', look: { cloth: 3 } });
    expect(await lookOfLiving(partial)).toEqual({ cloth: 3, leather: 0, metal: 0, skin: 0 });
  });

  it('refuses a colour off its list, a part the game has not, and a choice not whole', async () => {
    const device = await player();
    for (const look of [{ cloth: 9 }, { metal: -1 }, { hair: 2 }, { skin: 1.5 }, { cloth: '2' }]) {
      const refused = await send(device, 'POST', '/v1/characters', { classId: 'knight', look });
      expect(refused.status, JSON.stringify(look)).toBe(400);
      expect(refused.body['error']).toBe('bad_look');
    }
    // And nothing was made: the account can still make one.
    expect(await lookOfLiving(device)).toBeUndefined();
    const made = await send(device, 'POST', '/v1/characters', { classId: 'knight' });
    expect(made.status).toBe(200);
  });
});

describe('saved looks', () => {
  it('are kept by name in the order first saved, and replaced in their place', async () => {
    const device = await registerDevice(harness.app);
    expect(await saved(device)).toEqual([]);
    expect(
      (await send(device, 'PUT', '/v1/looks/Grave%20Red', { look: CRIMSON_GILT })).status,
    ).toBe(200);
    await send(device, 'PUT', '/v1/looks/Ash', { look: { cloth: 5 } });
    const replaced = await send(device, 'PUT', '/v1/looks/Grave%20Red', { look: { skin: 6 } });
    expect(replaced.status).toBe(200);
    expect((replaced.body['look'] as SavedRow).name).toBe('Grave Red');
    const rows = await saved(device);
    expect(rows.map((row) => row.name)).toEqual(['Grave Red', 'Ash']);
    expect(rows[0]!.look).toEqual({ cloth: 0, leather: 0, metal: 0, skin: 6 });
  });

  it('refuses a sixth name, and forgetting one frees its place', async () => {
    const device = await registerDevice(harness.app);
    for (const name of ['One', 'Two', 'Three', 'Four', 'Five']) {
      expect((await send(device, 'PUT', `/v1/looks/${name}`, { look: {} })).status).toBe(200);
    }
    const sixth = await send(device, 'PUT', '/v1/looks/Six', { look: {} });
    expect(sixth.status).toBe(409);
    expect(sixth.body['error']).toBe('too_many_looks');
    // A kept name is still saved over when the book is full.
    expect((await send(device, 'PUT', '/v1/looks/Three', { look: { cloth: 2 } })).status).toBe(200);
    const forgotten = await send(device, 'DELETE', '/v1/looks/Two');
    expect(forgotten.status).toBe(200);
    expect((await send(device, 'DELETE', '/v1/looks/Two')).status).toBe(404);
    expect((await send(device, 'PUT', '/v1/looks/Six', { look: {} })).status).toBe(200);
    expect((await saved(device)).map((row) => row.name)).toEqual([
      'One',
      'Three',
      'Four',
      'Five',
      'Six',
    ]);
  });

  it('are one account’s alone', async () => {
    const mine = await registerDevice(harness.app);
    const theirs = await registerDevice(harness.app);
    await send(mine, 'PUT', '/v1/looks/Mine', { look: CRIMSON_GILT });
    expect(await saved(theirs)).toEqual([]);
    expect((await send(theirs, 'DELETE', '/v1/looks/Mine')).status).toBe(404);
    expect(await saved(mine)).toHaveLength(1);
  });

  it('refuses a name the game would not keep, and a look off the lists', async () => {
    const device = await registerDevice(harness.app);
    for (const name of ['%20%20', 'a'.repeat(25), 'semi%3Bcolon', 'tab%09bed', '%3Cb%3E']) {
      const refused = await send(device, 'PUT', `/v1/looks/${name}`, { look: {} });
      expect(refused.status, name).toBe(400);
      expect(refused.body['error']).toBe('bad_name');
    }
    const offList = await send(device, 'PUT', '/v1/looks/Fine', { look: { leather: 6 } });
    expect(offList.status).toBe(400);
    expect(offList.body['error']).toBe('bad_look');
    // Trimmed and single spaced, as the game keeps one.
    expect(
      (await send(device, 'PUT', "/v1/looks/%20Dead%20%20Man's-Coat%20", { look: {} })).status,
    ).toBe(200);
    expect((await saved(device)).map((row) => row.name)).toEqual(["Dead Man's-Coat"]);
  });
});

describe('the lists', () => {
  it('are the shared schema’s: a choice for each colour the game offers, its own among them', async () => {
    const rules = (await testCatalogue()).classes.looks;
    expect(Object.fromEntries(rules.parts)).toEqual({ cloth: 9, leather: 6, metal: 5, skin: 7 });
    expect(rules.mostSaved).toBe(5);
    expect(rules.longestName).toBe(24);
    expect(lookFrom(rules, { cloth: 8, leather: 5, metal: 4, skin: 6 })).not.toBeNull();
    expect(lookFrom(rules, [])).toBeNull();
    expect(lookFrom(rules, null)).toBeNull();
    expect(lookNameFrom(rules, '  Moss   and  Bone ')).toBe('Moss and Bone');
    expect(lookNameFrom(rules, 42)).toBeNull();
  });
});
