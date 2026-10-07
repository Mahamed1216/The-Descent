/**
 * The ledger following the chain (decision 0048), with transfers made up here rather than read
 * from one: what each kind of transfer writes, that a log is acted on once however often it is
 * seen, and that the books stay equal to the chain they mirror. The chain suite (test/chain) runs
 * the indexer itself against a real chain.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { getAddress, type Address, type Hash } from 'viem';
import {
  asDevice,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { inTransaction } from '../src/db.js';
import { audit, InsufficientFunds, purseFor } from '../src/economy/ledger.js';
import { linkWallet } from '../src/economy/entry.js';
import { mirrorTransfer, type Mirrored, type TokenTransfer } from '../src/chain/indexer.js';

const ONE = 10n ** 18n;
const TREASURY = 100_000_000n * ONE;
const CHAIN = 31_337;
const ZERO = getAddress('0x0000000000000000000000000000000000000000');
const VAULT = getAddress('0x5fbdb2315678afecb367f032d93f642f64180aa3');
const PLAYER = getAddress('0x70997970c51812dc3a010c7d01b50e0d17dc79c8');
const STRANGER = getAddress('0x3c44cdddb6a900fa2b585dd299e03d12fa4293bc');
const SETTINGS = { chainId: CHAIN, vault: VAULT };

let harness: Harness;
let logs = 0;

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

/** A Transfer log of `tokens` whole tokens, each in a transaction of its own. */
function transfer(from: Address, to: Address, tokens: bigint): TokenTransfer {
  logs += 1;
  return {
    txHash: `0x${logs.toString(16).padStart(64, '0')}` as Hash,
    logIndex: 0,
    blockNumber: BigInt(1000 + logs),
    blockHash: `0x${'ab'.repeat(32)}` as Hash,
    from,
    to,
    value: tokens * ONE,
  };
}

async function mirror(log: TokenTransfer): Promise<Mirrored> {
  return inTransaction(harness.db, (tx) => mirrorTransfer(tx, SETTINGS, log));
}

/** The system purses' balances by kind, in whole tokens. */
async function systemBalances(): Promise<Record<string, bigint>> {
  const { rows } = await harness.db.query<{ kind: string; balance: string }>(
    'SELECT kind, balance::text FROM purses WHERE account_id IS NULL',
  );
  return Object.fromEntries(rows.map((row) => [row.kind, BigInt(row.balance) / ONE]));
}

async function playerBalance(accountId: string): Promise<bigint> {
  const purse = await purseFor(harness.db, accountId);
  const { rows } = await harness.db.query<{ balance: string }>(
    'SELECT balance::text FROM purses WHERE id = $1',
    [purse],
  );
  return BigInt(rows[0]?.balance ?? '0') / ONE;
}

async function ledgerEntries(): Promise<number> {
  const { rows } = await harness.db.query<{ n: string }>(
    'SELECT count(*)::text AS n FROM ledger_entries',
  );
  return Number(rows[0]?.n ?? 0);
}

async function linkedPlayer(): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  await linkWallet(harness.db, device.accountId, PLAYER);
  return device;
}

describe('mirroring the chain into the ledger', () => {
  it('matches the treasury minted into the vault to genesis once, and holds any more in suspense', async () => {
    const before = await ledgerEntries();
    const genesis = await mirror(transfer(ZERO, VAULT, 100_000_000n));
    expect(genesis).toEqual({ kind: 'genesis', fresh: true, accountId: null });
    expect(await ledgerEntries()).toBe(before);
    expect((await systemBalances())['treasury']).toBe(100_000_000n);

    const more = await mirror(transfer(ZERO, VAULT, 5n));
    expect(more.kind).toBe('mint');
    expect((await systemBalances())['suspense']).toBe(5n);
    expect(await audit(harness.db)).toBe(true);
  });

  it('puts a mint to a wallet outside the vault, and takes a burn from there', async () => {
    await mirror(transfer(ZERO, STRANGER, 60_000n));
    expect((await systemBalances())['outside']).toBe(60_000n);
    await mirror(transfer(STRANGER, ZERO, 10_000n));
    expect((await systemBalances())['outside']).toBe(50_000n);
    expect(await audit(harness.db)).toBe(true);
  });

  it('credits a deposit from a linked wallet to its account, once however often it is seen', async () => {
    const player = await linkedPlayer();
    await mirror(transfer(ZERO, PLAYER, 60_000n));
    const deposit = transfer(PLAYER, VAULT, 20_000n);

    expect(await mirror(deposit)).toEqual({
      kind: 'deposit',
      fresh: true,
      accountId: player.accountId,
    });
    expect(await mirror(deposit)).toEqual({ kind: 'deposit', fresh: false, accountId: null });
    expect(await mirror(deposit)).toEqual({ kind: 'deposit', fresh: false, accountId: null });

    expect(await playerBalance(player.accountId)).toBe(20_000n);
    expect((await systemBalances())['outside']).toBe(40_000n);
    const { rows } = await harness.db.query('SELECT 1 FROM chain_events WHERE tx_hash = $1', [
      deposit.txHash,
    ]);
    expect(rows).toHaveLength(1);
  });

  it('holds a deposit from a wallet nobody has linked in suspense', async () => {
    await mirror(transfer(ZERO, STRANGER, 1_000n));
    const deposit = await mirror(transfer(STRANGER, VAULT, 300n));
    expect(deposit).toEqual({ kind: 'unattributed', fresh: true, accountId: null });
    expect((await systemBalances())['suspense']).toBe(300n);
    expect((await systemBalances())['outside']).toBe(700n);
  });

  it('records a release and a burn from the vault for later milestones, and writes nothing', async () => {
    const before = await ledgerEntries();
    expect((await mirror(transfer(VAULT, STRANGER, 50n))).kind).toBe('release');
    expect((await mirror(transfer(VAULT, ZERO, 70n))).kind).toBe('vault_burn');
    expect(await ledgerEntries()).toBe(before);
    const { rows } = await harness.db.query<{ kind: string }>(
      'SELECT kind FROM chain_events ORDER BY block_number',
    );
    expect(rows.map((row) => row.kind)).toEqual(['release', 'vault_burn']);
  });

  it('writes nothing for a transfer between two wallets', async () => {
    await mirror(transfer(ZERO, PLAYER, 10n));
    const before = await ledgerEntries();
    expect(await mirror(transfer(PLAYER, STRANGER, 4n))).toEqual({
      kind: 'between_wallets',
      fresh: false,
      accountId: null,
    });
    expect(await ledgerEntries()).toBe(before);
  });

  it('refuses loudly a deposit larger than what is outside, as from an indexer begun too late', async () => {
    await linkedPlayer();
    await expect(mirror(transfer(PLAYER, VAULT, 1n))).rejects.toBeInstanceOf(InsufficientFunds);
    const { rows } = await harness.db.query('SELECT 1 FROM chain_events');
    expect(rows).toHaveLength(0);
  });

  it('keeps the books equal to the chain they mirror', async () => {
    const player = await linkedPlayer();
    // A chain kept by hand beside the ledger: the vault's balance and the supply.
    let vault = 0n;
    let supply = 0n;
    const steps: [Address, Address, bigint][] = [
      [ZERO, VAULT, 100_000_000n],
      [ZERO, PLAYER, 60_000n],
      [ZERO, STRANGER, 30_000n],
      [PLAYER, VAULT, 20_000n],
      [STRANGER, VAULT, 5_000n],
      [PLAYER, STRANGER, 1_000n],
      [STRANGER, ZERO, 2_000n],
    ];
    for (const [from, to, tokens] of steps) {
      await mirror(transfer(from, to, tokens));
      if (from === ZERO) supply += tokens;
      if (to === ZERO) supply -= tokens;
      if (to === VAULT) vault += tokens;
      if (from === VAULT) vault -= tokens;
    }

    const system = await systemBalances();
    const players = await playerBalance(player.accountId);
    const insideTheVault =
      (system['treasury'] ?? 0n) + (system['fee'] ?? 0n) + (system['suspense'] ?? 0n) + players;
    expect(insideTheVault).toBe(vault);
    expect(insideTheVault + (system['outside'] ?? 0n)).toBe(supply);
    expect(await audit(harness.db)).toBe(true);
  });
});

describe('what the game may ask', () => {
  it('lists the deposits credited to the account asking, and nobody else', async () => {
    const player = await linkedPlayer();
    await mirror(transfer(ZERO, PLAYER, 100n));
    const deposit = transfer(PLAYER, VAULT, 40n);
    await mirror(deposit);

    const mine = await harness.app.inject({
      method: 'GET',
      url: '/v1/wallet/deposits',
      headers: asDevice(player),
    });
    expect(mine.json()).toEqual({
      deposits: [
        expect.objectContaining({
          tx_hash: deposit.txHash,
          amount: String(40n * ONE),
          from: PLAYER.toLowerCase(),
          explorer_url: null,
        }),
      ],
    });

    const someoneElse = await registerDevice(harness.app);
    const theirs = await harness.app.inject({
      method: 'GET',
      url: '/v1/wallet/deposits',
      headers: asDevice(someoneElse),
    });
    expect(theirs.json()).toEqual({ deposits: [] });
  });

  it('tells anybody the chain and the contracts, which are public', async () => {
    const answer = await harness.app.inject({ method: 'GET', url: '/v1/chain' });
    expect(answer.json()).toEqual({
      chain_id: CHAIN,
      explorer: null,
      token: null,
      vault: null,
      decimals: 18,
    });
  });
});
