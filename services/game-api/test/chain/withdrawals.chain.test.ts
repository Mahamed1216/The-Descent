/**
 * Withdrawals against a real vault (decision 0049): the plan's acceptance for 10e.
 * - The signer pays an approved withdrawal from the vault, and the indexer finishes it once final.
 * - Nothing is paid twice: not when the signer runs again, not after a crash between writing a
 *   release down and broadcasting it, not after a release is given up and sent again.
 * - A release the vault would refuse, while it is paused, waits and is sent once it is not.
 * - A release is given up only once its nonce is final and the vault did not pay it.
 * - A smart-contract wallet (ERC-1271) signs a withdrawal like any other.
 * - A release nobody asked for pauses withdrawals, and the signer stops.
 *
 * One story, told in order against one deployment: each test builds on the last. The operator and
 * the player are Anvil's unlocked accounts, which Anvil signs for, so no key appears anywhere.
 * Needs Anvil with one-slot epochs and the contracts built; see vitest.chain.config.ts.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import {
  createWalletClient,
  getAddress,
  http,
  toEventSignature,
  toFunctionSignature,
  type Abi,
  type AbiEvent,
  type AbiFunction,
  type Address,
  type Hex,
} from 'viem';
import { generatePrivateKey, privateKeyToAccount } from 'viem/accounts';
import { connectChain, type ChainAccess } from '../../src/chain/client.js';
import { indexOnce, type IndexedRange, type IndexerSettings } from '../../src/chain/indexer.js';
import {
  connectOperator,
  signOnce,
  signCall,
  type Operator,
  type SignerSettings,
} from '../../src/chain/signer.js';
import { uuidOnChain, VAULT_ABI } from '../../src/chain/vault.js';
import { LOCAL_CHAIN_ID } from '../../src/config.js';
import { linkWallet } from '../../src/economy/entry.js';
import { purseFor, record, systemPurse } from '../../src/economy/ledger.js';
import { pausedBecause } from '../../src/wallet/withdrawals.js';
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
  artifact,
  deploy,
  mine,
  remember,
  rewind,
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
let signer: SignerSettings;
let operator: Operator;
let token: Address;
let vault: Address;
let admin: Address;
let player: Address;
let stranger: Address;
let account: RegisteredDevice;

const playerWallet = createWalletClient({ chain: anvil, transport: http(RPC) });

beforeAll(async () => {
  await requireAnvil();
  admin = await payer();
  let operatorAddress: Address;
  [, player, stranger, operatorAddress] = (await accounts()) as [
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
  await send(token, 'DescentToken', 'mint', [vault, TREASURY]);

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
  operator = connectOperator({ kind: 'unlocked', address: operatorAddress }, LOCAL_CHAIN_ID, RPC);
  signer = {
    vault,
    receiptTimeoutMs: 10_000,
    retryAfterMs: 0,
    rebroadcastAfterMs: 0,
    burnSettleAt: ONE,
    burnSettleEveryMs: 86_400_000,
  };

  // A player with a wallet that has no hold, on an account old enough to need no review, who
  // deposits 50,000 of their 60,000.
  account = await registerDevice(harness.app);
  await linkWallet(harness.db, account.accountId, player);
  await harness.db.query(
    `UPDATE accounts SET wallet_linked_at = NULL, created_at = now() - interval '2 days'
      WHERE id = $1`,
    [account.accountId],
  );
  await send(token, 'DescentToken', 'mint', [player, 60_000n * ONE]);
  await sendAs(player, token, 'DescentToken', 'transfer', [vault, 50_000n * ONE]);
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

interface TypedData {
  domain: { name: string; version: string; chainId: number; verifyingContract: Address };
  types: Record<string, { name: string; type: string }[]>;
  primaryType: 'Withdrawal';
  message: Record<string, string>;
}

/** The page's part: fetch what to sign, have the wallet sign it, hand the signature back. */
async function signOnThePage(
  userCode: string,
  signTyped: (typed: TypedData) => Promise<Hex>,
): Promise<string> {
  const challenge = await harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals/challenge',
    payload: { user_code: userCode },
  });
  expect(challenge.statusCode, challenge.body).toBe(200);
  const typed = (challenge.json() as { typed_data: TypedData }).typed_data;
  const verified = await harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals/verify',
    payload: { user_code: userCode, signature: await signTyped(typed) },
  });
  expect(verified.statusCode, verified.body).toBe(200);
  return (verified.json() as { status: string }).status;
}

/** The typed data as viem signs it: no domain type, and numbers as numbers. */
function forViem(typed: TypedData) {
  const { EIP712Domain: _domain, ...types } = typed.types;
  return {
    domain: typed.domain,
    types,
    primaryType: typed.primaryType,
    message: {
      ...typed.message,
      amount: BigInt(typed.message['amount'] ?? '0'),
      expiry: BigInt(typed.message['expiry'] ?? '0'),
    },
  };
}

/** The player asks for `tokens` in the game and signs for it with their wallet in Anvil. */
async function withdraw(tokens: bigint, who: RegisteredDevice = account): Promise<string> {
  const asked = await harness.app.inject({
    method: 'POST',
    url: '/v1/wallet/withdrawals',
    headers: { ...asDevice(who), 'idempotency-key': randomUUID() },
    payload: { tokens: tokens.toString() },
  });
  expect(asked.statusCode, asked.body).toBe(201);
  const { id, user_code: userCode } = asked.json() as { id: string; user_code: string };
  const status = await signOnThePage(userCode, (typed) =>
    playerWallet.signTypedData({ account: player, ...forViem(typed) }),
  );
  expect(status).toBe('approved');
  return id;
}

async function statusOf(id: string): Promise<{ status: string; last_error: string | null }> {
  const { rows } = await harness.db.query<{ status: string; last_error: string | null }>(
    'SELECT status, last_error FROM withdrawals WHERE id = $1',
    [id],
  );
  return rows[0]!;
}

async function onChain(address: Address): Promise<bigint> {
  return (await read(token, 'DescentToken', 'balanceOf', [address])) as bigint;
}

async function system(kind: string): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    'SELECT balance::text FROM purses WHERE kind = $1 AND account_id IS NULL',
    [kind],
  );
  return BigInt(rows[0]?.balance ?? '0');
}

/** How far the books are from the chain, in base units: zero and zero when they agree. */
async function drift(): Promise<{ vault: bigint; supply: bigint }> {
  const inTheVault = await onChain(vault);
  const supply = (await read(token, 'DescentToken', 'totalSupply')) as bigint;
  const { rows } = await harness.db.query<{ kind: string; total: string }>(
    'SELECT kind, sum(balance)::text AS total FROM purses GROUP BY kind',
  );
  const totals = Object.fromEntries(rows.map((row) => [row.kind, BigInt(row.total)]));
  const everything = Object.values(totals).reduce((sum, value) => sum + value, 0n);
  return {
    vault: everything - (totals['outside'] ?? 0n) - inTheVault,
    supply: everything - supply,
  };
}

/** A release signed and written down as the signer does, then never broadcast: a crash. */
async function writtenButNeverSent(id: string): Promise<{ nonce: number; hash: Hex }> {
  const { rows } = await harness.db.query<{ wallet: string; amount: string }>(
    'SELECT wallet, amount::text FROM withdrawals WHERE id = $1',
    [id],
  );
  const row = rows[0]!;
  const { raw, hash, nonce } = await signCall(chain, operator, vault, {
    functionName: 'release',
    args: [uuidOnChain(id), getAddress(row.wallet), BigInt(row.amount)],
  });
  await harness.db.query(
    `UPDATE withdrawals
        SET status = 'sent', tx_hash = $2, tx_nonce = $3, raw_tx = $4, sent_at = now(),
            send_attempts = 1, last_attempt_at = now() - interval '1 minute'
      WHERE id = $1 AND status = 'approved'`,
    [id, hash, nonce, raw.toLowerCase()],
  );
  return { nonce, hash };
}

describe('the vault the service talks to', () => {
  it('has every call, view and event the service writes by hand', () => {
    const built = artifact('DescentVault').abi as Abi;
    const signatures = (abi: Abi) =>
      new Set(
        abi.flatMap((item) =>
          item.type === 'function'
            ? [toFunctionSignature(item as AbiFunction)]
            : item.type === 'event'
              ? [toEventSignature(item as AbiEvent)]
              : [],
        ),
      );
    const theirs = signatures(built);
    for (const ours of signatures(VAULT_ABI)) expect(theirs, ours).toContain(ours);
  });
});

describe('paying withdrawals', () => {
  it('pays an approved withdrawal from the vault, and the indexer finishes it once final', async () => {
    const before = await onChain(player);
    const id = await withdraw(1_000n);

    const pass = await signOnce(harness.db, chain, operator, signer);
    expect(pass.sent).toEqual([id]);
    expect(await onChain(player)).toBe(before + 1_000n * ONE);
    expect((await statusOf(id)).status).toBe('sent');

    // Not final yet: the reservation waits in outbound.
    await catchUp();
    expect((await statusOf(id)).status).toBe('sent');
    expect(await system('outbound')).toBe(1_000n * ONE);

    await mine(2);
    const ranges = await catchUp();
    expect(ranges.reduce((sum, range) => sum + range.finished, 0)).toBe(1);
    expect((await statusOf(id)).status).toBe('finished');
    expect(await system('outbound')).toBe(0n);
    expect(await drift()).toEqual({ vault: 0n, supply: 0n });

    // Again, and nothing more is sent.
    const again = await signOnce(harness.db, chain, operator, signer);
    expect(again.sent).toEqual([]);
    expect(await onChain(player)).toBe(before + 1_000n * ONE);
  });

  it('broadcasts again a release written down but never sent, as after a crash', async () => {
    const before = await onChain(player);
    const id = await withdraw(500n);
    const { hash } = await writtenButNeverSent(id);

    // The next pass finds no receipt, broadcasts the release it wrote down, and sends nothing new.
    const recovered = await signOnce(harness.db, chain, operator, signer);
    expect(recovered.waiting).toBe(true);
    expect(recovered.sent).toEqual([]);
    expect((await reader.waitForTransactionReceipt({ hash })).status).toBe('success');
    const next = await signOnce(harness.db, chain, operator, signer);
    expect(next).toMatchObject({ waiting: false, sent: [], gaveUp: [] });

    await mine(2);
    await catchUp();
    expect((await statusOf(id)).status).toBe('finished');
    expect(await onChain(player)).toBe(before + 500n * ONE);
    expect(await drift()).toEqual({ vault: 0n, supply: 0n });
  });

  it('waits while the vault is paused, and pays once it is not', async () => {
    const id = await withdraw(200n);
    await send(vault, 'DescentVault', 'pause', []);

    const refused = await signOnce(harness.db, chain, operator, signer);
    expect(refused.refused).toEqual([{ id, error: 'EnforcedPause' }]);
    expect(await statusOf(id)).toEqual({ status: 'approved', last_error: 'EnforcedPause' });

    await send(vault, 'DescentVault', 'unpause', []);
    const paid = await signOnce(harness.db, chain, operator, signer);
    expect(paid.sent).toEqual([id]);
    await mine(2);
    await catchUp();
    expect((await statusOf(id)).status).toBe('finished');
  });

  it('gives a release up only once its nonce is final and the vault did not pay it', async () => {
    const before = await onChain(player);
    const id = await withdraw(300n);
    const { nonce } = await writtenButNeverSent(id);
    // Something else takes the release's nonce, so it can never be mined.
    await reader.waitForTransactionReceipt({
      hash: await operator.wallet.sendTransaction({ to: operator.address, value: 0n, nonce }),
    });

    // Its nonce is spent, so it holds nothing back, but not yet in a final block: it waits.
    const early = await signOnce(harness.db, chain, operator, signer);
    expect(early).toMatchObject({ waiting: false, gaveUp: [], sent: [] });
    expect((await statusOf(id)).status).toBe('sent');

    await mine(2);
    const final = await signOnce(harness.db, chain, operator, signer);
    expect(final.gaveUp).toEqual([id]);
    expect(final.sent).toEqual([id]);

    await mine(2);
    await catchUp();
    expect((await statusOf(id)).status).toBe('finished');
    expect(await onChain(player)).toBe(before + 300n * ONE);
    expect(await drift()).toEqual({ vault: 0n, supply: 0n });
  });

  it('forgets a sighting the chain took back, and pays the release it wrote down', async () => {
    const before = await onChain(player);
    const id = await withdraw(250n);
    const { nonce, hash } = await writtenButNeverSent(id);
    const fork = await remember();
    // Something takes the release's nonce, and the signer sees it spent...
    await reader.waitForTransactionReceipt({
      hash: await operator.wallet.sendTransaction({ to: operator.address, value: 0n, nonce }),
    });
    const seen = await signOnce(harness.db, chain, operator, signer);
    expect(seen).toMatchObject({ waiting: false, gaveUp: [] });
    const { rows } = await harness.db.query<{ nonce_spent_block: string | null }>(
      'SELECT nonce_spent_block::text FROM withdrawals WHERE id = $1',
      [id],
    );
    expect(rows[0]?.nonce_spent_block).not.toBeNull();

    // ...then the chain takes that block back, and a longer one without it becomes final.
    await rewind(fork);
    await mine(Number(BigInt(rows[0]!.nonce_spent_block!) - (await reader.getBlockNumber())) + 3);
    const forgotten = await signOnce(harness.db, chain, operator, signer);
    expect(forgotten.gaveUp).toEqual([]);

    // Its nonce is free again: the release it wrote down is broadcast, and pays once.
    const resent = await signOnce(harness.db, chain, operator, signer);
    expect(resent.waiting).toBe(true);
    expect((await reader.waitForTransactionReceipt({ hash })).status).toBe('success');
    await mine(2);
    await catchUp();
    expect((await statusOf(id)).status).toBe('finished');
    const { rows: paid } = await harness.db.query<{ tx_hash: string }>(
      'SELECT tx_hash FROM withdrawals WHERE id = $1',
      [id],
    );
    expect(paid[0]?.tx_hash).toBe(hash.toLowerCase());
    expect(await onChain(player)).toBe(before + 250n * ONE);
    expect(await drift()).toEqual({ vault: 0n, supply: 0n });
  });

  it('pays a smart-contract wallet that its owner signed for', async () => {
    const owner = privateKeyToAccount(generatePrivateKey());
    const smart = await deploy('OwnedSmartWallet', [owner.address]);
    const holder = await registerDevice(harness.app);
    await linkWallet(harness.db, holder.accountId, smart);
    await harness.db.query(
      `UPDATE accounts SET wallet_linked_at = NULL, created_at = now() - interval '2 days'
        WHERE id = $1`,
      [holder.accountId],
    );
    // Coin the game paid the account, as a contract or a sale would.
    await record(harness.db, {
      from: { purseId: await systemPurse(harness.db, 'treasury') },
      to: { purseId: await purseFor(harness.db, holder.accountId) },
      amount: (100n * ONE).toString(),
      reason: 'test_grant',
    });

    const asked = await harness.app.inject({
      method: 'POST',
      url: '/v1/wallet/withdrawals',
      headers: { ...asDevice(holder), 'idempotency-key': randomUUID() },
      payload: { tokens: '40' },
    });
    const { id, user_code: userCode } = asked.json() as { id: string; user_code: string };

    // Any key but the owner's is refused, as the wallet itself would refuse it.
    const notTheOwner = privateKeyToAccount(generatePrivateKey());
    const challenge = await harness.app.inject({
      method: 'POST',
      url: '/v1/wallet/withdrawals/challenge',
      payload: { user_code: userCode },
    });
    const typed = (challenge.json() as { typed_data: TypedData }).typed_data;
    const refused = await harness.app.inject({
      method: 'POST',
      url: '/v1/wallet/withdrawals/verify',
      payload: { user_code: userCode, signature: await notTheOwner.signTypedData(forViem(typed)) },
    });
    expect(refused.json()).toEqual({ error: 'bad_signature' });

    const status = await signOnThePage(userCode, (signed) => owner.signTypedData(forViem(signed)));
    expect(status).toBe('approved');
    expect((await signOnce(harness.db, chain, operator, signer)).sent).toEqual([id]);
    expect(await onChain(smart)).toBe(40n * ONE);
    await mine(2);
    await catchUp();
    expect((await statusOf(id)).status).toBe('finished');
  });
});

describe('a release nobody asked for', () => {
  it('pauses withdrawals, writes nothing to the ledger, and stops the signer', async () => {
    const before = await drift();
    expect(before).toEqual({ vault: 0n, supply: 0n });
    await sendAs(operator.address, vault, 'DescentVault', 'release', [
      uuidOnChain(randomUUID()),
      stranger,
      1n * ONE,
    ]);
    await mine(2);
    const ranges = await catchUp();
    expect(ranges.reduce((sum, range) => sum + range.unknown, 0)).toBe(1);
    expect(await pausedBecause(harness.db)).toMatch(/a release nobody asked for/);
    // The ledger did not follow it, so the books are a token out: reconciliation's to find.
    expect(await drift()).toEqual({ vault: 1n * ONE, supply: 0n });

    const asked = await harness.app.inject({
      method: 'POST',
      url: '/v1/wallet/withdrawals',
      headers: { ...asDevice(account), 'idempotency-key': randomUUID() },
      payload: { tokens: '10' },
    });
    expect(asked.statusCode).toBe(503);
    expect((await signOnce(harness.db, chain, operator, signer)).paused).toBe(true);
  });
});
