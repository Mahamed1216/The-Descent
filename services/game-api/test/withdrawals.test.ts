/**
 * Withdrawals (decision 0049): the owner's rules, and the indexer finishing them.
 *
 * Signed here with ordinary wallet keys made fresh for each test and never kept, and checked
 * against a vault address with no chain behind it: the chain suite (test/chain) pays them from a
 * real vault. What must hold:
 * - a withdrawal goes only to the linked wallet, and only once that wallet has signed exactly
 *   it; any other signature, a changed amount, or another withdrawal's signature is refused;
 * - a newly linked wallet waits 72 hours; the limits are 100,000 a withdrawal, 100,000 an account
 *   a day and 1,000,000 a day for everyone;
 * - signing reserves the coin in `outbound`; a person looks first at anything over 25,000, at a
 *   new account's, and at one related to another account that withdrew lately, and the player is
 *   never told which;
 * - rejecting or cancelling returns the coin once; pausing stops asking and signing;
 * - the vault's Released event finishes a withdrawal once, and a release nobody asked for pauses
 *   withdrawals without touching the ledger.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { getAddress, type Address, type Hash, type Hex } from 'viem';
import { generatePrivateKey, privateKeyToAccount, type PrivateKeyAccount } from 'viem/accounts';
import {
  asDevice,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { inTransaction } from '../src/db.js';
import { audit, purseFor, record, systemPurse } from '../src/economy/ledger.js';
import { linkWallet } from '../src/economy/entry.js';
import { noteMarks } from '../src/accounts/marks.js';
import { DEVELOPMENT_MARK_KEY } from '../src/config.js';
import { mirrorVaultEvent, type VaultEvent } from '../src/chain/indexer.js';
import { uuidFromChain, uuidOnChain } from '../src/chain/vault.js';
import {
  approveReview,
  cancelWithdrawal,
  pausedBecause,
  pauseWithdrawals,
  resumeWithdrawals,
  WithdrawalRefused,
} from '../src/wallet/withdrawals.js';

const ONE = 10n ** 18n;
const CHAIN = 31_337;
const VAULT = getAddress('0x5fbdb2315678afecb367f032d93f642f64180aa3');

let harness: Harness;

beforeAll(async () => {
  harness = await startHarness({
    config: { vaultAddress: VAULT.toLowerCase(), explorerUrl: 'https://explorer.example' },
  });
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

interface Player {
  readonly device: RegisteredDevice;
  readonly wallet: PrivateKeyAccount;
}

interface Withdrawal {
  id: string;
  status: string;
  wallet: string;
  amount: string;
  user_code: string | null;
  verification_uri_complete: string | null;
  expires_at: string | null;
  tx_hash: string | null;
}

interface TypedData {
  domain: { name: string; version: string; chainId: number; verifyingContract: Address };
  types: Record<string, { name: string; type: string }[]>;
  primaryType: 'Withdrawal';
  message: {
    summary: string;
    account: string;
    to: Address;
    amount: string;
    nonce: Hex;
    expiry: string;
  };
}

function newWallet(): PrivateKeyAccount {
  return privateKeyToAccount(generatePrivateKey());
}

/**
 * A player with `tokens` in the game and a wallet linked long enough ago to have no hold, on an
 * account two days old, so nothing but the amount decides whether a person looks.
 */
async function player(tokens: bigint, remoteAddress?: string): Promise<Player> {
  const device = await registerDevice(harness.app, remoteAddress);
  const wallet = newWallet();
  await linkWallet(harness.db, device.accountId, wallet.address);
  await harness.db.query(
    `UPDATE accounts SET wallet_linked_at = NULL, created_at = now() - interval '2 days'
      WHERE id = $1`,
    [device.accountId],
  );
  if (tokens > 0n) {
    await record(harness.db, {
      from: { purseId: await systemPurse(harness.db, 'treasury') },
      to: { purseId: await purseFor(harness.db, device.accountId) },
      amount: (tokens * ONE).toString(),
      reason: 'test_grant',
    });
  }
  return { device, wallet };
}

async function ask(who: Player, tokens: string, key: string = randomUUID()) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals',
    headers: { ...asDevice(who.device), 'idempotency-key': key },
    payload: { tokens },
  });
}

async function asked(who: Player, tokens: string): Promise<Withdrawal> {
  const response = await ask(who, tokens);
  expect(response.statusCode, response.body).toBe(201);
  return response.json() as Withdrawal;
}

async function challenge(userCode: string): Promise<TypedData> {
  const response = await harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals/challenge',
    payload: { user_code: userCode },
  });
  expect(response.statusCode, response.body).toBe(200);
  return (response.json() as { typed_data: TypedData }).typed_data;
}

/** What a wallet's eth_signTypedData_v4 signs, from the page's JSON. */
async function sign(wallet: PrivateKeyAccount, typed: TypedData): Promise<Hex> {
  const { EIP712Domain: _domain, ...types } = typed.types;
  return wallet.signTypedData({
    domain: typed.domain,
    types,
    primaryType: typed.primaryType,
    message: {
      ...typed.message,
      amount: BigInt(typed.message.amount),
      expiry: BigInt(typed.message.expiry),
    },
  });
}

async function verify(userCode: string, signature: Hex) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals/verify',
    payload: { user_code: userCode, signature },
  });
}

/** Asks for `tokens`, has the linked wallet sign it, and answers the withdrawal's id. */
async function withdraw(who: Player, tokens: string): Promise<{ id: string; status: string }> {
  const withdrawal = await asked(who, tokens);
  const signed = await verify(
    withdrawal.user_code!,
    await sign(who.wallet, await challenge(withdrawal.user_code!)),
  );
  expect(signed.statusCode, signed.body).toBe(200);
  return { id: withdrawal.id, status: (signed.json() as { status: string }).status };
}

async function coin(who: Player): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE account_id = $1`,
    [who.device.accountId],
  );
  return BigInt(rows[0]?.balance ?? '0') / ONE;
}

async function system(kind: string): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    'SELECT balance::text FROM purses WHERE kind = $1 AND account_id IS NULL',
    [kind],
  );
  return BigInt(rows[0]?.balance ?? '0') / ONE;
}

async function statusOf(id: string): Promise<{ status: string; review_reason: string | null }> {
  const { rows } = await harness.db.query<{ status: string; review_reason: string | null }>(
    'SELECT status, review_reason FROM withdrawals WHERE id = $1',
    [id],
  );
  return rows[0]!;
}

describe('asking for a withdrawal and signing it', () => {
  it('goes only to the linked wallet, once it signs exactly that, and reserves the coin', async () => {
    const someone = await player(1_000n);
    const withdrawal = await asked(someone, '100');
    expect(withdrawal).toMatchObject({
      status: 'awaiting_signature',
      wallet: someone.wallet.address.toLowerCase(),
      amount: String(100n * ONE),
      verification_uri_complete: `http://127.0.0.1:8080/withdraw?code=${withdrawal.user_code}`,
    });
    // Nothing is reserved until the wallet signs.
    expect(await coin(someone)).toBe(1_000n);

    const typed = await challenge(withdrawal.user_code!);
    expect(typed.domain).toEqual({
      name: 'The Descent',
      version: '1',
      chainId: CHAIN,
      verifyingContract: VAULT,
    });
    expect(typed.message).toMatchObject({
      summary: 'Withdraw 100 tokens to this wallet',
      account: someone.device.accountId,
      to: someone.wallet.address,
      amount: String(100n * ONE),
    });

    const signed = await verify(withdrawal.user_code!, await sign(someone.wallet, typed));
    expect(signed.json()).toEqual({ status: 'approved' });
    expect(await coin(someone)).toBe(900n);
    expect(await system('outbound')).toBe(100n);
    expect(await audit(harness.db)).toBe(true);

    const followed = await harness.app.inject({
      method: 'GET',
      url: `/v1/wallet/withdrawals/${withdrawal.id}`,
      headers: asDevice(someone.device),
    });
    expect(followed.json()).toMatchObject({ status: 'approved', user_code: null });

    // Signed once is signed for good: the same signature again is refused.
    const again = await verify(withdrawal.user_code!, await sign(someone.wallet, typed));
    expect(again.statusCode).toBe(409);
    expect(again.json()).toEqual({ error: 'not_awaiting_signature' });
    expect(await coin(someone)).toBe(900n);
  });

  it('answers a retried request with the withdrawal it already made', async () => {
    const someone = await player(1_000n);
    const key = randomUUID();
    const first = (await ask(someone, '50', key)).json() as Withdrawal;
    const second = (await ask(someone, '50', key)).json() as Withdrawal;
    expect(second.id).toBe(first.id);
    const { rows } = await harness.db.query('SELECT 1 FROM withdrawals');
    expect(rows).toHaveLength(1);
  });

  it('refuses any other signature: another wallet, a changed amount, another withdrawal', async () => {
    const someone = await player(1_000n);
    const withdrawal = await asked(someone, '100');
    const typed = await challenge(withdrawal.user_code!);

    const stranger = await verify(withdrawal.user_code!, await sign(newWallet(), typed));
    expect(stranger.statusCode).toBe(401);
    expect(stranger.json()).toEqual({ error: 'bad_signature' });

    const more = { ...typed, message: { ...typed.message, amount: String(900n * ONE) } };
    const changed = await verify(withdrawal.user_code!, await sign(someone.wallet, more));
    expect(changed.json()).toEqual({ error: 'bad_signature' });

    // Asking again replaces the first, which can no longer be signed.
    const second = await asked(someone, '100');
    const forTheFirst = await verify(second.user_code!, await sign(someone.wallet, typed));
    expect(forTheFirst.json()).toEqual({ error: 'bad_signature' });
    expect((await verify(withdrawal.user_code!, await sign(someone.wallet, typed))).json()).toEqual(
      { error: 'not_awaiting_signature' },
    );
    expect(await coin(someone)).toBe(1_000n);
  });

  it('refuses a wallet changed after the withdrawal was asked for', async () => {
    const someone = await player(1_000n);
    const withdrawal = await asked(someone, '100');
    const typed = await challenge(withdrawal.user_code!);
    await linkWallet(harness.db, someone.device.accountId, newWallet().address);

    const signed = await verify(withdrawal.user_code!, await sign(someone.wallet, typed));
    expect(signed.statusCode).toBe(409);
    expect(signed.json()).toEqual({ error: 'wallet_changed' });
    expect(await coin(someone)).toBe(1_000n);
  });

  it('forgets a withdrawal nobody signed within ten minutes', async () => {
    const someone = await player(1_000n);
    const withdrawal = await asked(someone, '100');
    await harness.db.query(
      `UPDATE withdrawals SET expires_at = now() - interval '1 second' WHERE id = $1`,
      [withdrawal.id],
    );
    const late = await harness.app.inject({
      method: 'POST',
      url: '/v1/wallet/withdrawals/challenge',
      payload: { user_code: withdrawal.user_code },
    });
    expect(late.statusCode).toBe(410);
    expect(late.json()).toEqual({ error: 'expired' });

    const listed = await harness.app.inject({
      method: 'GET',
      url: '/v1/wallet/withdrawals',
      headers: asDevice(someone.device),
    });
    expect((listed.json() as { withdrawals: Withdrawal[] }).withdrawals[0]).toMatchObject({
      status: 'expired',
      user_code: null,
    });
    expect(await coin(someone)).toBe(1_000n);
  });
});

describe("the owner's rules", () => {
  it('holds withdrawals for 72 hours after a wallet is linked to an account', async () => {
    const someone = await player(1_000n);
    await linkWallet(harness.db, someone.device.accountId, someone.wallet.address);
    // Linking the same wallet again changes nothing, and starts no hold.
    expect((await ask(someone, '10')).statusCode).toBe(201);

    const other = newWallet();
    await linkWallet(harness.db, someone.device.accountId, other.address);
    const held = await ask(someone, '10');
    expect(held.statusCode).toBe(409);
    const body = held.json() as { error: string; until: string };
    expect(body.error).toBe('wallet_on_hold');
    const hours = (Date.parse(body.until) - Date.now()) / 3_600_000;
    expect(hours).toBeGreaterThan(71.9);
    expect(hours).toBeLessThanOrEqual(72);

    await harness.db.query(
      `UPDATE accounts SET wallet_linked_at = now() - interval '73 hours' WHERE id = $1`,
      [someone.device.accountId],
    );
    expect((await ask(someone, '10')).statusCode).toBe(201);
  });

  it('refuses an account with no wallet, too little, too much, and more than it holds', async () => {
    const walletless = await registerDevice(harness.app);
    const none = await harness.app.inject({
      method: 'POST',
      url: '/v1/wallet/withdrawals',
      headers: { ...asDevice(walletless), 'idempotency-key': randomUUID() },
      payload: { tokens: '10' },
    });
    expect(none.json()).toEqual({ error: 'no_wallet' });

    const someone = await player(150_000n);
    expect((await ask(someone, '0')).statusCode).toBe(400);
    expect((await ask(someone, '1.5')).statusCode).toBe(400);
    const tooMuch = await ask(someone, '100001');
    expect(tooMuch.statusCode).toBe(400);
    expect(tooMuch.json()).toEqual({ error: 'over_limit' });

    const poor = await player(10n);
    const short = await ask(poor, '11');
    expect(short.statusCode).toBe(402);
    expect(short.json()).toEqual({ error: 'insufficient_funds' });
  });

  it('caps an account at 100,000 a day and everyone at 1,000,000', async () => {
    const someone = await player(200_000n);
    expect((await withdraw(someone, '60000')).status).toBe('review');
    const over = await ask(someone, '40001');
    expect(over.statusCode).toBe(409);
    expect(over.json()).toEqual({ error: 'over_daily_limit' });
    expect((await ask(someone, '40000')).statusCode).toBe(201);

    // Others have withdrawn 890,000 today, which with the 60,000 above leaves 50,000.
    const others = await player(0n);
    await harness.db.query(
      `INSERT INTO withdrawals (account_id, wallet, amount, status, idempotency_key, user_code,
                                nonce, expires_at, signature, signed_at)
       VALUES ($1, $2, $3::numeric, 'sent', 'k', 'QQQQ-QQQQ', $4, now(), '0x00', now())`,
      [
        others.device.accountId,
        others.wallet.address.toLowerCase(),
        String(890_000n * ONE),
        `0x${'11'.repeat(32)}`,
      ],
    );
    const late = await player(100_000n);
    const crowded = await ask(late, '50001');
    expect(crowded.json()).toEqual({ error: 'over_global_limit' });
    expect((await ask(late, '50000')).statusCode).toBe(201);
  });

  it('has a person look first at large withdrawals, and never tells the player why', async () => {
    const someone = await player(100_000n);
    const large = await withdraw(someone, '25001');
    expect(large.status).toBe('review');
    expect((await statusOf(large.id)).review_reason).toBe('large');

    const followed = await harness.app.inject({
      method: 'GET',
      url: '/v1/wallet/withdrawals',
      headers: asDevice(someone.device),
    });
    const listed = followed.json() as {
      withdrawals: Record<string, unknown>[];
      rules: Record<string, unknown>;
      withdrawn_today: string;
      available: boolean;
    };
    expect(listed.withdrawals[0]).toMatchObject({ status: 'review' });
    expect(JSON.stringify(listed)).not.toContain('large');
    expect(listed.rules).toEqual({
      per_withdrawal: '100000',
      per_day: '100000',
      review_above: '25000',
      hold_hours: 72,
    });
    expect(listed.withdrawn_today).toBe(String(25_001n * ONE));
    expect(listed.available).toBe(true);
  });

  it("has a person look first at a new account's withdrawal", async () => {
    const someone = await player(1_000n);
    await harness.db.query(`UPDATE accounts SET created_at = now() WHERE id = $1`, [
      someone.device.accountId,
    ]);
    const fresh = await withdraw(someone, '10');
    expect(fresh.status).toBe('review');
    expect((await statusOf(fresh.id)).review_reason).toBe('new_account');
  });

  it('has a person look first when a related account withdrew in the last day', async () => {
    const first = await player(1_000n);
    const second = await player(1_000n);
    const stranger = await player(1_000n);
    const install = { install: 'ab'.repeat(16), address: null };
    await noteMarks(harness.db, DEVELOPMENT_MARK_KEY, first.device.accountId, install);
    await noteMarks(harness.db, DEVELOPMENT_MARK_KEY, second.device.accountId, install);

    expect((await withdraw(first, '10')).status).toBe('approved');
    const related = await withdraw(second, '10');
    expect(related.status).toBe('review');
    expect((await statusOf(related.id)).review_reason).toBe('related_account');
    expect((await withdraw(stranger, '10')).status).toBe('approved');
  });

  it('lets a person approve one in review, or reject it and return the coin once', async () => {
    const someone = await player(100_000n);
    const kept = await withdraw(someone, '30000');
    await approveReview(harness.db, kept.id);
    expect((await statusOf(kept.id)).status).toBe('approved');
    await expect(approveReview(harness.db, kept.id)).rejects.toThrow(WithdrawalRefused);

    const turnedDown = await withdraw(someone, '30000');
    expect(await coin(someone)).toBe(40_000n);
    await cancelWithdrawal(harness.db, turnedDown.id, 'not this one');
    expect(await coin(someone)).toBe(70_000n);
    await expect(cancelWithdrawal(harness.db, turnedDown.id, 'again')).rejects.toThrow(
      WithdrawalRefused,
    );
    expect(await coin(someone)).toBe(70_000n);
    expect(await system('outbound')).toBe(30_000n);
    expect(await audit(harness.db)).toBe(true);
  });

  it('never cancels a withdrawal whose release is out', async () => {
    const someone = await player(1_000n);
    const sent = await withdraw(someone, '10');
    await harness.db.query(
      `UPDATE withdrawals SET status = 'sent', tx_hash = $2, tx_nonce = 0 WHERE id = $1`,
      [sent.id, `0x${'22'.repeat(32)}`],
    );
    await expect(cancelWithdrawal(harness.db, sent.id, 'too late')).rejects.toMatchObject({
      code: 'already_sent',
    });
    expect(await coin(someone)).toBe(990n);
  });

  it('stops asking and signing while withdrawals are paused, until a person resumes them', async () => {
    const someone = await player(1_000n);
    const waiting = await asked(someone, '10');
    const typed = await challenge(waiting.user_code!);
    await pauseWithdrawals(harness.db, 'the books disagree');

    const paused = await ask(someone, '10');
    expect(paused.statusCode).toBe(503);
    expect(paused.json()).toEqual({ error: 'withdrawals_paused' });
    const signedWhilePaused = await verify(waiting.user_code!, await sign(someone.wallet, typed));
    expect(signedWhilePaused.json()).toEqual({ error: 'withdrawals_paused' });
    expect(await coin(someone)).toBe(1_000n);

    await resumeWithdrawals(harness.db);
    expect((await verify(waiting.user_code!, await sign(someone.wallet, typed))).json()).toEqual({
      status: 'approved',
    });
  });
});

describe('the indexer finishing withdrawals', () => {
  let logs = 0;

  function released(id: string, to: Address, tokens: bigint): VaultEvent {
    logs += 1;
    return {
      txHash: `0x${logs.toString(16).padStart(64, '0')}` as Hash,
      logIndex: 1,
      blockNumber: BigInt(5000 + logs),
      blockHash: `0x${'cd'.repeat(32)}` as Hash,
      event: 'Released',
      id: uuidOnChain(id),
      to,
      amount: tokens * ONE,
    };
  }

  async function mirror(event: VaultEvent) {
    return inTransaction(harness.db, (tx) =>
      mirrorVaultEvent(tx, { chainId: CHAIN, vault: VAULT }, event),
    );
  }

  it('keys a withdrawal on chain by its id, and reads it back', () => {
    const id = randomUUID();
    expect(uuidOnChain(id)).toMatch(/^0x0{32}[0-9a-f]{32}$/);
    expect(uuidFromChain(uuidOnChain(id))).toBe(id);
    expect(uuidFromChain(`0x${'ff'.repeat(32)}`)).toBeNull();
  });

  it('finishes a withdrawal on its Released event, once however often it is seen', async () => {
    const someone = await player(1_000n);
    const { id } = await withdraw(someone, '100');
    const event = released(id, someone.wallet.address, 100n);

    expect(await mirror(event)).toEqual({ kind: 'withdrawal', fresh: true, matchedId: id });
    expect(await mirror(event)).toEqual({ kind: 'withdrawal', fresh: false, matchedId: null });
    expect(await system('outbound')).toBe(0n);
    expect(await system('outside')).toBe(100n);
    const { rows } = await harness.db.query<{ status: string; release_block: string }>(
      'SELECT status, release_block::text FROM withdrawals WHERE id = $1',
      [id],
    );
    expect(rows[0]).toEqual({ status: 'finished', release_block: event.blockNumber.toString() });
    expect(await pausedBecause(harness.db)).toBeNull();
    expect(await audit(harness.db)).toBe(true);
  });

  it('pauses withdrawals, and writes nothing, for a release nobody asked for', async () => {
    const someone = await player(1_000n);
    const { id } = await withdraw(someone, '100');

    const wrongAmount = await mirror(released(id, someone.wallet.address, 101n));
    expect(wrongAmount.kind).toBe('unknown_release');
    expect(await pausedBecause(harness.db)).toMatch(/a release nobody asked for/);
    await resumeWithdrawals(harness.db);

    const elsewhere = await mirror(released(id, newWallet().address, 100n));
    expect(elsewhere.kind).toBe('unknown_release');
    await resumeWithdrawals(harness.db);

    const unknown = await mirror(released(randomUUID(), someone.wallet.address, 100n));
    expect(unknown.kind).toBe('unknown_release');
    expect(await pausedBecause(harness.db)).not.toBeNull();

    expect(await system('outbound')).toBe(100n);
    expect(await system('outside')).toBe(0n);
    expect((await statusOf(id)).status).toBe('approved');
  });

  it('finishes a withdrawal paid before its review, and pauses withdrawals for a person', async () => {
    const someone = await player(100_000n);
    const { id, status } = await withdraw(someone, '30000');
    expect(status).toBe('review');
    const mirrored = await mirror(released(id, someone.wallet.address, 30_000n));
    expect(mirrored.kind).toBe('withdrawal');
    expect(await pausedBecause(harness.db)).toMatch(/released before its review/);
    expect(await system('outbound')).toBe(0n);
  });
});
