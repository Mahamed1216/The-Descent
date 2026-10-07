/**
 * Reconciliation (decision 0050): the ledger checked against the chain, at a block neither can
 * change.
 *
 * The indexer mirrors every event up to its cursor and moves the cursor in one transaction, so
 * the ledger, read in one snapshot, is the chain as of the cursor's block: a final block, by the
 * owner's choice. There, exactly:
 * - **the vault's balance** equals every purse except `outside`;
 * - **the token's supply** equals every purse.
 *
 * The records must pair up too:
 * - every release out of the vault has its `Released` event, matched or flagged;
 * - every burn from the vault has its `BurnSettled`;
 * - every finished withdrawal and settled batch has its event;
 * - every credited deposit has its ledger entry.
 *
 * **Reading the chain at that block.** A public node may keep no old state; the testnet's does
 * not, even for the finalized block. So the balance and the supply are read at the newest block,
 * pinned by number, and walked back to the cursor's block through the token's Transfer logs in
 * between, which every node keeps. OpenZeppelin's token logs every change to a balance and to
 * the supply as a Transfer, so the walk is exact.
 *
 * **A second provider**, when one is named, is asked for the cursor's block, so one provider alone
 * cannot have fed the indexer a history the rest of the chain does not share.
 *
 * **Nothing to compare before the treasury is minted.** The ledger holds the treasury from its
 * genesis; the chain holds it only once the deployment mints it into the vault, and that block is
 * final. Until the indexer has read the vault's first mint, there is nothing to check yet. If that
 * mint was not the treasury, the indexer held it in suspense, and the comparison then shows the
 * treasury missing from the vault.
 *
 * **Any difference pauses withdrawals**, and so the signer, until a person has looked. A
 * difference must be seen twice in a row: a reorganisation of the newest blocks between two reads
 * could show one once, and nothing real goes away on a second look.
 */

import { erc20Abi, parseAbiItem, type Address } from 'viem';
import type { Database } from '../db.js';
import { ASSET } from '../economy/ledger.js';
import { pauseWithdrawals } from '../wallet/withdrawals.js';
import type { ChainAccess } from './client.js';

const TRANSFER = parseAbiItem(
  'event Transfer(address indexed from, address indexed to, uint256 value)',
);

const ZERO = '0x0000000000000000000000000000000000000000';

export interface ReconcileSettings {
  readonly chainId: number;
  readonly token: Address;
  readonly vault: Address;
  /** The most blocks one read of the logs covers, as the indexer's. */
  readonly batchBlocks: bigint;
}

/** Two numbers that should be equal: what the chain says and what the ledger says. */
export interface Pair {
  readonly chain: bigint;
  readonly ledger: bigint;
}

export interface Reconciliation {
  /** The block checked: the indexer's cursor. Null when the indexer has read nothing yet. */
  readonly block: bigint | null;
  /** Whether there was anything to compare: false until the vault's first mint is read. */
  readonly ready: boolean;
  readonly vault: Pair | null;
  readonly supply: Pair | null;
  /** What disagreed, in words; empty when the books and the chain agree. */
  readonly differences: string[];
  /** Whether this check paused withdrawals. */
  readonly paused: boolean;
}

interface Snapshot {
  readonly block: bigint;
  readonly hash: string;
  /** Whether the indexer has read the vault's first mint: the treasury, or anything else. */
  readonly minted: boolean;
  readonly inside: bigint;
  readonly everything: bigint;
  readonly events: Record<string, number>;
  readonly finished: number;
  readonly settled: number;
  readonly credits: number;
}

/** The ledger and the cursor, in one snapshot, so the two are of the same moment. */
async function snapshot(db: Database, settings: ReconcileSettings): Promise<Snapshot | null> {
  const client = await db.connect();
  try {
    await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    const cursor = await client.query<{ block_number: string; block_hash: string }>(
      `SELECT block_number::text, block_hash FROM chain_cursors
        WHERE chain_id = $1 AND contract = $2`,
      [settings.chainId, settings.token.toLowerCase()],
    );
    const at = cursor.rows[0];
    if (at === undefined) {
      await client.query('COMMIT');
      return null;
    }
    const purses = await client.query<{ inside: string; everything: string }>(
      `SELECT coalesce(sum(balance) FILTER (WHERE kind <> 'outside'), 0)::text AS inside,
              coalesce(sum(balance), 0)::text AS everything
         FROM purses WHERE asset = $1`,
      [ASSET],
    );
    const events = await client.query<{ kind: string; n: number }>(
      `SELECT kind, count(*)::int AS n FROM chain_events WHERE chain_id = $1 GROUP BY kind`,
      [settings.chainId],
    );
    const counts = await client.query<{
      minted: boolean;
      finished: number;
      settled: number;
      credits: number;
    }>(
      `SELECT EXISTS (SELECT 1 FROM chain_events
                       WHERE chain_id = $2 AND from_address = $3 AND to_address = $4) AS minted,
              (SELECT count(*)::int FROM withdrawals WHERE status = 'finished') AS finished,
              (SELECT count(*)::int FROM burn_batches WHERE status = 'settled') AS settled,
              (SELECT count(*)::int FROM ledger_entries
                WHERE reason = 'deposit' AND idempotency_key LIKE $1) AS credits`,
      [`chain:${settings.chainId}:%`, settings.chainId, ZERO, settings.vault.toLowerCase()],
    );
    await client.query('COMMIT');
    return {
      block: BigInt(at.block_number),
      hash: at.block_hash,
      minted: counts.rows[0]?.minted ?? false,
      inside: BigInt(purses.rows[0]?.inside ?? '0'),
      everything: BigInt(purses.rows[0]?.everything ?? '0'),
      events: Object.fromEntries(events.rows.map((row) => [row.kind, row.n])),
      finished: counts.rows[0]?.finished ?? 0,
      settled: counts.rows[0]?.settled ?? 0,
      credits: counts.rows[0]?.credits ?? 0,
    };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

/**
 * The vault's balance and the token's supply as of `block`: read at the newest block, pinned by
 * number, and walked back through the Transfer logs in between.
 */
async function chainAt(
  chain: ChainAccess,
  settings: ReconcileSettings,
  block: bigint,
): Promise<{ vault: bigint; supply: bigint }> {
  const newest = (await chain.client.getBlock({ blockTag: 'latest' })).number;
  if (newest === null || newest < block) {
    throw new Error(`the provider's newest block is behind the indexer's ${block}`);
  }
  const [vaultNow, supplyNow] = await Promise.all([
    chain.client.readContract({
      address: settings.token,
      abi: erc20Abi,
      functionName: 'balanceOf',
      args: [settings.vault],
      blockNumber: newest,
    }),
    chain.client.readContract({
      address: settings.token,
      abi: erc20Abi,
      functionName: 'totalSupply',
      blockNumber: newest,
    }),
  ]);
  let vault = vaultNow;
  let supply = supplyNow;
  const ours = settings.vault.toLowerCase();
  for (let from = block + 1n; from <= newest; from += settings.batchBlocks) {
    const end = from + settings.batchBlocks - 1n;
    const logs = await chain.client.getLogs({
      address: settings.token,
      event: TRANSFER,
      fromBlock: from,
      toBlock: end < newest ? end : newest,
    });
    for (const log of logs) {
      const sender = log.args.from?.toLowerCase();
      const recipient = log.args.to?.toLowerCase();
      const value = log.args.value ?? 0n;
      // Undo each later transfer, newest state back to the cursor's.
      if (recipient === ours) vault -= value;
      if (sender === ours) vault += value;
      if (sender === ZERO) supply -= value;
      if (recipient === ZERO) supply += value;
    }
  }
  return { vault, supply };
}

/** Whether a second provider has the cursor's block, final, with the same hash. */
async function secondOpinion(
  second: ChainAccess,
  block: bigint,
  hash: string,
): Promise<string | null> {
  const [theirs, final] = await Promise.all([
    second.client.getBlock({ blockNumber: block }),
    second.client.getBlock({ blockTag: 'finalized' }),
  ]);
  if ((final.number ?? 0n) < block) {
    return `the second provider has not finalized block ${block} yet`;
  }
  if ((theirs.hash ?? '').toLowerCase() !== hash) {
    return `the second provider has ${theirs.hash ?? 'no hash'} for block ${block}, not ${hash}`;
  }
  return null;
}

/** Counts that must pair up, and how they did not. */
function unpaired(at: Snapshot): string[] {
  const count = (kind: string) => at.events[kind] ?? 0;
  const out: string[] = [];
  const pairs: [string, number, string, number][] = [
    [
      'releases out of the vault',
      count('release'),
      'Released events',
      count('withdrawal') + count('unknown_release'),
    ],
    [
      'burns from the vault',
      count('vault_burn'),
      'BurnSettled events',
      count('burn_settled') + count('unknown_burn'),
    ],
    ['finished withdrawals', at.finished, 'matched releases', count('withdrawal')],
    ['settled burn batches', at.settled, 'matched settlements', count('burn_settled')],
    ['credited deposits', count('deposit'), 'deposit entries in the ledger', at.credits],
  ];
  for (const [first, a, second, b] of pairs) {
    if (a !== b) out.push(`${a} ${first}, but ${b} ${second}`);
  }
  return out;
}

/** One look: the snapshot, the chain at its block, and what disagrees. */
async function look(
  db: Database,
  chain: ChainAccess,
  settings: ReconcileSettings,
  second: ChainAccess | null,
): Promise<Omit<Reconciliation, 'paused'>> {
  const at = await snapshot(db, settings);
  if (at === null) return { block: null, ready: false, vault: null, supply: null, differences: [] };
  if (!at.minted) {
    return { block: at.block, ready: false, vault: null, supply: null, differences: [] };
  }
  const differences: string[] = [];

  const header = await chain.client.getBlock({ blockNumber: at.block });
  if ((header.hash ?? '').toLowerCase() !== at.hash) {
    differences.push(
      `the chain has ${header.hash ?? 'no hash'} for block ${at.block}, not ${at.hash}`,
    );
  }
  if (second !== null) {
    const disagreement = await secondOpinion(second, at.block, at.hash);
    if (disagreement !== null) differences.push(disagreement);
  }

  const onChain = await chainAt(chain, settings, at.block);
  const vault = { chain: onChain.vault, ledger: at.inside };
  const supply = { chain: onChain.supply, ledger: at.everything };
  if (vault.chain !== vault.ledger) {
    differences.push(
      `the vault holds ${vault.chain} on chain at block ${at.block}, and the ledger ${vault.ledger}`,
    );
  }
  if (supply.chain !== supply.ledger) {
    differences.push(
      `the supply is ${supply.chain} on chain at block ${at.block}, and ${supply.ledger} in the ledger`,
    );
  }
  differences.push(...unpaired(at));
  return { block: at.block, ready: true, vault, supply, differences };
}

/**
 * Checks the ledger against the chain at the indexer's cursor, and pauses withdrawals on any
 * difference seen twice. A provider that cannot answer throws, and pauses nothing: not being able
 * to look is not a difference.
 */
export async function reconcileOnce(
  db: Database,
  chain: ChainAccess,
  settings: ReconcileSettings,
  second: ChainAccess | null = null,
): Promise<Reconciliation> {
  const first = await look(db, chain, settings, second);
  if (first.differences.length === 0) return { ...first, paused: false };
  const again = await look(db, chain, settings, second);
  if (again.differences.length === 0) return { ...again, paused: false };
  await pauseWithdrawals(
    db,
    `reconciliation at block ${again.block}: ${again.differences.join('; ')}`,
  );
  return { ...again, paused: true };
}

/** The reconciliation as a log line's fields, with every number as a string. */
export function describeReconciliation(result: Reconciliation): Record<string, unknown> {
  return {
    block: result.block?.toString() ?? null,
    ready: result.ready,
    vault:
      result.vault === null
        ? null
        : { chain: result.vault.chain.toString(), ledger: result.vault.ledger.toString() },
    supply:
      result.supply === null
        ? null
        : { chain: result.supply.chain.toString(), ledger: result.supply.ledger.toString() },
    differences: result.differences,
    paused: result.paused,
  };
}
