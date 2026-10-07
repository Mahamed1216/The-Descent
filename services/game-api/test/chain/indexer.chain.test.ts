/**
 * The deposit indexer against a real chain (decision 0048): the plan's acceptance for 10d.
 * - A deposit is credited once it is final, and only then.
 * - It is credited once however it is read: again, after a rescan from the start, or by two
 *   indexers at once.
 * - A stranger's deposit waits in suspense.
 * - The holdings of linked wallets it saw move are read again.
 * - The books stay equal to the chain.
 * - It stops when the chain rewrites a block it had read past.
 *
 * One story, told in order against one deployment: each test builds on the last. Needs Anvil with
 * one-slot epochs, whose finalized block trails the newest by two, and the contracts built; see
 * vitest.chain.config.ts.
 */

import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { Address } from 'viem';
import { connectChain, type ChainAccess } from '../../src/chain/client.js';
import {
  ChainRewritten,
  indexOnce,
  type IndexedRange,
  type IndexerSettings,
} from '../../src/chain/indexer.js';
import { LOCAL_CHAIN_ID } from '../../src/config.js';
import { linkWallet } from '../../src/economy/entry.js';
import { purseFor } from '../../src/economy/ledger.js';
import {
  asDevice,
  registerDevice,
  startHarness,
  type Harness,
  type RegisteredDevice,
} from '../helpers.js';
import {
  accounts,
  deploy,
  mine,
  payer,
  read,
  reader,
  remember,
  requireAnvil,
  rewind,
  RPC,
  send,
  sendAs,
} from './anvil.js';

const ONE = 10n ** 18n;
const TREASURY = 100_000_000n * ONE;

let harness: Harness;
let chain: ChainAccess;
let settings: IndexerSettings;
let token: Address;
let vault: Address;
let player: Address;
let stranger: Address;
let account: RegisteredDevice;

beforeAll(async () => {
  await requireAnvil();
  const admin = await payer();
  [, player, stranger] = (await accounts()) as [Address, Address, Address];
  const startBlock = (await reader.getBlockNumber()) + 1n;
  token = await deploy('DescentToken', ['Descent Test Token', 'tDESCENT', admin]);
  vault = await deploy('DescentVault', [
    token,
    admin,
    admin,
    admin,
    100_000n * ONE,
    1_000_000n * ONE,
    1_000_000n * ONE,
  ]);
  // The deployment's genesis: the treasury, straight into the vault.
  await send(token, 'DescentToken', 'mint', [vault, TREASURY]);

  harness = await startHarness({
    config: {
      chainRpcUrl: RPC,
      chainId: LOCAL_CHAIN_ID,
      tokenAddress: token.toLowerCase(),
      vaultAddress: vault.toLowerCase(),
    },
  });
  chain = connectChain({ chainId: LOCAL_CHAIN_ID, chainRpcUrl: RPC, tokenAddress: token })!;
  settings = {
    chainId: LOCAL_CHAIN_ID,
    token,
    vault,
    startBlock,
    creditAt: 'finalized',
    batchBlocks: 3n,
  };
  account = await registerDevice(harness.app);
  await linkWallet(harness.db, account.accountId, player);
});

afterAll(async () => {
  await harness?.close();
});

/** Reads until caught up, as the indexer's process does. */
async function catchUp(): Promise<IndexedRange[]> {
  const ranges: IndexedRange[] = [];
  for (let pass = 0; pass < 200; pass += 1) {
    const range = await indexOnce(harness.db, chain, settings);
    if (range !== null) ranges.push(range);
    if (range?.caughtUp === true) return ranges;
  }
  throw new Error('the indexer never caught up');
}

async function playerCoin(): Promise<bigint> {
  const purse = await purseFor(harness.db, account.accountId);
  const { rows } = await harness.db.query<{ balance: string }>(
    'SELECT balance::text FROM purses WHERE id = $1',
    [purse],
  );
  return BigInt(rows[0]?.balance ?? '0');
}

async function system(kind: string): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    'SELECT balance::text FROM purses WHERE kind = $1 AND account_id IS NULL',
    [kind],
  );
  return BigInt(rows[0]?.balance ?? '0');
}

async function deposit(from: Address, tokens: bigint): Promise<void> {
  await sendAs(from, token, 'DescentToken', 'transfer', [vault, tokens * ONE]);
}

describe('the deposit indexer', () => {
  it('credits a deposit once it is final, and only then', async () => {
    await send(token, 'DescentToken', 'mint', [player, 60_000n * ONE]);
    await deposit(player, 20_000n);
    await catchUp();
    expect(await playerCoin()).toBe(0n);

    // Two more blocks, and the deposit's block is finalized.
    await mine(2);
    const ranges = await catchUp();
    expect(ranges.reduce((sum, range) => sum + range.credited, 0)).toBe(1);
    expect(await playerCoin()).toBe(20_000n * ONE);
    expect(await system('outside')).toBe(40_000n * ONE);

    const listed = await harness.app.inject({
      method: 'GET',
      url: '/v1/wallet/deposits',
      headers: asDevice(account),
    });
    expect((listed.json() as { deposits: { amount: string }[] }).deposits).toEqual([
      expect.objectContaining({ amount: String(20_000n * ONE), from: player.toLowerCase() }),
    ]);
  });

  it('never credits a deposit twice: not again, not after a rescan, not by two indexers', async () => {
    await catchUp();
    expect(await playerCoin()).toBe(20_000n * ONE);

    // A rescan from the deployment, as after losing the cursor.
    await harness.db.query('DELETE FROM chain_cursors');
    await catchUp();
    expect(await playerCoin()).toBe(20_000n * ONE);

    // Two indexers reading the same new deposit at the same moment.
    await deposit(player, 5_000n);
    await mine(2);
    await Promise.all([catchUp(), catchUp()]);
    expect(await playerCoin()).toBe(25_000n * ONE);
    const { rows } = await harness.db.query(`SELECT 1 FROM chain_events WHERE kind = 'deposit'`);
    expect(rows).toHaveLength(2);
  });

  it("holds a stranger's deposit in suspense", async () => {
    await send(token, 'DescentToken', 'mint', [stranger, 1_000n * ONE]);
    await deposit(stranger, 300n);
    await mine(2);
    await catchUp();
    expect(await system('suspense')).toBe(300n * ONE);
  });

  it('reads again the holdings of the linked wallets it saw move', async () => {
    const { rows } = await harness.db.query<{ balance: string; source: string }>(
      'SELECT balance::text, source FROM wallet_holdings WHERE wallet_address = $1',
      [player.toLowerCase()],
    );
    expect(rows[0]).toEqual({ balance: String(35_000n * ONE), source: 'chain' });
  });

  it('keeps the books equal to the chain', async () => {
    // Nothing has moved since the last finalized transfer, so the newest balances are the
    // finalized ones the ledger mirrors.
    const inTheVault = (await read(token, 'DescentToken', 'balanceOf', [vault])) as bigint;
    const supply = (await read(token, 'DescentToken', 'totalSupply')) as bigint;

    const { rows } = await harness.db.query<{ kind: string; total: string }>(
      'SELECT kind, sum(balance)::text AS total FROM purses GROUP BY kind',
    );
    const totals = Object.fromEntries(rows.map((row) => [row.kind, BigInt(row.total)]));
    const outside = totals['outside'] ?? 0n;
    const everything = Object.values(totals).reduce((sum, value) => sum + value, 0n);
    expect(everything - outside).toBe(inTheVault);
    expect(everything).toBe(supply);
  });

  it('stops when the chain rewrites a block it had read past', async () => {
    const before = await remember();
    await send(token, 'DescentToken', 'mint', [stranger, 1n * ONE]);
    await mine(3);
    await catchUp();

    // A reorganisation: those blocks are gone, and others take their place.
    await rewind(before);
    await send(token, 'DescentToken', 'mint', [stranger, 2n * ONE]);
    await mine(4);
    await expect(indexOnce(harness.db, chain, settings)).rejects.toBeInstanceOf(ChainRewritten);
  });
});
