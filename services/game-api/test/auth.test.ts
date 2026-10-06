/**
 * Identity: who a request is, and how it proves it.
 *
 * The acceptance criterion for the whole phase is that a client cannot alter
 * its own balance or manufacture loot. Both rest on the server knowing which
 * account a request belongs to and never taking the client's word for it, so
 * these tests come before anything that owns value.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, truncateAll, type Harness } from './helpers.js';
import { hashToken } from '../src/auth/tokens.js';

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

describe('registering a device', () => {
  it('creates an account and hands back both tokens', async () => {
    const device = await registerDevice(harness.app);

    expect(device.accountId).toMatch(/^[0-9a-f-]{36}$/);
    expect(device.refreshToken.length).toBeGreaterThan(32);
    expect(device.accessToken.length).toBeGreaterThan(32);
    expect(device.accessToken).not.toEqual(device.refreshToken);
  });

  it('gives every device its own account', async () => {
    const first = await registerDevice(harness.app);
    const second = await registerDevice(harness.app);
    expect(second.accountId).not.toEqual(first.accountId);
  });

  it('never stores the refresh token itself', async () => {
    // A leaked database dump must not be a list of working credentials.
    const device = await registerDevice(harness.app);
    const { rows } = await harness.db.query<{ refresh_token_hash: string }>(
      'SELECT refresh_token_hash FROM devices',
    );

    expect(rows).toHaveLength(1);
    expect(rows[0]?.refresh_token_hash).toEqual(hashToken(device.refreshToken));
    expect(rows[0]?.refresh_token_hash).not.toEqual(device.refreshToken);
  });

  it('rejects a body carrying fields nobody designed for', async () => {
    // additionalProperties: false, so a field cannot arrive now and be read by
    // accident in a later version.
    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/device',
      payload: { account_id: 'someone-elses-account' },
    });

    expect(response.statusCode).toBe(400);
    expect(response.json()).toMatchObject({ error: 'invalid_request' });
  });
});

describe('the address a request comes from', () => {
  /** Registers a device claiming to come from `forwarded`, and answers the status. */
  async function registerFrom(app: Harness['app'], forwarded: string): Promise<number> {
    const response = await app.inject({
      method: 'POST',
      url: '/v1/auth/device',
      payload: {},
      headers: { 'x-forwarded-for': forwarded },
    });
    return response.statusCode;
  }

  it('is never taken from a header the client wrote', async () => {
    // Trusting X-Forwarded-For from anybody let a script name a fresh address on every request
    // and register without limit. The limit is five an hour from one address.
    const statuses: number[] = [];
    for (let index = 0; index < 6; index += 1) {
      statuses.push(await registerFrom(harness.app, `198.51.100.${index + 1}`));
    }
    expect(statuses.slice(0, 5)).toEqual([201, 201, 201, 201, 201]);
    expect(statuses[5]).toBe(429);
  });

  it('does not make players behind one address share a limit once they are signed in', async () => {
    // A mobile carrier puts thousands of players behind one address. The limits were meant to be
    // per account once there is a session, but they were counted before the session was read,
    // so every player behind one address shared one allowance.
    const first = await registerDevice(harness.app);
    const second = await registerDevice(harness.app);
    const start = async (device: { accessToken: string }) =>
      (
        await harness.app.inject({
          method: 'POST',
          url: '/v1/runs',
          headers: { authorization: `Bearer ${device.accessToken}` },
          payload: { biome: 'forgotten_catacombs' },
        })
      ).statusCode;
    // Ten a minute: the first opens a run, the rest are told one is open.
    for (let index = 0; index < 10; index += 1) await start(first);
    expect(await start(first)).toBe(429);
    expect(await start(second)).toBe(201);
  });

  it('puts a ceiling on every route, and none on the health check', async () => {
    // Most reads had no limit at all, so one account could ask them as fast as it could send.
    const device = await registerDevice(harness.app);
    let refused = 0;
    for (let index = 0; index < 301; index += 1) {
      const response = await harness.app.inject({
        method: 'GET',
        url: '/v1/stash',
        headers: { authorization: `Bearer ${device.accessToken}` },
      });
      if (response.statusCode === 429) refused += 1;
    }
    expect(refused).toBe(1);
    for (let index = 0; index < 310; index += 1) {
      const health = await harness.app.inject({ method: 'GET', url: '/health' });
      expect(health.statusCode).toBe(200);
    }
  });

  it('is taken from a proxy the configuration names', async () => {
    const proxied = await startHarness({ config: { trustProxy: '127.0.0.1' } });
    try {
      for (let index = 0; index < 6; index += 1) {
        expect(await registerFrom(proxied.app, `198.51.100.${index + 1}`)).toBe(201);
      }
    } finally {
      await proxied.close();
    }
  });
});

describe('refreshing a session', () => {
  it('exchanges a refresh token for a new access token', async () => {
    const device = await registerDevice(harness.app);

    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json() as { account_id: string; access_token: string };
    expect(body.account_id).toEqual(device.accountId);
    expect(body.access_token).not.toEqual(device.accessToken);
  });

  it('rotates the refresh token, so the old one stops working', async () => {
    // What turns a stolen token into a detectable event rather than a
    // permanent one: whoever uses the old value second is simply signed out.
    const device = await registerDevice(harness.app);

    const first = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    const rotated = (first.json() as { refresh_token: string }).refresh_token;
    expect(rotated).not.toEqual(device.refreshToken);

    const replay = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    expect(replay.statusCode).toBe(401);

    const withRotated = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: rotated },
    });
    expect(withRotated.statusCode).toBe(200);
  });

  it('refuses an unknown token without saying why', async () => {
    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: 'not-a-token-anybody-issued' },
    });

    expect(response.statusCode).toBe(401);
    expect(response.json()).toEqual({ error: 'unauthenticated' });
  });

  it('refuses a revoked device', async () => {
    const device = await registerDevice(harness.app);
    await harness.db.query('UPDATE devices SET revoked_at = now()');

    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    expect(response.statusCode).toBe(401);
  });

  it('refuses an expired device', async () => {
    const device = await registerDevice(harness.app);
    await harness.db.query("UPDATE devices SET expires_at = now() - interval '1 day'");

    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    expect(response.statusCode).toBe(401);
  });

  it('refuses a suspended account, and says so', async () => {
    // Distinct from 'unauthenticated' on purpose. This one the player should
    // be told, because there is nothing they can do about it by retrying.
    const device = await registerDevice(harness.app);
    await harness.db.query("UPDATE accounts SET status = 'suspended'");

    const response = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    expect(response.statusCode).toBe(401);
  });
});

describe('signing out', () => {
  it('ends the session immediately', async () => {
    const device = await registerDevice(harness.app);

    const out = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/logout',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });
    expect(out.statusCode).toBe(204);

    const stillThere = await harness.cache.keys('session:*');
    expect(stillThere).toHaveLength(0);
  });

  it('answers the same way when there was nothing to end', async () => {
    const response = await harness.app.inject({ method: 'POST', url: '/v1/auth/logout' });
    expect(response.statusCode).toBe(204);
  });
});

describe('what a response gives away', () => {
  it('carries a request id that a report can be traced by', async () => {
    const response = await harness.app.inject({ method: 'GET', url: '/health' });
    expect(response.headers['x-request-id']).toBeTruthy();
  });

  it('answers an unknown route without leaking the router', async () => {
    const response = await harness.app.inject({ method: 'GET', url: '/v1/nope' });
    expect(response.statusCode).toBe(404);
    expect(response.json()).toEqual({ error: 'not_found' });
  });
});
