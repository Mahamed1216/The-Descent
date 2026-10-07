/**
 * Usernames (decision 0052): what a name may be, that it is unique ignoring case even when two
 * players ask at once, that nobody can take a name the moment its owner gives it up, and the
 * limit on changes.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { refusalOf } from '../src/accounts/usernames.js';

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

async function choose(device: RegisteredDevice, username: string) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/account/username',
    headers: asDevice(device),
    payload: { username },
  });
}

async function account(device: RegisteredDevice): Promise<Record<string, unknown>> {
  const response = await harness.app.inject({
    method: 'GET',
    url: '/v1/account',
    headers: asDevice(device),
  });
  return response.json() as Record<string, unknown>;
}

describe('what a name may be', () => {
  it('has the right shape: 3 to 16 letters, digits or underscores, a letter first', () => {
    for (const fine of ['Ash', 'Wanderer', 'grave_digger_99', 'A'.repeat(16)]) {
      expect(refusalOf(fine), fine).toBeNull();
    }
    for (const wrong of ['ab', 'A'.repeat(17), '1abc', '_lead', 'has space', 'émile', 'dash-ed']) {
      expect(refusalOf(wrong), wrong).toBe('bad_shape');
    }
  });

  it('never reads as a wallet address', () => {
    expect(refusalOf('Ox7099abcd')).toBe('looks_like_address');
    expect(refusalOf('oxBEEF12')).toBe('looks_like_address');
    expect(refusalOf('Oxford')).toBeNull();
    expect(refusalOf('Fox1999')).toBeNull();
  });

  it("never passes for the game's staff or partners, though such words may sit inside others", () => {
    for (const reserved of [
      'AdminBob',
      'BobAdmin',
      'the_mod',
      'RobinHoodFan',
      'Descent_Guide',
      'Gm_Bob',
    ]) {
      expect(refusalOf(reserved), reserved).toBe('reserved');
    }
    for (const fine of ['Badminton', 'Modesty', 'Devon', 'Gemma']) {
      expect(refusalOf(fine), fine).toBeNull();
    }
  });

  it('refuses offensive words, with digits read as the letters they imitate', () => {
    expect(refusalOf('Sh1tLord')).toBe('offensive');
    expect(refusalOf('big_ass')).toBe('offensive');
    expect(refusalOf('W4nk')).toBe('offensive');
    // Innocent words that hold a short one inside them are not refused.
    for (const fine of ['Cassandra', 'Essex', 'Therapist', 'Swanky', 'Peacock']) {
      expect(refusalOf(fine), fine).toBeNull();
    }
  });
});

describe('choosing a name', () => {
  it('gives the account a name it may have, and the account says so', async () => {
    const someone = await registerDevice(harness.app);
    expect((await account(someone))['username']).toBeNull();
    const chosen = await choose(someone, 'Wanderer');
    expect(chosen.statusCode).toBe(200);
    expect(chosen.json()).toEqual({ username: 'Wanderer' });
    expect((await account(someone))['username']).toBe('Wanderer');
  });

  it('refuses by name, saying why, and asks nothing else of the request', async () => {
    const someone = await registerDevice(harness.app);
    expect((await choose(someone, '1abc')).json()).toEqual({ error: 'bad_shape' });
    expect((await choose(someone, 'AdminBob')).json()).toEqual({ error: 'reserved' });
    expect((await choose(someone, 'Sh1tLord')).json()).toEqual({ error: 'offensive' });
    expect((await choose(someone, 'Ox7099abcd')).json()).toEqual({ error: 'looks_like_address' });
    const extra = await harness.app.inject({
      method: 'POST',
      url: '/v1/account/username',
      headers: asDevice(someone),
      payload: { username: 'Wanderer', account_id: 'someone-else' },
    });
    expect(extra.statusCode).toBe(400);
    expect((await account(someone))['username']).toBeNull();
  });

  it('keeps names unique ignoring case, even when two players ask at once', async () => {
    const first = await registerDevice(harness.app);
    const second = await registerDevice(harness.app);
    expect((await choose(first, 'Wanderer')).statusCode).toBe(200);
    const clash = await choose(second, 'wanderer');
    expect(clash.statusCode).toBe(409);
    expect(clash.json()).toEqual({ error: 'taken' });

    const third = await registerDevice(harness.app);
    const fourth = await registerDevice(harness.app);
    const answers = await Promise.all([
      choose(third, 'Gravekeeper'),
      choose(fourth, 'GRAVEKEEPER'),
    ]);
    expect(answers.map((answer) => answer.statusCode).sort()).toEqual([200, 409]);
  });

  it('changes nothing when asked again for the name it already has', async () => {
    const someone = await registerDevice(harness.app);
    await choose(someone, 'Wanderer');
    expect((await choose(someone, 'Wanderer')).json()).toEqual({ username: 'Wanderer' });
    const { rows } = await harness.db.query(
      'SELECT 1 FROM username_history WHERE account_id = $1',
      [someone.accountId],
    );
    expect(rows).toHaveLength(1);
  });

  it('lets the first name change once for free, then once every 30 days', async () => {
    const someone = await registerDevice(harness.app);
    expect((await choose(someone, 'Frist')).statusCode).toBe(200);
    expect((await choose(someone, 'First')).statusCode).toBe(200);
    const soon = await choose(someone, 'Second');
    expect(soon.statusCode).toBe(409);
    const body = soon.json() as { error: string; until: string };
    expect(body.error).toBe('too_soon');
    const days = (Date.parse(body.until) - Date.now()) / 86_400_000;
    expect(days).toBeGreaterThan(29.9);
    expect(days).toBeLessThanOrEqual(30);

    await harness.db.query(
      `UPDATE accounts SET username_changed_at = now() - interval '31 days' WHERE id = $1`,
      [someone.accountId],
    );
    expect((await choose(someone, 'Second')).json()).toEqual({ username: 'Second' });
  });

  it('holds a name its owner gave up for 30 days, so nobody can take it at once', async () => {
    const owner = await registerDevice(harness.app);
    const other = await registerDevice(harness.app);
    await choose(owner, 'Alpha');
    await choose(owner, 'Beta');

    const held = await choose(other, 'alpha');
    expect(held.statusCode).toBe(409);
    expect((held.json() as { error: string }).error).toBe('recently_used');
    // Its old owner may take it back.
    await harness.db.query(
      `UPDATE accounts SET username_changed_at = now() - interval '31 days' WHERE id = $1`,
      [owner.accountId],
    );
    expect((await choose(owner, 'Alpha')).statusCode).toBe(200);
    await harness.db.query(
      `UPDATE accounts SET username_changed_at = now() - interval '31 days' WHERE id = $1`,
      [owner.accountId],
    );
    expect((await choose(owner, 'Gamma')).statusCode).toBe(200);

    // Thirty days after it was given up, it is anybody's.
    await harness.db.query(
      `UPDATE username_history SET released_at = now() - interval '31 days'
        WHERE account_id = $1 AND released_at IS NOT NULL`,
      [owner.accountId],
    );
    expect((await choose(other, 'Alpha')).json()).toEqual({ username: 'Alpha' });
  });
});
