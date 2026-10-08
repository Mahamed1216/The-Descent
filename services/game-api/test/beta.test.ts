/**
 * The closed beta's door (decision 0064): the terms first, then an invite, before any signed-in
 * route but the door's own; suspensions that end; the pages; and the operator's command.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { startHarness, registerDevice, asDevice, truncateAll, type Harness } from './helpers.js';
import { endExpiredSuspensions, hashCode, mintInvites, normalizeCode } from '../src/beta/beta.js';
import { runAdmin } from '../src/admin.js';

const VERSION = '2026-10-08-draft';
let harness: Harness;

beforeAll(async () => {
  harness = await startHarness({
    config: { betaInviteOnly: true, termsVersion: VERSION, minimumAge: 18 },
  });
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

function as(device: Awaited<ReturnType<typeof registerDevice>>) {
  return asDevice(device);
}

async function stash(device: Awaited<ReturnType<typeof registerDevice>>) {
  return harness.app.inject({ method: 'GET', url: '/v1/stash', headers: as(device) });
}

async function acceptTerms(device: Awaited<ReturnType<typeof registerDevice>>, body: object) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/beta/terms',
    headers: as(device),
    payload: body,
  });
}

async function redeem(device: Awaited<ReturnType<typeof registerDevice>>, code: string) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/beta/redeem',
    headers: as(device),
    payload: { code },
  });
}

describe('the door', () => {
  it('asks for the terms, then an invite, and then lets the account in', async () => {
    const device = await registerDevice(harness.app);
    expect((await stash(device)).json()).toEqual({ error: 'terms_needed', version: VERSION });

    const status = await harness.app.inject({
      method: 'GET',
      url: '/v1/beta/status',
      headers: as(device),
    });
    expect(status.statusCode).toBe(200);
    expect(status.json()).toMatchObject({
      invite_only: true,
      invited: false,
      terms_needed: true,
      terms_version: VERSION,
      minimum_age: 18,
    });

    expect((await acceptTerms(device, { version: VERSION, adult: true })).statusCode).toBe(204);
    expect((await stash(device)).json()).toEqual({ error: 'not_invited' });

    const { codes } = await mintInvites(harness.db, 1, 1, 30, 'for a test');
    expect((await redeem(device, codes[0] ?? '')).statusCode).toBe(204);
    expect((await stash(device)).statusCode).toBe(200);
  });

  it('takes only the terms served, from a player who says they are old enough', async () => {
    const device = await registerDevice(harness.app);
    const changed = await acceptTerms(device, { version: 'an-older-version', adult: true });
    expect(changed.statusCode).toBe(409);
    expect(changed.json()).toEqual({ error: 'terms_changed', version: VERSION });
    expect((await acceptTerms(device, { version: VERSION, adult: false })).statusCode).toBe(403);
    expect((await stash(device)).json()).toEqual({ error: 'terms_needed', version: VERSION });
  });

  it('spends a code once for each use it has, and never past its end', async () => {
    const [first, second, third] = [
      await registerDevice(harness.app, '10.0.0.1'),
      await registerDevice(harness.app, '10.0.0.2'),
      await registerDevice(harness.app, '10.0.0.3'),
    ];
    const { codes } = await mintInvites(harness.db, 1, 2, 30, null);
    const code = codes[0] ?? '';
    expect((await redeem(first, code)).statusCode).toBe(204);
    // Already in: redeeming again spends nothing.
    expect((await redeem(first, code)).statusCode).toBe(204);
    expect((await redeem(second, code)).statusCode).toBe(204);
    expect((await redeem(third, code)).json()).toEqual({ error: 'invalid_code' });

    const expired = await mintInvites(harness.db, 1, 5, 30, null);
    await harness.db.query(`UPDATE beta_invites SET expires_at = now() - interval '1 minute'`);
    expect((await redeem(third, expired.codes[0] ?? '')).json()).toEqual({ error: 'invalid_code' });
  });

  it('reads a code however it is typed, and keeps only its hash', async () => {
    const device = await registerDevice(harness.app);
    const { codes } = await mintInvites(harness.db, 1, 1, null, null);
    const code = codes[0] ?? '';
    expect(code).toMatch(/^[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){3}$/);
    expect(normalizeCode(code.toLowerCase().replaceAll('-', ' '))).toBe(code.replaceAll('-', ''));
    expect((await redeem(device, code.toLowerCase().replaceAll('-', ''))).statusCode).toBe(204);
    const { rows } = await harness.db.query<{ code_hash: string }>(
      'SELECT code_hash FROM beta_invites',
    );
    expect(rows[0]?.code_hash).toBe(hashCode(code));
    expect(JSON.stringify(rows)).not.toContain(code.replaceAll('-', ''));
  });

  it('is never in the way of signing in, or of the door itself', async () => {
    const device = await registerDevice(harness.app);
    const refreshed = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    expect(refreshed.statusCode).toBe(200);
  });
});

describe('a suspension', () => {
  it('refuses everything until its end, says until when, and then is over', async () => {
    const device = await registerDevice(harness.app);
    await harness.db.query(
      `UPDATE accounts SET status = 'suspended', suspended_until = now() + interval '1 day',
              suspension_reason = 'harassment', invited_at = now(), terms_version = $1`,
      [VERSION],
    );
    const refused = await stash(device);
    expect(refused.statusCode).toBe(403);
    expect(refused.json()).toMatchObject({ error: 'account_suspended' });
    expect(refused.json().until).not.toBeNull();
    const refresh = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    expect(refresh.statusCode).toBe(401);

    await harness.db.query(`UPDATE accounts SET suspended_until = now() - interval '1 minute'`);
    const again = await harness.app.inject({
      method: 'POST',
      url: '/v1/auth/refresh',
      payload: { refresh_token: device.refreshToken },
    });
    expect(again.statusCode).toBe(200);
    expect(await endExpiredSuspensions(harness.db)).toBe(1);
    const { rows } = await harness.db.query<{ status: string }>('SELECT status FROM accounts');
    expect(rows[0]?.status).toBe('active');
  });
});

describe('the pages', () => {
  it('serve the terms and the privacy notice with the version and the age written in', async () => {
    const terms = await harness.app.inject({ method: 'GET', url: '/terms' });
    expect(terms.statusCode).toBe(200);
    expect(terms.headers['content-type']).toContain('text/html');
    expect(terms.headers['content-security-policy']).toContain("default-src 'none'");
    expect(terms.body).toContain(VERSION);
    expect(terms.body).toContain('18 or older');
    expect(terms.body).toContain('DRAFT');
    const privacy = await harness.app.inject({ method: 'GET', url: '/privacy' });
    expect(privacy.statusCode).toBe(200);
    expect(privacy.body).toContain('ninety days');
  });
});

describe('the operator', () => {
  it('mints codes that let accounts in, and suspends an account by name', async () => {
    const said: string[] = [];
    const log = vi.spyOn(console, 'log').mockImplementation((line: unknown) => {
      said.push(String(line));
    });
    await runAdmin(harness.db, ['invites:create', '--count', '2', '--uses', '1', '--days', '7']);
    log.mockRestore();
    const codes = said.filter((line) => /^[0-9A-Z]{4}-/.test(line));
    expect(codes).toHaveLength(2);

    const device = await registerDevice(harness.app);
    await acceptTerms(device, { version: VERSION, adult: true });
    expect((await redeem(device, codes[0] ?? '')).statusCode).toBe(204);
    await harness.db.query(`UPDATE accounts SET username = 'Wren'`);

    const quiet = vi.spyOn(console, 'log').mockImplementation(() => undefined);
    await runAdmin(harness.db, ['account:suspend', 'wren', '--reason', 'cheating', '--days', '3']);
    quiet.mockRestore();
    expect((await stash(device)).statusCode).toBe(403);
    await expect(runAdmin(harness.db, ['account:suspend', 'wren'])).rejects.toThrow(/--reason/);
  });
});
