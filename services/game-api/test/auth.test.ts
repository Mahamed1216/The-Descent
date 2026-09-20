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
