/**
 * The deposit indexer: the ledger following the chain (decision 0048, the Phase 10 plan).
 *
 * It reads the token's Transfer logs up to a block the chain can no longer take back, the
 * `finalized` block by the owner's choice, and mirrors each one into the ledger:
 * - **into the vault from a linked wallet:** a deposit, credited to that wallet's account;
 * - **into the vault from anyone else:** held in `suspense` for a person to decide;
 * - **a mint to a wallet:** lands in `outside`, the ledger's picture of every token on chain
 *   that is not in the vault; a burn from a wallet leaves it;
 * - **the treasury minted into the vault:** matched to the ledger's own genesis, once; any
 *   further mint into the vault is held in `suspense`;
 * - **out of the vault:** a release (a withdrawal, 10e) or a settled burn (10f). Recorded and
 *   left for those milestones to match, since nothing should send one yet.
 *
 * **Every log is acted on once.** Its transaction and position are the `chain_events` key and
 * the ledger entry's idempotency key, so a restart, a rescan from the start or a second indexer
 * running beside the first can never credit a deposit twice. Batches also take a transaction lock,
 * so two indexers take turns rather than racing.
 *
 * **A tripwire.** The indexer remembers the hash of the last block it read. If the chain ever
 * answers a different hash for that block, it stops with `ChainRewritten` rather than build on a
 * history that changed beneath it. Below the finalized block that should never happen, which is
 * exactly why it is worth stopping for.
 *
 * The server never takes a transaction hash from a client as proof of anything. It credits only
 * what this reads from the chain.
 */

import { getAddress, parseAbiItem, type Address, type Hash } from 'viem';
import { inTransaction, type Database, type Transaction } from '../db.js';
import { ASSET, playerPurseIn, recordIn, systemPurseIn } from '../economy/ledger.js';
import type { ChainAccess } from './client.js';
import { observeHolding } from './holdings.js';

/** The ERC-20 Transfer event: the one thing the indexer reads. */
export const TRANSFER = parseAbiItem(
  'event Transfer(address indexed from, address indexed to, uint256 value)',
);

const ZERO = '0x0000000000000000000000000000000000000000';

/** The ledger entry the genesis migration wrote for the treasury. */
const GENESIS_KEY = `genesis:${ASSET}:treasury`;

export interface IndexerSettings {
  readonly chainId: number;
  readonly token: Address;
  readonly vault: Address;
  /** The first block to read: the deployment's. */
  readonly startBlock: bigint;
  /** The newest block a transfer counts from. */
  readonly creditAt: 'finalized' | 'safe';
  /** The most blocks one read covers. */
  readonly batchBlocks: bigint;
}

/** One Transfer log, as the indexer acts on it. */
export interface TokenTransfer {
  readonly txHash: Hash;
  readonly logIndex: number;
  readonly blockNumber: bigint;
  readonly blockHash: Hash;
  readonly from: Address;
  readonly to: Address;
  readonly value: bigint;
}

export type TransferKind =
  | 'deposit'
  | 'unattributed'
  | 'genesis'
  | 'mint'
  | 'burn'
  | 'release'
  | 'vault_burn'
  | 'between_wallets';

/** What mirroring one transfer did. */
export interface Mirrored {
  readonly kind: TransferKind;
  /** False when this log had already been acted on, by this indexer or another. */
  readonly fresh: boolean;
  /** The account a deposit was credited to. */
  readonly accountId: string | null;
}

/** What one pass over the chain read. */
export interface IndexedRange {
  readonly from: bigint;
  readonly to: bigint;
  readonly transfers: number;
  readonly credited: number;
  /** Whether the indexer has reached the newest block it may read. */
  readonly caughtUp: boolean;
}

/** The chain no longer agrees with a block the indexer already read past. */
export class ChainRewritten extends Error {
  constructor(
    readonly blockNumber: bigint,
    readonly expected: string,
    readonly found: string | null,
  ) {
    super(`block ${blockNumber} was ${expected} and is now ${found ?? 'gone'}`);
    this.name = 'ChainRewritten';
  }
}

function lower(address: string): string {
  return address.toLowerCase();
}

/** What a transfer is to the game, by where it came from and went. */
function classify(transfer: TokenTransfer, vault: string): Exclude<TransferKind, 'unattributed'> {
  const from = lower(transfer.from);
  const to = lower(transfer.to);
  if (to === vault) return from === ZERO ? 'genesis' : 'deposit';
  if (from === vault) return to === ZERO ? 'vault_burn' : 'release';
  if (from === ZERO) return 'mint';
  if (to === ZERO) return 'burn';
  return 'between_wallets';
}

async function accountByWallet(tx: Transaction, wallet: string): Promise<string | null> {
  const { rows } = await tx.query<{ id: string }>(
    'SELECT id FROM accounts WHERE wallet_address = $1',
    [wallet],
  );
  return rows[0]?.id ?? null;
}

/** Whether a mint into the vault is the treasury's: the genesis amount, and the first such. */
async function isGenesis(tx: Transaction, chainId: number, amount: bigint): Promise<boolean> {
  const matched = await tx.query(
    `SELECT 1 FROM chain_events WHERE chain_id = $1 AND kind = 'genesis' LIMIT 1`,
    [chainId],
  );
  if ((matched.rowCount ?? 0) > 0) return false;
  const { rows } = await tx.query<{ amount: string }>(
    'SELECT amount::text FROM ledger_entries WHERE idempotency_key = $1',
    [GENESIS_KEY],
  );
  return rows[0]?.amount === amount.toString();
}

/** The ledger movement a transfer of `kind` makes, or null for one that waits or writes nothing. */
async function movementFor(
  tx: Transaction,
  kind: TransferKind,
  accountId: string | null,
): Promise<{ from: string | null; to: string | null; reason: string } | null> {
  const outside = () => systemPurseIn(tx, 'outside');
  switch (kind) {
    case 'deposit':
      if (accountId === null) throw new Error('a deposit with no account');
      return { from: await outside(), to: await playerPurseIn(tx, accountId), reason: 'deposit' };
    case 'unattributed':
      return {
        from: await outside(),
        to: await systemPurseIn(tx, 'suspense'),
        reason: 'deposit_unattributed',
      };
    case 'mint':
      return { from: null, to: await outside(), reason: 'chain_mint' };
    case 'burn':
      return { from: await outside(), to: null, reason: 'chain_burn' };
    default:
      return null;
  }
}

/**
 * Mirrors one transfer into the ledger, inside the caller's transaction, at most once. Throws
 * `InsufficientFunds` if `outside` cannot cover a deposit, which means the indexer began after
 * tokens had already left the vault: it must start from the deployment block.
 */
export async function mirrorTransfer(
  tx: Transaction,
  settings: Pick<IndexerSettings, 'chainId' | 'vault'>,
  transfer: TokenTransfer,
): Promise<Mirrored> {
  const vault = lower(settings.vault);
  const base = classify(transfer, vault);
  if (base === 'between_wallets') return { kind: base, fresh: false, accountId: null };

  const already = await tx.query(
    'SELECT 1 FROM chain_events WHERE chain_id = $1 AND tx_hash = $2 AND log_index = $3',
    [settings.chainId, lower(transfer.txHash), transfer.logIndex],
  );
  if ((already.rowCount ?? 0) > 0) return { kind: base, fresh: false, accountId: null };

  let kind: TransferKind = base;
  let accountId: string | null = null;
  if (base === 'deposit') {
    accountId = await accountByWallet(tx, lower(transfer.from));
    if (accountId === null) kind = 'unattributed';
  } else if (base === 'genesis' && !(await isGenesis(tx, settings.chainId, transfer.value))) {
    // More minted into the vault than the treasury: a person decides whose it is.
    kind = 'mint';
  }

  let entryId: string | null = null;
  const movement =
    kind === 'mint' && base === 'genesis'
      ? { from: null, to: await systemPurseIn(tx, 'suspense'), reason: 'chain_mint_to_vault' }
      : await movementFor(tx, kind, accountId);
  if (movement !== null) {
    const entry = await recordIn(tx, {
      from: movement.from === null ? null : { purseId: movement.from },
      to: movement.to === null ? null : { purseId: movement.to },
      amount: transfer.value.toString(),
      reason: movement.reason,
      idempotencyKey: `chain:${settings.chainId}:${lower(transfer.txHash)}:${transfer.logIndex}`,
      detail: {
        txHash: lower(transfer.txHash),
        logIndex: transfer.logIndex,
        block: transfer.blockNumber.toString(),
        from: lower(transfer.from),
        to: lower(transfer.to),
      },
    });
    entryId = entry.id;
  }

  await tx.query(
    `INSERT INTO chain_events
         (chain_id, tx_hash, log_index, block_number, block_hash, kind, from_address, to_address,
          amount, account_id, ledger_entry)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9::numeric, $10, $11)`,
    [
      settings.chainId,
      lower(transfer.txHash),
      transfer.logIndex,
      transfer.blockNumber.toString(),
      lower(transfer.blockHash),
      kind,
      lower(transfer.from),
      lower(transfer.to),
      transfer.value.toString(),
      accountId,
      entryId,
    ],
  );
  return { kind, fresh: true, accountId };
}

async function cursorOf(
  db: Database | Transaction,
  settings: IndexerSettings,
): Promise<{ block: bigint; hash: string } | null> {
  const { rows } = await db.query<{ block_number: string; block_hash: string }>(
    `SELECT block_number::text, block_hash FROM chain_cursors
      WHERE chain_id = $1 AND contract = $2`,
    [settings.chainId, lower(settings.token)],
  );
  const row = rows[0];
  return row === undefined ? null : { block: BigInt(row.block_number), hash: row.block_hash };
}

/** Stops with `ChainRewritten` unless the chain still has the block the cursor stands on. */
async function checkCursor(chain: ChainAccess, cursor: { block: bigint; hash: string }) {
  let found: string | null = null;
  try {
    found = lower((await chain.client.getBlock({ blockNumber: cursor.block })).hash ?? '');
  } catch {
    found = null;
  }
  if (found !== cursor.hash) throw new ChainRewritten(cursor.block, cursor.hash, found);
}

/** Reads the token's transfers in [from, to], in the order they happened. */
async function transfersIn(
  chain: ChainAccess,
  settings: IndexerSettings,
  from: bigint,
  to: bigint,
): Promise<TokenTransfer[]> {
  const logs = await chain.client.getLogs({
    address: settings.token,
    event: TRANSFER,
    fromBlock: from,
    toBlock: to,
  });
  return logs
    .filter(
      (log) =>
        log.transactionHash !== null &&
        log.blockHash !== null &&
        log.blockNumber !== null &&
        log.logIndex !== null &&
        log.args.from !== undefined &&
        log.args.to !== undefined &&
        log.args.value !== undefined,
    )
    .map((log) => ({
      txHash: log.transactionHash as Hash,
      logIndex: log.logIndex as number,
      blockNumber: log.blockNumber as bigint,
      blockHash: log.blockHash as Hash,
      from: getAddress(log.args.from as Address),
      to: getAddress(log.args.to as Address),
      value: log.args.value as bigint,
    }))
    .sort((a, b) =>
      a.blockNumber === b.blockNumber
        ? a.logIndex - b.logIndex
        : a.blockNumber < b.blockNumber
          ? -1
          : 1,
    );
}

/**
 * Reads one batch: from the block after the cursor to the newest block it may read, or a batch's
 * worth, mirrors every transfer in it, and moves the cursor, in one transaction. Then reads the
 * holdings of the linked wallets those transfers touched. Null when another indexer moved the
 * cursor first; the caller simply asks again.
 */
export async function indexOnce(
  db: Database,
  chain: ChainAccess,
  settings: IndexerSettings,
): Promise<IndexedRange | null> {
  const horizon = (await chain.client.getBlock({ blockTag: settings.creditAt })).number;
  const cursor = await cursorOf(db, settings);
  if (cursor !== null) await checkCursor(chain, cursor);

  const from = cursor === null ? settings.startBlock : cursor.block + 1n;
  if (horizon === null || from > horizon) {
    return { from, to: from - 1n, transfers: 0, credited: 0, caughtUp: true };
  }
  const end = from + settings.batchBlocks - 1n;
  const to = end < horizon ? end : horizon;
  const transfers = await transfersIn(chain, settings, from, to);
  const toHash = lower((await chain.client.getBlock({ blockNumber: to })).hash ?? '');

  const touched = new Set<string>();
  const outcome = await inTransaction(db, async (tx) => {
    // One indexer's batch at a time for this chain and token.
    await tx.query('SELECT pg_advisory_xact_lock(hashtext($1))', [
      `indexer-batch:${settings.chainId}:${lower(settings.token)}`,
    ]);
    const now = await cursorOf(tx, settings);
    if ((now?.block ?? null) !== (cursor?.block ?? null)) return null;

    let credited = 0;
    for (const transfer of transfers) {
      const mirrored = await mirrorTransfer(tx, settings, transfer);
      if (mirrored.fresh && mirrored.kind === 'deposit') credited += 1;
      touched.add(lower(transfer.from));
      touched.add(lower(transfer.to));
    }
    await tx.query(
      `INSERT INTO chain_cursors (chain_id, contract, block_number, block_hash, updated_at)
       VALUES ($1, $2, $3, $4, now())
       ON CONFLICT (chain_id, contract)
       DO UPDATE SET block_number = EXCLUDED.block_number, block_hash = EXCLUDED.block_hash,
                     updated_at = now()`,
      [settings.chainId, lower(settings.token), to.toString(), toHash],
    );
    return credited;
  });
  if (outcome === null) return null;

  await refreshTouchedHoldings(db, chain, touched);
  return { from, to, transfers: transfers.length, credited: outcome, caughtUp: to === horizon };
}

/** Reads again the holdings of the linked wallets a batch touched. A chain that does not answer
 *  leaves the last reading, which the entry rule judges by its age. */
async function refreshTouchedHoldings(
  db: Database,
  chain: ChainAccess,
  touched: Set<string>,
): Promise<void> {
  touched.delete(ZERO);
  if (touched.size === 0) return;
  const { rows } = await db.query<{ wallet_address: string }>(
    'SELECT wallet_address FROM accounts WHERE wallet_address = ANY($1::text[])',
    [[...touched]],
  );
  for (const { wallet_address: wallet } of rows) {
    try {
      await observeHolding(db, chain, wallet);
    } catch {
      // The chain did not answer; the next batch or a run start will read it again.
    }
  }
}
