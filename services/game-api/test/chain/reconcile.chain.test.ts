/**
 * Burns and reconciliation against a real vault (decision 0050): the plan's acceptance for 10f.
 * - The books equal the chain after a scripted day: deposits, spends at the sinks, a withdrawal,
 *   and the sinks' burns gathered into a batch and burnt from the vault.
 * - They agree while transfers newer than the indexer's cursor are still unread: reconciliation
 *   walks the chain back to the cursor's block.
 * - A batch over the vault's daily burn total waits, and is burnt the next day.
 * - A difference planted in the ledger is seen, and stops withdrawals and the signer.
 *
 * One story, told in order against one deployment: each test builds on the last. The operator
 * and the players are Anvil's unlocked accounts, so no key appears anywhere. Needs Anvil with
 * one-slot epochs and the contracts built; see vitest.chain.config.ts.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createWalletClient, http, type Address, type Hex } from 'viem';
import { connectChain, type ChainAccess } from '../../src/chain/client.js';
import { indexOnce, type IndexedRange, type IndexerSettings } from '../../src/chain/indexer.js';
import { reconcileOnce, type ReconcileSettings } from '../../src/chain/reconcile.js';
import { uuidOnChain } from '../../src/chain/vault.js';
import {
  connectOperator,
  signOnce,
  type Operator,
  type SignerSettings,
} from '../../src/chain/signer.js';
import { LOCAL_CHAIN_ID } from '../../src/config.js';
import { linkWallet } from '../../src/economy/entry.js';
import { loadCatalogue } from '../../src/content/catalogue.js';
import { record, systemPurse } from '../../src/economy/ledger.js';
import { pausedBecause, resumeWithdrawals } from '../../src/wallet/withdrawals.js';
import {
  asDevice,
  registerDevice,
  startHarness,
  type Harness,
  type RegisteredDevice,
} from '../helpers.js';
import {
  accounts,
  anvil,
  deploy,
  later,
  mine,
  payer,
  read,
  reader,
  requireAnvil,
  RPC,
  send,
  sendAs,
} from './anvil.js';

const ONE = 10n ** 18n;
const TREASURY = 100_000_000n * ONE;

let harness: Harness;
let chain: ChainAccess;
let indexer: IndexerSettings;
let books: ReconcileSettings;
let signer: SignerSettings;
let operator: Operator;
let token: Address;
let vault: Address;
let weapon: string;
let beforeTheTreasury: Awaited<ReturnType<typeof reconcileOnce>>;
const players: { wallet: Address; device: RegisteredDevice }[] = [];

const wallets = createWalletClient({ chain: anvil, transport: http(RPC) });

beforeAll(async () => {
  await requireAnvil();
  const admin = await payer();
  const [, first, second, operatorAddress] = (await accounts()) as [
    Address,
    Address,
    Address,
    Address,
  ];
  const startBlock = (await reader.getBlockNumber()) + 1n;
  token = await deploy('DescentToken', ['Descent Test Token', 'tDESCENT', admin]);
  vault = await deploy('DescentVault', [
    token,
    admin,
    operatorAddress,
    admin,
    100_000n * ONE,
    1_000_000n * ONE,
    1_000_000n * ONE,
  ]);
  // A vault is configured, so the server's sinks hold their burns for the chain.
  harness = await startHarness({
    config: {
      chainRpcUrl: RPC,
      chainId: LOCAL_CHAIN_ID,
      tokenAddress: token.toLowerCase(),
      vaultAddress: vault.toLowerCase(),
    },
  });
  chain = connectChain(
    { chainId: LOCAL_CHAIN_ID, chainRpcUrl: RPC, tokenAddress: token },
    { pollingMs: 100 },
  )!;
  indexer = {
    chainId: LOCAL_CHAIN_ID,
    token,
    vault,
    startBlock,
    creditAt: 'finalized',
    batchBlocks: 50n,
  };
  books = { chainId: LOCAL_CHAIN_ID, token, vault, batchBlocks: 50n };
  operator = connectOperator({ kind: 'unlocked', address: operatorAddress }, LOCAL_CHAIN_ID, RPC);
  signer = {
    vault,
    receiptTimeoutMs: 10_000,
    retryAfterMs: 0,
    rebroadcastAfterMs: 0,
    burnSettleAt: ONE,
    burnSettleEveryMs: 86_400_000,
  };

  const catalogue = await loadCatalogue();
  weapon = [...catalogue.items].find(([, item]) => item.kind === 'weapon')![0];

  // The deployment is final before its treasury is minted: the ledger has held the treasury since
  // genesis, the chain does not yet, and there is nothing to compare.
  await mine(2);
  await catchUp();
  beforeTheTreasury = await reconcileOnce(harness.db, chain, books);
  await send(token, 'DescentToken', 'mint', [vault, TREASURY]);

  // Two players with old accounts and wallets that have no hold, depositing 30,000 and 20,000.
  for (const [wallet, deposit] of [
    [first, 30_000n],
    [second, 20_000n],
  ] as const) {
    const device = await registerDevice(harness.app);
    await linkWallet(harness.db, device.accountId, wallet);
    await harness.db.query(
      `UPDATE accounts SET wallet_linked_at = NULL, created_at = now() - interval '2 days'
        WHERE id = $1`,
      [device.accountId],
    );
    await send(token, 'DescentToken', 'mint', [wallet, 50_000n * ONE]);
    await sendAs(wallet, token, 'DescentToken', 'transfer', [vault, deposit * ONE]);
    players.push({ wallet, device });
  }
  await mine(2);
  await catchUp();
});

afterAll(async () => {
  await harness?.close();
});

/** Reads until caught up, as the indexer's process does. */
async function catchUp(): Promise<IndexedRange[]> {
  const ranges: IndexedRange[] = [];
  for (let pass = 0; pass < 200; pass += 1) {
    const range = await indexOnce(harness.db, chain, indexer);
    if (range !== null) ranges.push(range);
    if (range?.caughtUp === true) return ranges;
  }
  throw new Error('the indexer never caught up');
}

const total = (ranges: IndexedRange[], key: 'finished' | 'settled') =>
  ranges.reduce((sum, range) => sum + range[key], 0);

/** A worn epic weapon in the player's stash, as a run would have brought home. */
let corner = 0;
async function wornWeapon(device: RegisteredDevice): Promise<string> {
  corner += 1;
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                        location, stash_x, stash_y, minted_from)
     VALUES ($1, $2, 4, 0.5, 0.4, '[]'::jsonb, 'stash', $3, 0, 'test')
     RETURNING id`,
    [device.accountId, weapon, corner],
  );
  return rows[0]!.id;
}

/** Repairs it with coin: half the charge burnt, half to the treasury. Answers what was burnt. */
async function repair(device: RegisteredDevice): Promise<bigint> {
  const item = await wornWeapon(device);
  const response = await harness.app.inject({
    method: 'POST',
    url: `/v1/items/${item}/repair`,
    headers: { ...asDevice(device), 'idempotency-key': randomUUID() },
    payload: {},
  });
  expect(response.statusCode, response.body).toBe(200);
  return BigInt((response.json() as { burned: string }).burned);
}

interface TypedData {
  domain: { name: string; version: string; chainId: number; verifyingContract: Address };
  types: Record<string, { name: string; type: string }[]>;
  primaryType: 'Withdrawal';
  message: Record<string, string>;
}

/** Asks for `tokens` in the game, and has the wallet sign it in Anvil. */
async function withdraw(who: (typeof players)[number], tokens: bigint): Promise<string> {
  const asked = await harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals',
    headers: { ...asDevice(who.device), 'idempotency-key': randomUUID() },
    payload: { tokens: tokens.toString() },
  });
  expect(asked.statusCode, asked.body).toBe(201);
  const { id, user_code: userCode } = asked.json() as { id: string; user_code: string };
  const challenge = await harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals/challenge',
    payload: { user_code: userCode },
  });
  const typed = (challenge.json() as { typed_data: TypedData }).typed_data;
  const { EIP712Domain: _domain, ...types } = typed.types;
  const signature: Hex = await wallets.signTypedData({
    account: who.wallet,
    domain: typed.domain,
    types,
    primaryType: typed.primaryType,
    message: {
      ...typed.message,
      amount: BigInt(typed.message['amount'] ?? '0'),
      expiry: BigInt(typed.message['expiry'] ?? '0'),
    },
  });
  const verified = await harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals/verify',
    payload: { user_code: userCode, signature },
  });
  expect(verified.json()).toEqual({ status: 'approved' });
  return id;
}

async function pending(): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE kind = 'burn_pending' AND account_id IS NULL`,
  );
  return BigInt(rows[0]?.balance ?? '0');
}

async function supply(): Promise<bigint> {
  return (await read(token, 'DescentToken', 'totalSupply')) as bigint;
}

async function batchAmount(id: string): Promise<bigint> {
  const { rows } = await harness.db.query<{ amount: string }>(
    'SELECT amount::text FROM burn_batches WHERE id = $1',
    [id],
  );
  return BigInt(rows[0]!.amount);
}

async function batchStatus(id: string): Promise<{ status: string; last_error: string | null }> {
  const { rows } = await harness.db.query<{ status: string; last_error: string | null }>(
    'SELECT status, last_error FROM burn_batches WHERE id = $1',
    [id],
  );
  return rows[0]!;
}

describe('the books and the chain', () => {
  it('have nothing to compare before the treasury mint is final, and pause nothing', async () => {
    expect(beforeTheTreasury).toMatchObject({ ready: false, differences: [], paused: false });
    expect(beforeTheTreasury.block).not.toBeNull();
    expect(await pausedBecause(harness.db)).toBeNull();
  });

  it('agree after the deposits, and a second provider agrees about the block', async () => {
    const result = await reconcileOnce(harness.db, chain, books, chain);
    expect(result).toMatchObject({ ready: true, differences: [], paused: false });
    expect(result.vault).toEqual({
      chain: TREASURY + 50_000n * ONE,
      ledger: TREASURY + 50_000n * ONE,
    });
    expect(result.supply).toEqual({
      chain: TREASURY + 100_000n * ONE,
      ledger: TREASURY + 100_000n * ONE,
    });
  });

  it('agree through a day of spends, a withdrawal and a settled burn', async () => {
    const [first, second] = players as [(typeof players)[number], (typeof players)[number]];
    const burnt = (await repair(first.device)) + (await repair(second.device));
    expect(burnt).toBeGreaterThan(0n);
    expect(await pending()).toBe(burnt);
    const supplyBefore = await supply();
    const id = await withdraw(first, 1_000n);

    // The signer releases the withdrawal, gathers the burns and settles them.
    const pass = await signOnce(harness.db, chain, operator, signer);
    expect(pass.sent).toEqual([id]);
    expect(pass.gathered).toHaveLength(1);
    expect(pass.settling).toEqual(pass.gathered);
    expect(await supply()).toBe(supplyBefore - burnt);

    // Not final yet, so the indexer has not read them; reconciliation walks the chain back.
    await catchUp();
    expect((await reconcileOnce(harness.db, chain, books)).differences).toEqual([]);

    await mine(2);
    const ranges = await catchUp();
    expect(total(ranges, 'finished')).toBe(1);
    expect(total(ranges, 'settled')).toBe(1);
    expect(await pending()).toBe(0n);
    expect(await batchStatus(pass.gathered[0]!)).toMatchObject({ status: 'settled' });
    expect(await read(vault, 'DescentVault', 'burnSettled', [uuidOnChain(pass.gathered[0]!)])).toBe(
      true,
    );
    const after = await reconcileOnce(harness.db, chain, books);
    expect(after.differences).toEqual([]);
    expect(after.supply).toEqual({ chain: supplyBefore - burnt, ledger: supplyBefore - burnt });
  });

  it("gathers no more than the vault's daily burn total, and burns the rest the next day", async () => {
    const [first] = players as [(typeof players)[number]];
    const burnt = await repair(first.device);
    expect(burnt).toBeGreaterThan(ONE);
    // One token a day, and today's burns are already past it.
    await send(vault, 'DescentVault', 'setLimits', [100_000n * ONE, 1_000_000n * ONE, ONE]);

    const refused = await signOnce(harness.db, chain, operator, signer);
    expect(refused.gathered).toHaveLength(1);
    const batch = refused.gathered[0]!;
    expect(await batchAmount(batch)).toBe(ONE);
    expect(refused.burnsRefused).toEqual([{ id: batch, error: 'OverDailyBurnCap' }]);
    expect(await batchStatus(batch)).toEqual({ status: 'pending', last_error: 'OverDailyBurnCap' });

    // The next day the batch is burnt, and nothing more is gathered while it is open.
    await later(86_400);
    const settled = await signOnce(harness.db, chain, operator, signer);
    expect(settled).toMatchObject({ gathered: [], settling: [batch] });
    await mine(2);
    await catchUp();
    expect(await batchStatus(batch)).toMatchObject({ status: 'settled' });
    expect(await pending()).toBe(burnt - ONE);

    // With the daily total back, the rest goes in the next batch.
    await send(vault, 'DescentVault', 'setLimits', [
      100_000n * ONE,
      1_000_000n * ONE,
      1_000_000n * ONE,
    ]);
    const rest = await signOnce(harness.db, chain, operator, signer);
    expect(rest.gathered).toHaveLength(1);
    expect(await batchAmount(rest.gathered[0]!)).toBe(burnt - ONE);
    expect(rest.settling).toEqual(rest.gathered);
    await mine(2);
    await catchUp();
    expect(await pending()).toBe(0n);
    expect((await reconcileOnce(harness.db, chain, books)).differences).toEqual([]);
  });

  it('stops withdrawals and the signer on a difference planted in the ledger', async () => {
    const [first] = players as [(typeof players)[number]];
    // The ledger is told a token left the vault, when on chain it did not.
    await record(harness.db, {
      from: { purseId: await systemPurse(harness.db, 'treasury') },
      to: { purseId: await outside() },
      amount: ONE.toString(),
      reason: 'test_planted',
    });

    const result = await reconcileOnce(harness.db, chain, books);
    expect(result.paused).toBe(true);
    expect(result.differences[0]).toMatch(
      /the vault holds .* on chain at block \d+, and the ledger/,
    );
    expect(await pausedBecause(harness.db)).toMatch(/^reconciliation at block \d+:/);

    const asked = await harness.app.inject({
      method: 'POST',
      url: '/v1/wallet/withdrawals',
      headers: { ...asDevice(first.device), 'idempotency-key': randomUUID() },
      payload: { tokens: '10' },
    });
    expect(asked.statusCode).toBe(503);
    expect((await signOnce(harness.db, chain, operator, signer)).paused).toBe(true);

    // A person puts the books right, looks again, and resumes.
    await record(harness.db, {
      from: { purseId: await outside() },
      to: { purseId: await systemPurse(harness.db, 'treasury') },
      amount: ONE.toString(),
      reason: 'test_planted_undone',
    });
    expect((await reconcileOnce(harness.db, chain, books)).differences).toEqual([]);
    await resumeWithdrawals(harness.db);
    expect(await pausedBecause(harness.db)).toBeNull();
  });
});

async function outside(): Promise<string> {
  const { rows } = await harness.db.query<{ id: string }>(
    `SELECT id FROM purses WHERE kind = 'outside' AND account_id IS NULL`,
  );
  return rows[0]!.id;
}
