/**
 * The signer (decisions 0049 and 0050): the one process that holds the vault's operator key. It
 * pays approved withdrawals with the vault's `release`, and burns what the sinks burnt with
 * `settleBurn`. Nothing else in the service can do either.
 *
 * **Nothing is paid or burnt twice.** The vault pays each withdrawal id, and settles each burn
 * batch, at most once, however often the call is sent. The service's side is never to return a
 * player's coin, or gather a burn into a new batch, while a call could still go through:
 * 1. **Written down first.** Each call is signed, and its hash, nonce and signed bytes written to
 *    its withdrawal or batch, before it is broadcast. A crash between the two leaves a call the
 *    signer knows about and can broadcast again, never one it has forgotten.
 * 2. **Given up only when proven dead.** A call with no successful receipt is given up only when
 *    its nonce was spent without it by some block (it reverted there, or the operator's nonce had
 *    passed it there), that block is now final with the hash it was seen with, and the vault still
 *    says the call was not done. Nothing can ever mine it after that. Only then does a withdrawal
 *    go back to approved, to be sent again or cancelled by a person, or a batch back to pending.
 *    Every read is of a block header or of state at a recent block: a public node that keeps no
 *    old state, as the testnet's does not, can still prove it.
 * 3. **Checked before sending.** The vault is asked whether the call is already done, and the
 *    call is simulated, so one the vault would refuse (paused, over a limit) waits and is tried
 *    again later rather than spending gas on a certain revert.
 * 4. **One out at a time.** While a call is out with no receipt, nothing new is sent: a later
 *    nonce could not be mined before it anyway.
 *
 * Whether a call landed is the indexer's to say, when it reads the vault's `Released` or
 * `BurnSettled` event at a final block. The signer only sends. While withdrawals are paused it
 * does nothing at all.
 *
 * The key never leaves the operator this module is handed, and nothing here logs it.
 */

import {
  BaseError,
  ContractFunctionRevertedError,
  createWalletClient,
  encodeFunctionData,
  getAddress,
  http,
  keccak256,
  type Account,
  type Address,
  type Chain,
  type Hex,
  type Transport,
  type WalletClient,
} from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { inTransaction, type Database } from '../db.js';
import type { SignerKey } from '../config.js';
import { COLUMNS, pausedBecause, type WithdrawalRow } from '../wallet/withdrawals.js';
import { chainError, chainNamed, type ChainAccess } from './client.js';
import { uuidOnChain, VAULT_ABI } from './vault.js';

export interface SignerSettings {
  readonly vault: Address;
  /** How long to wait for a receipt after broadcasting, before the next pass looks again. */
  readonly receiptTimeoutMs: number;
  /** How long a call the vault would refuse waits before it is tried again. */
  readonly retryAfterMs: number;
  /** How long a call out with no receipt waits before it is broadcast again. */
  readonly rebroadcastAfterMs: number;
  /** A burn batch is gathered once this much waits in `burn_pending`, in base units... */
  readonly burnSettleAt: bigint;
  /** ...or once this long has passed since the last batch, whatever waits. */
  readonly burnSettleEveryMs: number;
}

/** The operator: its address, and a wallet client that signs as it. */
export interface Operator {
  readonly address: Address;
  readonly wallet: WalletClient<Transport, Chain, Account>;
}

/**
 * The operator for `key`: a private key from the signer's own git-ignored file, or, on a local
 * Anvil chain only, one of Anvil's unlocked accounts, which Anvil signs for.
 */
export function connectOperator(key: SignerKey, chainId: number, rpcUrl: string): Operator {
  const account: Account | Address =
    key.kind === 'private_key' ? privateKeyToAccount(key.privateKey) : getAddress(key.address);
  const wallet = createWalletClient({
    account,
    chain: chainNamed(chainId, rpcUrl),
    transport: http(rpcUrl, { timeout: 10_000, retryCount: 2 }),
  });
  return { address: wallet.account.address, wallet };
}

/** One of the vault's two calls, with its arguments. */
export type VaultCall =
  | { readonly functionName: 'release'; readonly args: readonly [Hex, Address, bigint] }
  | { readonly functionName: 'settleBurn'; readonly args: readonly [Hex, bigint] };

/** Where each call is written down, the vault's view that says it was done, and the status a
 *  call proven dead goes back to. */
const KINDS = {
  release: { table: 'withdrawals', done: 'released', back: 'approved' },
  settleBurn: { table: 'burn_batches', done: 'burnSettled', back: 'pending' },
} as const;

type Kind = keyof typeof KINDS;

export interface Refusal {
  readonly id: string;
  readonly error: string;
}

/** What one pass of the signer did. */
export interface SignerPass {
  /** Withdrawals are paused, and nothing was looked at. */
  readonly paused: boolean;
  /** Withdrawals whose release was broadcast. */
  readonly sent: string[];
  /** Withdrawals the vault would refuse just now, with its reason; tried again later. */
  readonly refused: Refusal[];
  /** Withdrawals and batches whose call was proven dead, and which went back to wait again. */
  readonly gaveUp: string[];
  /** Withdrawals and batches the vault had already done, left for the indexer to finish. */
  readonly alreadyDone: string[];
  /** Burn batches gathered from `burn_pending`. */
  readonly gathered: string[];
  /** Burn batches whose settlement was broadcast. */
  readonly settling: string[];
  /** Burn batches the vault would refuse just now. */
  readonly burnsRefused: Refusal[];
  /** Whether a call is out with no receipt yet, which holds back the next. */
  waiting: boolean;
}

function encode(call: VaultCall): Hex {
  return call.functionName === 'release'
    ? encodeFunctionData({ abi: VAULT_ABI, functionName: 'release', args: call.args })
    : encodeFunctionData({ abi: VAULT_ABI, functionName: 'settleBurn', args: call.args });
}

/** The vault's reason for refusing `call`, or null when it would succeed. Network failures are
 *  thrown, not mistaken for a refusal. */
async function refusalOf(
  chain: ChainAccess,
  operator: Operator,
  vault: Address,
  call: VaultCall,
): Promise<string | null> {
  try {
    if (call.functionName === 'release') {
      await chain.client.simulateContract({
        address: vault,
        abi: VAULT_ABI,
        functionName: 'release',
        args: call.args,
        account: operator.address,
      });
    } else {
      await chain.client.simulateContract({
        address: vault,
        abi: VAULT_ABI,
        functionName: 'settleBurn',
        args: call.args,
        account: operator.address,
      });
    }
    return null;
  } catch (error) {
    if (error instanceof BaseError) {
      const reverted = error.walk((cause) => cause instanceof ContractFunctionRevertedError);
      if (reverted instanceof ContractFunctionRevertedError) {
        return reverted.data?.errorName ?? reverted.reason ?? 'reverted';
      }
    }
    throw error;
  }
}

/** Gas a call is given beyond the estimate, in percent, so a busy block does not starve it. */
const GAS_HEADROOM = 120n;

/** A signed transaction, not yet broadcast: its bytes, its hash and the nonce it spends. */
export interface SignedCall {
  readonly raw: Hex;
  readonly hash: Hex;
  readonly nonce: number;
}

/**
 * Signs `call` to the vault as the operator, without broadcasting it. Every field is set here,
 * from the operator's pending nonce, the estimate and the chain's current fees, so the
 * transaction the signer writes down is exactly the one it broadcasts.
 */
export async function signCall(
  chain: ChainAccess,
  operator: Operator,
  vault: Address,
  call: VaultCall,
): Promise<SignedCall> {
  const data = encode(call);
  const [nonce, gas, fees, chainId] = await Promise.all([
    chain.client.getTransactionCount({ address: operator.address, blockTag: 'pending' }),
    chain.client.estimateGas({ account: operator.address, to: vault, data }),
    chain.client.estimateFeesPerGas(),
    chain.client.getChainId(),
  ]);
  const raw = await operator.wallet.signTransaction({
    account: operator.wallet.account,
    chain: operator.wallet.chain,
    type: 'eip1559',
    chainId,
    to: vault,
    data,
    nonce,
    gas: (gas * GAS_HEADROOM) / 100n,
    maxFeePerGas: fees.maxFeePerGas,
    maxPriorityFeePerGas: fees.maxPriorityFeePerGas,
  });
  return { raw, hash: keccak256(raw), nonce };
}

async function receiptOf(chain: ChainAccess, hash: Hex) {
  try {
    return await chain.client.getTransactionReceipt({ hash });
  } catch {
    return null;
  }
}

/** What one pass works with. */
interface Signing {
  readonly db: Database;
  readonly chain: ChainAccess;
  readonly operator: Operator;
  readonly settings: SignerSettings;
  readonly head: Head;
  readonly pass: SignerPass;
}

/** A block, by number and by the hash it had when it was seen. */
interface SeenBlock {
  readonly number: bigint;
  readonly hash: Hex;
}

/**
 * The chain's newest block, pinned once a pass so every read in the pass is of the same block,
 * and the finalized block's number. A load-balanced provider's `latest` differs from one call to
 * the next; a block named by number is either served exactly or refused.
 */
class Head {
  private newest: SeenBlock | null = null;
  private final: bigint | null = null;

  constructor(private readonly chain: ChainAccess) {}

  async latest(): Promise<SeenBlock> {
    if (this.newest === null) {
      const block = await this.chain.client.getBlock({ blockTag: 'latest' });
      if (block.number === null || block.hash === null) throw new Error('no newest block');
      this.newest = { number: block.number, hash: block.hash };
    }
    return this.newest;
  }

  async finalized(): Promise<bigint> {
    this.final ??= (await this.chain.client.getBlock({ blockTag: 'finalized' })).number ?? 0n;
    return this.final;
  }
}

/** Whether the vault had done `kind` for `id` by the pinned newest block: paid the withdrawal,
 *  or settled the batch. */
async function done(
  chain: ChainAccess,
  vault: Address,
  head: Head,
  kind: Kind,
  id: string,
): Promise<boolean> {
  return chain.client.readContract({
    address: vault,
    abi: VAULT_ABI,
    functionName: KINDS[kind].done,
    args: [uuidOnChain(id)],
    blockNumber: (await head.latest()).number,
  });
}

interface SentRow {
  readonly id: string;
  readonly tx_hash: Hex;
  readonly tx_nonce: string;
  readonly raw_tx: Hex;
  readonly last_attempt_at: Date | null;
  readonly nonce_spent_block: string | null;
  readonly nonce_spent_hash: Hex | null;
}

/**
 * A block by which `row`'s nonce was spent without it, if there is one yet: the block its receipt
 * says it reverted in, or the pinned newest block once the operator's nonce there has passed it.
 * Remembered on the row, so the proof can finish once that block is final.
 */
async function spentWithout(
  db: Database,
  chain: ChainAccess,
  operator: Operator,
  head: Head,
  table: string,
  row: SentRow,
  receipt: Awaited<ReturnType<typeof receiptOf>>,
): Promise<SeenBlock | null> {
  if (row.nonce_spent_block !== null && row.nonce_spent_hash !== null) {
    return { number: BigInt(row.nonce_spent_block), hash: row.nonce_spent_hash };
  }
  let seen: SeenBlock | null = null;
  if (receipt !== null) {
    seen = { number: receipt.blockNumber, hash: receipt.blockHash };
  } else {
    const newest = await head.latest();
    const nonce = await chain.client.getTransactionCount({
      address: operator.address,
      blockNumber: newest.number,
    });
    if (BigInt(nonce) > BigInt(row.tx_nonce)) seen = newest;
  }
  if (seen !== null) {
    await db.query(
      `UPDATE ${table} SET nonce_spent_block = $3, nonce_spent_hash = $4
        WHERE id = $1 AND status = 'sent' AND tx_hash = $2`,
      [row.id, row.tx_hash, seen.number.toString(), seen.hash.toLowerCase()],
    );
  }
  return seen;
}

/**
 * Follows every call of `kind` that is out: leaves a successful one for the indexer, broadcasts
 * again one with no receipt whose nonce is still free, and gives up one proven dead.
 */
async function followSent(signing: Signing, kind: Kind): Promise<void> {
  const { db, chain, operator, settings, head, pass } = signing;
  const { table, back } = KINDS[kind];
  const { rows } = await db.query<SentRow>(
    `SELECT id, tx_hash, tx_nonce::text, raw_tx, last_attempt_at, nonce_spent_block::text,
            nonce_spent_hash
       FROM ${table}
      WHERE status = 'sent' AND tx_hash IS NOT NULL AND tx_nonce IS NOT NULL
      ORDER BY tx_nonce`,
  );
  for (const row of rows) {
    const receipt = await receiptOf(chain, row.tx_hash);
    if (receipt?.status === 'success') continue;

    const spent = await spentWithout(db, chain, operator, head, table, row, receipt);
    if (spent !== null) {
      // Its nonce is gone, so it holds nothing back. It is dead once the block that showed it is
      // final, on the chain it was seen on, and the vault still has not done what it asked.
      if ((await head.finalized()) < spent.number) continue;
      const block = await chain.client.getBlock({ blockNumber: spent.number });
      if (block.hash?.toLowerCase() !== spent.hash.toLowerCase()) {
        // The chain changed under that sighting: forget it and look again.
        await db.query(
          `UPDATE ${table} SET nonce_spent_block = NULL, nonce_spent_hash = NULL
            WHERE id = $1 AND status = 'sent' AND tx_hash = $2`,
          [row.id, row.tx_hash],
        );
        continue;
      }
      if (await done(chain, settings.vault, head, kind, row.id)) continue;
      const { rowCount } = await db.query(
        `UPDATE ${table}
            SET status = '${back}', tx_hash = NULL, tx_nonce = NULL, raw_tx = NULL,
                nonce_spent_block = NULL, nonce_spent_hash = NULL,
                last_error = $3, last_attempt_at = now()
          WHERE id = $1 AND status = 'sent' AND tx_hash = $2`,
        [row.id, row.tx_hash, `${kind} ${row.tx_hash} was never done, and gave way`],
      );
      if ((rowCount ?? 0) > 0) pass.gaveUp.push(row.id);
      continue;
    }

    pass.waiting = true;
    const since = row.last_attempt_at?.getTime() ?? 0;
    if (Date.now() - since < settings.rebroadcastAfterMs) continue;
    let error: string | null = null;
    try {
      await chain.client.sendRawTransaction({ serializedTransaction: row.raw_tx });
    } catch (failure) {
      error = chainError(failure);
    }
    await db.query(
      `UPDATE ${table} SET last_attempt_at = now(), last_error = $2
        WHERE id = $1 AND status = 'sent'`,
      [row.id, error],
    );
  }
}

/** Sends `call` for the withdrawal or batch `id`, now `from` in `kind`'s table: unless the vault
 *  has done it already or would refuse it, it is signed, written down, broadcast and waited for. */
async function send(
  signing: Signing,
  kind: Kind,
  id: string,
  from: 'approved' | 'pending',
  call: VaultCall,
): Promise<void> {
  const { db, chain, operator, settings, head, pass } = signing;
  const { table } = KINDS[kind];
  if (await done(chain, settings.vault, head, kind, id)) {
    // Done by a call this signer lost track of; the indexer finishes it from the event.
    await db.query(
      `UPDATE ${table} SET status = 'sent', sent_at = now()
        WHERE id = $1 AND status = '${from}' AND tx_hash IS NULL`,
      [id],
    );
    pass.alreadyDone.push(id);
    return;
  }

  const refusal = await refusalOf(chain, operator, settings.vault, call);
  if (refusal !== null) {
    await db.query(
      `UPDATE ${table} SET last_error = $2, last_attempt_at = now()
        WHERE id = $1 AND status = '${from}'`,
      [id, refusal],
    );
    (kind === 'release' ? pass.refused : pass.burnsRefused).push({ id, error: refusal });
    return;
  }

  const { raw, hash, nonce } = await signCall(chain, operator, settings.vault, call);
  // Written down before it is broadcast, and only if nobody cancelled it or paused withdrawals
  // in the meantime.
  const written = await inTransaction(db, async (tx) => {
    if ((await pausedBecause(tx)) !== null) return false;
    const { rowCount } = await tx.query(
      `UPDATE ${table}
          SET status = 'sent', tx_hash = $2, tx_nonce = $3, raw_tx = $4, sent_at = now(),
              send_attempts = send_attempts + 1, last_attempt_at = now(), last_error = NULL
        WHERE id = $1 AND status = '${from}' AND tx_hash IS NULL`,
      [id, hash, nonce, raw.toLowerCase()],
    );
    return (rowCount ?? 0) === 1;
  });
  if (!written) return;

  try {
    await chain.client.sendRawTransaction({ serializedTransaction: raw });
  } catch (error) {
    // Perhaps it went, perhaps not: the next pass looks for it, and broadcasts it again.
    await db.query(`UPDATE ${table} SET last_error = $2 WHERE id = $1`, [id, chainError(error)]);
    pass.waiting = true;
    return;
  }
  (kind === 'release' ? pass.sent : pass.settling).push(id);
  try {
    await chain.client.waitForTransactionReceipt({ hash, timeout: settings.receiptTimeoutMs });
  } catch {
    // Not mined in time; the next pass follows it.
  }
}

/** Rows a refusal or a give-up has made wait, until `retryAfterMs` has passed. */
const READY = `(last_attempt_at IS NULL
                OR last_attempt_at < now() - make_interval(secs => $1::double precision))`;

/** Sends the oldest approved withdrawal's release. */
async function releaseNext(signing: Signing): Promise<void> {
  const { rows } = await signing.db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals
      WHERE status = 'approved' AND tx_hash IS NULL AND ${READY}
      ORDER BY signed_at
      LIMIT 1`,
    [signing.settings.retryAfterMs / 1000],
  );
  const row = rows[0];
  if (row === undefined) return;
  await send(signing, 'release', row.id, 'approved', {
    functionName: 'release',
    args: [uuidOnChain(row.id), getAddress(row.wallet), BigInt(row.amount)],
  });
}

/**
 * Gathers what waits in `burn_pending` into a batch, when it is due: once enough waits, or once
 * long enough has passed since the last batch. One batch is open at a time, so a batch is
 * everything waiting when it was gathered, up to the vault's daily total; anything over waits for
 * the next.
 */
async function gatherBurns(signing: Signing): Promise<void> {
  const { db, chain, settings, pass } = signing;
  const open = await db.query(
    `SELECT 1 FROM burn_batches WHERE status IN ('pending', 'sent') LIMIT 1`,
  );
  if ((open.rowCount ?? 0) > 0) return;
  const { rows } = await db.query<{ waiting: string; last: Date | null }>(
    `SELECT coalesce((SELECT sum(balance) FROM purses
                       WHERE kind = 'burn_pending' AND account_id IS NULL), 0)::text AS waiting,
            (SELECT max(created_at) FROM burn_batches) AS last`,
  );
  const waiting = BigInt(rows[0]?.waiting ?? '0');
  const last = rows[0]?.last ?? null;
  if (waiting === 0n) return;
  const due =
    waiting >= settings.burnSettleAt ||
    last === null ||
    Date.now() - last.getTime() >= settings.burnSettleEveryMs;
  if (!due) return;

  const cap = await chain.client.readContract({
    address: settings.vault,
    abi: VAULT_ABI,
    functionName: 'dailyBurnCap',
  });
  const amount = waiting < cap ? waiting : cap;
  const created = await db.query<{ id: string }>(
    `INSERT INTO burn_batches (amount) VALUES ($1::numeric) RETURNING id`,
    [amount.toString()],
  );
  const id = created.rows[0]?.id;
  if (id !== undefined) pass.gathered.push(id);
}

/** Sends the open batch's settlement, when it is pending. */
async function settleNext(signing: Signing): Promise<void> {
  const { rows } = await signing.db.query<{ id: string; amount: string }>(
    `SELECT id, amount::text FROM burn_batches
      WHERE status = 'pending' AND tx_hash IS NULL AND ${READY}
      ORDER BY created_at
      LIMIT 1`,
    [signing.settings.retryAfterMs / 1000],
  );
  const row = rows[0];
  if (row === undefined) return;
  await send(signing, 'settleBurn', row.id, 'pending', {
    functionName: 'settleBurn',
    args: [uuidOnChain(row.id), BigInt(row.amount)],
  });
}

/**
 * One pass: follow every call that is out; then, unless one is still waiting for a receipt,
 * release the next withdrawal, and gather and settle burns. Does nothing while withdrawals are
 * paused.
 */
export async function signOnce(
  db: Database,
  chain: ChainAccess,
  operator: Operator,
  settings: SignerSettings,
): Promise<SignerPass> {
  const pass: SignerPass = {
    paused: false,
    sent: [],
    refused: [],
    gaveUp: [],
    alreadyDone: [],
    gathered: [],
    settling: [],
    burnsRefused: [],
    waiting: false,
  };
  if ((await pausedBecause(db)) !== null) return { ...pass, paused: true };
  const signing: Signing = { db, chain, operator, settings, head: new Head(chain), pass };
  await followSent(signing, 'release');
  await followSent(signing, 'settleBurn');
  if (!pass.waiting) await releaseNext(signing);
  if (!pass.waiting) await gatherBurns(signing);
  if (!pass.waiting) await settleNext(signing);
  return pass;
}
