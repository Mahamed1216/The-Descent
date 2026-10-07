/**
 * Burns settled on chain (decision 0050), with the vault's events made up here rather than read
 * from one: a settlement matched to its batch burns `burn_pending` once, and one that matches
 * nothing pauses withdrawals without touching the ledger. The sinks' own tests show each of them
 * holding its burn in `burn_pending` when there is a vault; the chain suite settles batches and
 * reconciles against a real vault.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { getAddress, type Hash } from 'viem';
import { startHarness, truncateAll, type Harness } from './helpers.js';
import { inTransaction } from '../src/db.js';
import { audit, record, supplyOf, systemPurse, systemPurseIn } from '../src/economy/ledger.js';
import { mirrorVaultEvent, type VaultEvent } from '../src/chain/indexer.js';
import { uuidOnChain } from '../src/chain/vault.js';
import { pausedBecause } from '../src/wallet/withdrawals.js';

const ONE = 10n ** 18n;
const CHAIN = 31_337;
const VAULT = getAddress('0x5fbdb2315678afecb367f032d93f642f64180aa3');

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

/** Puts `tokens` in burn_pending, as the sinks do with a vault, and gathers them into a batch. */
async function batchOf(tokens: bigint): Promise<string> {
  const pending = await inTransaction(harness.db, (tx) => systemPurseIn(tx, 'burn_pending'));
  await record(harness.db, {
    from: { purseId: await systemPurse(harness.db, 'treasury') },
    to: { purseId: pending },
    amount: (tokens * ONE).toString(),
    reason: 'test_burn',
  });
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO burn_batches (amount) VALUES ($1::numeric) RETURNING id`,
    [(tokens * ONE).toString()],
  );
  return rows[0]!.id;
}

function settled(batchId: string, tokens: bigint): VaultEvent {
  logs += 1;
  return {
    txHash: `0x${logs.toString(16).padStart(64, '0')}` as Hash,
    logIndex: 1,
    blockNumber: BigInt(7000 + logs),
    blockHash: `0x${'ef'.repeat(32)}` as Hash,
    event: 'BurnSettled',
    batchId: uuidOnChain(batchId),
    amount: tokens * ONE,
  };
}

async function mirror(event: VaultEvent) {
  return inTransaction(harness.db, (tx) =>
    mirrorVaultEvent(tx, { chainId: CHAIN, vault: VAULT }, event),
  );
}

async function pending(): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE kind = 'burn_pending' AND account_id IS NULL`,
  );
  return BigInt(rows[0]?.balance ?? '0') / ONE;
}

describe('settling burns', () => {
  it('burns a batch from the ledger on its settlement, once however often it is seen', async () => {
    const batch = await batchOf(300n);
    const burnedBefore = BigInt((await supplyOf(harness.db)).burned);
    const event = settled(batch, 300n);

    expect(await mirror(event)).toEqual({ kind: 'burn_settled', fresh: true, matchedId: batch });
    expect(await mirror(event)).toEqual({ kind: 'burn_settled', fresh: false, matchedId: null });
    expect(await pending()).toBe(0n);
    expect(BigInt((await supplyOf(harness.db)).burned)).toBe(burnedBefore + 300n * ONE);
    const { rows } = await harness.db.query<{ status: string; settle_block: string }>(
      'SELECT status, settle_block::text FROM burn_batches WHERE id = $1',
      [batch],
    );
    expect(rows[0]).toEqual({ status: 'settled', settle_block: event.blockNumber.toString() });
    expect(await pausedBecause(harness.db)).toBeNull();
    expect(await audit(harness.db)).toBe(true);
  });

  it('pauses withdrawals, and burns nothing, for a settlement nobody asked for', async () => {
    const batch = await batchOf(300n);

    const wrongAmount = await mirror(settled(batch, 301n));
    expect(wrongAmount.kind).toBe('unknown_burn');
    expect(await pausedBecause(harness.db)).toMatch(/a burn nobody asked for/);
    await harness.db.query(`DELETE FROM service_flags`);

    const unknown = await mirror(settled(randomUUID(), 300n));
    expect(unknown.kind).toBe('unknown_burn');
    expect(await pausedBecause(harness.db)).not.toBeNull();

    expect(await pending()).toBe(300n);
    const { rows } = await harness.db.query<{ status: string }>(
      'SELECT status FROM burn_batches WHERE id = $1',
      [batch],
    );
    expect(rows[0]?.status).toBe('pending');
  });

  it('never settles a batch twice, even from a second settlement event', async () => {
    const batch = await batchOf(50n);
    expect((await mirror(settled(batch, 50n))).kind).toBe('burn_settled');
    // The vault settles a batch once, so a second event for it is not the vault's doing.
    expect((await mirror(settled(batch, 50n))).kind).toBe('unknown_burn');
    expect(await pausedBecause(harness.db)).not.toBeNull();
    expect(await pending()).toBe(0n);
  });
});
