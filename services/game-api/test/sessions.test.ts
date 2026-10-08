/**
 * The rule the whole trust boundary rests on.
 *
 * > The account id comes from the session, never from the request.
 *
 * There is no endpoint that owns value yet, so this suite mounts a small route
 * that reports whichever account the session resolved to. That is enough to
 * prove the property now, while it is cheap to prove, rather than after a dozen
 * handlers have been written against it.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, truncateAll, type Harness } from './helpers.js';
import { accountOf, requireSession } from '../src/auth/sessions.js';

let harness: Harness;

beforeAll(async () => {
  harness = await startHarness({
    // A stand-in for every authenticated endpoint 9c and 9d will add.
    routes: (app, deps) => {
      app.get(
        '/v1/test/whoami',
        { preHandler: requireSession(deps.db, deps.cache) },
        async (request) => ({ account_id: accountOf(request) }),
      );
    },
  });
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

describe('resolving who is asking', () => {
  it('reports the account the token belongs to', async () => {
    const device = await registerDevice(harness.app);

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/test/whoami',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });

    expect(response.statusCode).toBe(200);
    expect(response.json()).toEqual({ account_id: device.accountId });
  });

  it('refuses a request with no token', async () => {
    const response = await harness.app.inject({ method: 'GET', url: '/v1/test/whoami' });
    expect(response.statusCode).toBe(401);
  });

  it('refuses a token that was never issued', async () => {
    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/test/whoami',
      headers: { authorization: 'Bearer made-up-token' },
    });
    expect(response.statusCode).toBe(401);
  });

  it('refuses a header that is not a bearer token', async () => {
    const device = await registerDevice(harness.app);
    for (const header of [device.accessToken, `Basic ${device.accessToken}`, 'Bearer', 'Bearer ']) {
      const response = await harness.app.inject({
        method: 'GET',
        url: '/v1/test/whoami',
        headers: { authorization: header },
      });
      expect(response.statusCode, `header ${JSON.stringify(header)}`).toBe(401);
    }
  });
});

describe('naming somebody else', () => {
  it('ignores an account id in the query string', async () => {
    // The attack this service exists to make impossible. Asking as one account
    // and naming another must return the asker, every time.
    const mine = await registerDevice(harness.app);
    const theirs = await registerDevice(harness.app);

    const response = await harness.app.inject({
      method: 'GET',
      url: `/v1/test/whoami?account_id=${theirs.accountId}`,
      headers: { authorization: `Bearer ${mine.accessToken}` },
    });

    expect(response.json()).toEqual({ account_id: mine.accountId });
  });

  it('ignores an account id in a header', async () => {
    const mine = await registerDevice(harness.app);
    const theirs = await registerDevice(harness.app);

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/test/whoami',
      headers: {
        authorization: `Bearer ${mine.accessToken}`,
        'x-account-id': theirs.accountId,
      },
    });

    expect(response.json()).toEqual({ account_id: mine.accountId });
  });
});

describe('ending access', () => {
  it('stops honouring a session the moment it is revoked', async () => {
    const device = await registerDevice(harness.app);
    await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/logout',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/test/whoami',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });
    expect(response.statusCode).toBe(401);
  });

  it('stops honouring a live token once the account is suspended', async () => {
    // The reason suspension is checked on every request rather than only at
    // sign-in: otherwise a suspended player keeps playing until their access
    // token happens to expire.
    const device = await registerDevice(harness.app);
    await harness.db.query("UPDATE accounts SET status = 'suspended'");

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/test/whoami',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });

    expect(response.statusCode).toBe(403);
    // With when it ends (decision 0064): never, for one set by hand with no end.
    expect(response.json()).toEqual({ error: 'account_suspended', until: null });
  });

  it('drops the session of an account it just suspended', async () => {
    const device = await registerDevice(harness.app);
    await harness.db.query("UPDATE accounts SET status = 'suspended'");
    await harness.app.inject({
      method: 'GET',
      url: '/v1/test/whoami',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });

    expect(await harness.cache.keys('session:*')).toHaveLength(0);
  });
});
