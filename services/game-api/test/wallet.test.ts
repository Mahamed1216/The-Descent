/**
 * Wallet sign-in (decision 0047): the device grant, approved by a Sign-In with Ethereum signature.
 *
 * Signed here with ordinary wallet keys made fresh for each test and never kept; smart-contract
 * wallets, which need a chain to ask, are the chain suite's (test/chain). What must hold:
 * - a wallet signs in to its own account, or links to the account that asked, and only after the
 *   game has confirmed it;
 * - a replayed, expired, wrong-chain, wrong-domain or tampered message is refused by name, and
 *   so is a signature from any other wallet;
 * - only the game's device code collects a session, and it is never stored;
 * - on testnet, an account without a wallet cannot start a run.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { generatePrivateKey, privateKeyToAccount, type PrivateKeyAccount } from 'viem/accounts';
import { createSiweMessage, parseSiweMessage } from 'viem/siwe';
import {
  asDevice,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { hashToken } from '../src/auth/tokens.js';
import { MAX_ATTEMPTS, STATEMENT } from '../src/auth/wallet.js';
import { recordHolding } from '../src/economy/entry.js';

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

interface Started {
  device_code: string;
  user_code: string;
  verification_uri: string;
  verification_uri_complete: string;
  expires_in: number;
  interval: number;
}

function newWallet(): PrivateKeyAccount {
  return privateKeyToAccount(generatePrivateKey());
}

async function post(url: string, payload: object, headers: Record<string, string> = {}) {
  return harness.app.inject({ method: 'POST', url, payload, headers });
}

/** Begins a sign-in, or a link for `device` when given. */
async function start(device?: RegisteredDevice): Promise<Started> {
  const response =
    device === undefined
      ? await post('/v1/auth/wallet/start', {})
      : await post('/v1/auth/wallet/link', {}, asDevice(device));
  expect(response.statusCode).toBe(201);
  return response.json() as Started;
}

/** What the page is given for `wallet` to sign. */
async function challenge(started: Started, wallet: PrivateKeyAccount): Promise<string> {
  const response = await post('/v1/auth/wallet/challenge', {
    user_code: started.user_code,
    address: wallet.address,
  });
  expect(response.statusCode).toBe(200);
  return (response.json() as { message: string }).message;
}

async function verify(started: Started, message: string, signature: string) {
  return post('/v1/auth/wallet/verify', { user_code: started.user_code, message, signature });
}

/** The page's whole part: `wallet` is given its message and signs it. */
async function approve(started: Started, wallet: PrivateKeyAccount) {
  const message = await challenge(started, wallet);
  const signature = await wallet.signMessage({ message });
  const response = await verify(started, message, signature);
  expect(response.statusCode).toBe(200);
  return { message, signature };
}

async function poll(started: Started) {
  return (await post('/v1/auth/wallet/poll', { device_code: started.device_code })).json() as {
    status: string;
    address?: string;
    linking?: boolean;
  };
}

async function finish(started: Started) {
  return post('/v1/auth/wallet/finish', { device_code: started.device_code });
}

/** A whole sign-in by `wallet`, confirmed by the game. */
async function signIn(wallet: PrivateKeyAccount) {
  const started = await start();
  await approve(started, wallet);
  const response = await finish(started);
  expect(response.statusCode).toBe(200);
  return response.json() as {
    account_id: string;
    wallet_address: string;
    linked: boolean;
    refresh_token: string;
    access_token: string;
  };
}

/** A message like the one issued, changed by `change`, for the same nonce and wallet. */
function altered(message: string, change: Partial<Parameters<typeof createSiweMessage>[0]>) {
  const parsed = parseSiweMessage(message);
  return createSiweMessage({
    address: parsed.address!,
    chainId: parsed.chainId!,
    domain: parsed.domain!,
    nonce: parsed.nonce!,
    uri: parsed.uri!,
    version: '1',
    statement: parsed.statement!,
    issuedAt: parsed.issuedAt!,
    expirationTime: parsed.expirationTime!,
    requestId: parsed.requestId!,
    ...change,
  });
}

describe('signing a wallet in', () => {
  it('signs a new wallet in to an account of its own, which then holds that wallet', async () => {
    const wallet = newWallet();
    const signedIn = await signIn(wallet);
    expect(signedIn.linked).toBe(false);
    expect(signedIn.wallet_address).toBe(wallet.address.toLowerCase());

    const account = await harness.app.inject({
      method: 'GET',
      url: '/v1/account',
      headers: { authorization: `Bearer ${signedIn.access_token}` },
    });
    // A wallet's new account has no name yet: the game asks for one next (decision 0052).
    expect(account.json()).toEqual({
      account_id: signedIn.account_id,
      wallet_address: wallet.address.toLowerCase(),
      username: null,
      skulls: { red: 0, purple: 0 },
    });

    // The refresh token is an ordinary device's, and rotates like one.
    const refreshed = await post('/v1/auth/refresh', { refresh_token: signedIn.refresh_token });
    expect(refreshed.statusCode).toBe(200);
    expect((refreshed.json() as { account_id: string }).account_id).toBe(signedIn.account_id);
  });

  it('signs a known wallet back in to the account it already has', async () => {
    const wallet = newWallet();
    const first = await signIn(wallet);
    const second = await signIn(wallet);
    expect(second.account_id).toBe(first.account_id);
    const { rows } = await harness.db.query('SELECT id FROM accounts');
    expect(rows).toHaveLength(1);
  });

  it('writes the message itself, bound to this page, this chain, the code and five minutes', async () => {
    const started = await start();
    const wallet = newWallet();
    const parsed = parseSiweMessage(await challenge(started, wallet));
    expect(parsed.domain).toBe('127.0.0.1:8080');
    expect(parsed.uri).toBe('http://127.0.0.1:8080');
    expect(parsed.chainId).toBe(31_337);
    expect(parsed.address).toBe(wallet.address);
    expect(parsed.requestId).toBe(started.user_code);
    expect(parsed.statement).toBe(STATEMENT);
    const lasts = parsed.expirationTime!.getTime() - parsed.issuedAt!.getTime();
    expect(lasts).toBeLessThanOrEqual(5 * 60 * 1000);
    expect(started.verification_uri_complete).toBe(
      `http://127.0.0.1:8080/connect?code=${started.user_code}`,
    );
  });

  it('hands out nothing for a wallet that was asked to sign and has not', async () => {
    // Anyone can have a message issued to any address; only a signature makes it theirs.
    const started = await start();
    const someoneElses = newWallet();
    await challenge(started, someoneElses);
    expect((await poll(started)).status).toBe('pending');
    const refused = await finish(started);
    expect(refused.statusCode).toBe(409);
    expect(refused.json()).toEqual({ error: 'not_approved' });
    const { rows } = await harness.db.query('SELECT id FROM accounts');
    expect(rows).toHaveLength(0);
  });

  it('hands out nothing before the game has confirmed the wallet', async () => {
    const started = await start();
    expect((await poll(started)).status).toBe('pending');
    expect((await finish(started)).json()).toEqual({ error: 'not_approved' });

    const wallet = newWallet();
    await approve(started, wallet);
    // As though the game waited its interval before asking again.
    await harness.db.query('UPDATE wallet_sign_ins SET polled_at = NULL');
    expect(await poll(started)).toEqual({
      status: 'approved',
      address: wallet.address.toLowerCase(),
      linking: false,
    });
  });

  it('hands out one session per sign-in', async () => {
    const started = await start();
    await approve(started, newWallet());
    expect((await finish(started)).statusCode).toBe(200);
    const again = await finish(started);
    expect(again.statusCode).toBe(409);
    expect(again.json()).toEqual({ error: 'already_finished' });
  });

  it('lets the game turn away a wallet its player does not know', async () => {
    const started = await start();
    await approve(started, newWallet());
    const cancelled = await post('/v1/auth/wallet/cancel', { device_code: started.device_code });
    expect(cancelled.statusCode).toBe(204);
    expect((await finish(started)).json()).toEqual({ error: 'refused' });
    const { rows } = await harness.db.query('SELECT id FROM accounts');
    expect(rows).toHaveLength(0);
  });

  it('tells a game that asks too often to slow down', async () => {
    const started = await start();
    expect((await poll(started)).status).toBe('pending');
    expect((await poll(started)).status).toBe('slow_down');
  });

  it('forgets a sign-in after ten minutes', async () => {
    const started = await start();
    await harness.db.query(`UPDATE wallet_sign_ins SET expires_at = now() - interval '1 second'`);
    expect((await poll(started)).status).toBe('expired');
    const late = await post('/v1/auth/wallet/challenge', {
      user_code: started.user_code,
      address: newWallet().address,
    });
    expect(late.statusCode).toBe(410);
  });

  it('never stores the device code, only its hash', async () => {
    const started = await start();
    const { rows } = await harness.db.query<Record<string, unknown>>(
      'SELECT * FROM wallet_sign_ins',
    );
    expect(rows[0]?.['device_code_hash']).toBe(hashToken(started.device_code));
    expect(Object.values(rows[0] ?? {})).not.toContain(started.device_code);
  });

  it('will not finish a sign-in for a suspended account', async () => {
    const wallet = newWallet();
    const first = await signIn(wallet);
    await harness.db.query(`UPDATE accounts SET status = 'suspended' WHERE id = $1`, [
      first.account_id,
    ]);
    const started = await start();
    await approve(started, wallet);
    expect((await finish(started)).json()).toEqual({ error: 'account_suspended' });
  });
});

describe('refusing what was not signed as asked', () => {
  it('refuses a signature from any other wallet, and gives up after six tries', async () => {
    const started = await start();
    const asked = newWallet();
    const message = await challenge(started, asked);
    const stranger = newWallet();
    const signature = await stranger.signMessage({ message });

    for (let attempt = 2; attempt <= MAX_ATTEMPTS; attempt += 1) {
      const refused = await verify(started, message, signature);
      expect(refused.statusCode).toBe(401);
      expect(refused.json()).toEqual({ error: 'bad_signature' });
    }
    expect((await poll(started)).status).toBe('refused');
    const after = await verify(started, message, await asked.signMessage({ message }));
    expect(after.json()).toEqual({ error: 'refused' });
  });

  it('refuses a replayed signature, on its own sign-in and on another', async () => {
    const started = await start();
    const wallet = newWallet();
    const { message, signature } = await approve(started, wallet);
    const replayed = await verify(started, message, signature);
    expect(replayed.json()).toEqual({ error: 'not_challenged' });

    const another = await start();
    await challenge(another, wallet);
    const elsewhere = await verify(another, message, signature);
    expect(elsewhere.json()).toEqual({ error: 'wrong_nonce' });
  });

  it('refuses a message signed after it expired', async () => {
    const started = await start();
    const wallet = newWallet();
    const message = await challenge(started, wallet);
    await harness.db.query(
      `UPDATE wallet_sign_ins SET message_expires_at = now() - interval '1 second'`,
    );
    const late = await verify(started, message, await wallet.signMessage({ message }));
    expect(late.statusCode).toBe(410);
    expect(late.json()).toEqual({ error: 'expired' });
  });

  it('refuses a message for another chain', async () => {
    const started = await start();
    const wallet = newWallet();
    const message = altered(await challenge(started, wallet), { chainId: 1 });
    const refused = await verify(started, message, await wallet.signMessage({ message }));
    expect(refused.json()).toEqual({ error: 'wrong_chain' });
  });

  it('refuses a message for another site', async () => {
    const started = await start();
    const wallet = newWallet();
    const message = altered(await challenge(started, wallet), {
      domain: 'descent-rewards.example',
      uri: 'https://descent-rewards.example',
    });
    const refused = await verify(started, message, await wallet.signMessage({ message }));
    expect(refused.json()).toEqual({ error: 'wrong_domain' });
  });

  it('refuses a message changed in any other way', async () => {
    const started = await start();
    const wallet = newWallet();
    const message = altered(await challenge(started, wallet), {
      statement: 'Sign in to The Descent and give away everything.',
    });
    const refused = await verify(started, message, await wallet.signMessage({ message }));
    expect(refused.json()).toEqual({ error: 'not_the_message' });
  });

  it('refuses a message issued to one wallet and signed by another', async () => {
    const started = await start();
    const asked = newWallet();
    const other = newWallet();
    const message = altered(await challenge(started, asked), { address: other.address });
    const refused = await verify(started, message, await other.signMessage({ message }));
    expect(refused.json()).toEqual({ error: 'wrong_address' });
  });

  it('refuses a code nobody is waiting on', async () => {
    const response = await post('/v1/auth/wallet/challenge', {
      user_code: 'BCDF-GHJK',
      address: newWallet().address,
    });
    expect(response.statusCode).toBe(404);
    expect(response.json()).toEqual({ error: 'no_such_sign_in' });
  });
});

describe('linking a wallet to an account', () => {
  it('links a wallet to the signed-in account that asked, once its game confirms it', async () => {
    const device = await registerDevice(harness.app);
    const started = await start(device);
    const wallet = newWallet();
    await approve(started, wallet);
    const answered = await poll(started);
    expect(answered.linking).toBe(true);

    const linked = await finish(started);
    expect(linked.json()).toEqual({
      account_id: device.accountId,
      wallet_address: wallet.address.toLowerCase(),
      linked: true,
    });
    const account = await harness.app.inject({
      method: 'GET',
      url: '/v1/account',
      headers: asDevice(device),
    });
    expect((account.json() as { wallet_address: string }).wallet_address).toBe(
      wallet.address.toLowerCase(),
    );
  });

  it('will not link a wallet that another account has', async () => {
    const wallet = newWallet();
    await signIn(wallet);
    const device = await registerDevice(harness.app);
    const started = await start(device);
    await approve(started, wallet);
    const refused = await finish(started);
    expect(refused.statusCode).toBe(409);
    expect(refused.json()).toEqual({ error: 'wallet_taken' });
  });

  it('will not link a second wallet to an account that has one', async () => {
    const device = await registerDevice(harness.app);
    const first = await start(device);
    await approve(first, newWallet());
    expect((await finish(first)).statusCode).toBe(200);

    const second = await start(device);
    await approve(second, newWallet());
    const refused = await finish(second);
    expect(refused.json()).toEqual({ error: 'account_has_wallet' });
  });

  it('needs a session to ask for a link', async () => {
    const response = await post('/v1/auth/wallet/link', {});
    expect(response.statusCode).toBe(401);
  });
});

describe('the page a wallet signs on', () => {
  it('is served with a policy that lets it run only its own script and talk only here', async () => {
    const page = await harness.app.inject({ method: 'GET', url: '/connect?code=BCDF-GHJK' });
    expect(page.statusCode).toBe(200);
    expect(page.headers['content-type']).toContain('text/html');
    const policy = String(page.headers['content-security-policy']);
    expect(policy).toContain("default-src 'none'");
    expect(policy).toContain("script-src 'self'");
    expect(policy).toContain("connect-src 'self'");
    expect(policy).toContain("frame-ancestors 'none'");
    expect(page.headers['x-frame-options']).toBe('DENY');
    expect(page.body).toContain('/connect.js');

    const script = await harness.app.inject({ method: 'GET', url: '/connect.js' });
    expect(script.headers['content-type']).toContain('text/javascript');
    expect(script.body).toContain('eip6963:requestProvider');
    expect(script.body).not.toMatch(/https?:\/\//);
  });
});

describe('who may play on testnet', () => {
  let testnet: Harness;

  beforeAll(async () => {
    testnet = await startHarness({ config: { allowAccountsWithoutWallet: false } });
  });

  afterAll(async () => {
    await testnet.close();
  });

  beforeEach(async () => {
    await truncateAll(testnet.db);
    await testnet.cache.flushdb();
  });

  it('turns away an account with no wallet, and lets one with a wallet and its holding in', async () => {
    const device = await registerDevice(testnet.app);
    const refused = await testnet.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: 'forgotten_catacombs' },
    });
    expect(refused.statusCode).toBe(403);
    expect(refused.json()).toEqual({ error: 'not_entitled', reason: 'no_wallet' });

    const wallet = newWallet();
    await testnet.db.query('UPDATE accounts SET wallet_address = $1 WHERE id = $2', [
      wallet.address.toLowerCase(),
      device.accountId,
    ]);
    await recordHolding(testnet.db, wallet.address, String(50_000n * 10n ** 18n), 'chain');
    const allowed = await testnet.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: asDevice(device),
      payload: { biome: 'forgotten_catacombs' },
    });
    expect(allowed.statusCode).toBe(201);
  });
});
