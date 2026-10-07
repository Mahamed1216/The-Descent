/**
 * Withdrawals: coin leaving the game for the player's own wallet (decision 0049, the Phase 10
 * plan, the owner's rules).
 *
 * 1. The game asks for a withdrawal of a whole number of tokens. It is checked against the rules
 *    and given a short code, with nothing reserved yet.
 * 2. The player's linked wallet signs exactly that withdrawal, as EIP-712 typed data, on the
 *    browser page: who, how much, to which wallet, a single-use nonce, ten minutes. The game never
 *    holds a wallet or a key.
 * 3. Signing reserves the coin, moving the player's purse to `outbound`. A large withdrawal, a new
 *    account, or one tied to another account that withdrew lately, waits for a person.
 * 4. The signer, the one process with the vault's operator key, releases it from the vault.
 * 5. The indexer finishes it when it sees the vault's `Released` event at a final block, moving
 *    `outbound` to `outside`, once.
 *
 * **The rules.**
 * - **Destination:** only the linked wallet; there is no field to name another.
 * - **The hold:** a wallet linked to an account it did not come with waits 72 hours.
 * - **Limits:** 100,000 per withdrawal, 100,000 per account per UTC day, and 1,000,000 a day for
 *   everyone. The vault enforces the last too.
 * - **Review:** a person looks at anything over 25,000.
 * - **Pausing:** reconciliation can pause every withdrawal, and only a person resumes them.
 *
 * All the numbers are testnet placeholders until the owner sets mainnet values.
 */

import { randomBytes } from 'node:crypto';
import { getAddress, verifyTypedData, type Address, type Hex } from 'viem';
import { inTransaction, type Database, type Transaction } from '../db.js';
import { InsufficientFunds, playerPurseIn, recordIn, systemPurseIn } from '../economy/ledger.js';
import { relation } from '../accounts/marks.js';
import { mintUserCode } from '../auth/wallet.js';
import type { ChainAccess } from '../chain/client.js';

/** The owner's placeholders (decision 0049), in whole tokens and hours. */
export const WITHDRAWAL_RULES = {
  holdHours: 72,
  leastPerWithdrawal: 1n,
  mostPerWithdrawal: 100_000n,
  mostPerAccountPerDay: 100_000n,
  mostPerDay: 1_000_000n,
  reviewAbove: 25_000n,
  newAccountHours: 24,
  signatureMinutes: 10,
} as const;

/** Statuses that hold coin against the day's limits: reserved, sent, or done. */
const COUNTED = ['review', 'approved', 'sent', 'finished'];

export type WithdrawalRefusal =
  | 'no_vault'
  | 'withdrawals_paused'
  | 'no_wallet'
  | 'wallet_on_hold'
  | 'too_small'
  | 'over_limit'
  | 'over_daily_limit'
  | 'over_global_limit'
  | 'insufficient_funds'
  | 'no_such_withdrawal'
  | 'expired'
  | 'not_awaiting_signature'
  | 'wallet_changed'
  | 'bad_signature'
  | 'not_in_review'
  | 'already_sent';

export class WithdrawalRefused extends Error {
  constructor(
    readonly code: WithdrawalRefusal,
    readonly until: Date | null = null,
  ) {
    super(code);
  }
}

/** What withdrawals need from the server's configuration. */
export interface WithdrawalSettings {
  readonly origin: string;
  readonly chainId: number;
  readonly vault: Address | null;
  readonly decimals: number;
}

export interface WithdrawalRow {
  readonly id: string;
  readonly account_id: string;
  readonly wallet: string;
  readonly amount: string;
  readonly status: string;
  readonly user_code: string;
  readonly nonce: string;
  readonly expires_at: Date;
  readonly signature: string | null;
  readonly review_reason: string | null;
  readonly tx_hash: string | null;
  readonly tx_nonce: string | null;
  readonly send_attempts: number;
  readonly last_error: string | null;
  readonly last_attempt_at: Date | null;
  readonly release_block: string | null;
  readonly created_at: Date;
  readonly signed_at: Date | null;
  readonly sent_at: Date | null;
  readonly finished_at: Date | null;
  readonly cancelled_at: Date | null;
}

export const COLUMNS = `id, account_id, wallet, amount::text, status, user_code, nonce, expires_at,
                        signature, review_reason, tx_hash, tx_nonce::text, send_attempts,
                        last_error, last_attempt_at, release_block::text, created_at, signed_at,
                        sent_at, finished_at, cancelled_at`;

function wholeTokens(amount: string, decimals: number): string {
  return (BigInt(amount) / 10n ** BigInt(decimals)).toString();
}

/** The typed data the wallet signs for `row`, written by the server, never taken from a client. */
export function typedDataFor(row: WithdrawalRow, settings: WithdrawalSettings) {
  if (settings.vault === null) throw new WithdrawalRefused('no_vault');
  return {
    domain: {
      name: 'The Descent',
      version: '1',
      chainId: settings.chainId,
      verifyingContract: settings.vault,
    },
    types: {
      Withdrawal: [
        { name: 'summary', type: 'string' },
        { name: 'account', type: 'string' },
        { name: 'to', type: 'address' },
        { name: 'amount', type: 'uint256' },
        { name: 'nonce', type: 'bytes32' },
        { name: 'expiry', type: 'uint256' },
      ],
    },
    primaryType: 'Withdrawal' as const,
    message: {
      summary: `Withdraw ${wholeTokens(row.amount, settings.decimals)} tokens to this wallet`,
      account: row.account_id,
      to: getAddress(row.wallet),
      amount: BigInt(row.amount),
      nonce: row.nonce as Hex,
      expiry: BigInt(Math.floor(row.expires_at.getTime() / 1000)),
    },
  };
}

/** The same typed data as a wallet's `eth_signTypedData_v4` takes it: numbers as strings. */
export function typedDataJson(row: WithdrawalRow, settings: WithdrawalSettings) {
  const typed = typedDataFor(row, settings);
  return {
    domain: typed.domain,
    types: {
      EIP712Domain: [
        { name: 'name', type: 'string' },
        { name: 'version', type: 'string' },
        { name: 'chainId', type: 'uint256' },
        { name: 'verifyingContract', type: 'address' },
      ],
      ...typed.types,
    },
    primaryType: typed.primaryType,
    message: {
      ...typed.message,
      amount: typed.message.amount.toString(),
      expiry: typed.message.expiry.toString(),
    },
  };
}

/** Why withdrawals are paused, or null when they are not. */
export async function pausedBecause(db: Database | Transaction): Promise<string | null> {
  const { rows } = await db.query<{ reason: string }>(
    `SELECT reason FROM service_flags WHERE name = 'withdrawals_paused'`,
  );
  return rows[0]?.reason ?? null;
}

/** Pauses every withdrawal, the endpoint and the signer alike, until a person resumes them. */
export async function pauseWithdrawals(db: Database | Transaction, reason: string): Promise<void> {
  await db.query(
    `INSERT INTO service_flags (name, reason) VALUES ('withdrawals_paused', $1)
     ON CONFLICT (name) DO NOTHING`,
    [reason.slice(0, 500)],
  );
}

export async function resumeWithdrawals(db: Database): Promise<void> {
  await db.query(`DELETE FROM service_flags WHERE name = 'withdrawals_paused'`);
}

/** Forgets withdrawals nobody signed in time; nothing was reserved for them. */
async function expireUnsigned(db: Database | Transaction): Promise<void> {
  await db.query(
    `UPDATE withdrawals SET status = 'expired'
      WHERE status = 'awaiting_signature' AND expires_at <= now()`,
  );
}

/** What this account and everyone have reserved today, in base units. */
async function reservedToday(
  db: Database | Transaction,
  accountId: string,
): Promise<{ mine: bigint; everyone: bigint }> {
  const { rows } = await db.query<{ mine: string; everyone: string }>(
    `SELECT coalesce(sum(amount) FILTER (WHERE account_id = $1), 0)::text AS mine,
            coalesce(sum(amount), 0)::text AS everyone
       FROM withdrawals
      WHERE status = ANY($2::text[]) AND signed_at >= date_trunc('day', now(), 'UTC')`,
    [accountId, COUNTED],
  );
  return { mine: BigInt(rows[0]?.mine ?? '0'), everyone: BigInt(rows[0]?.everyone ?? '0') };
}

/** Refuses `amount` (base units) when it would pass a limit for the day. */
async function checkLimits(
  db: Database | Transaction,
  accountId: string,
  amount: bigint,
  unit: bigint,
): Promise<void> {
  const today = await reservedToday(db, accountId);
  if (today.mine + amount > WITHDRAWAL_RULES.mostPerAccountPerDay * unit) {
    throw new WithdrawalRefused('over_daily_limit');
  }
  if (today.everyone + amount > WITHDRAWAL_RULES.mostPerDay * unit) {
    throw new WithdrawalRefused('over_global_limit');
  }
}

/** The account's wallet, and the end of its hold when it is on one. */
async function walletOf(
  db: Database | Transaction,
  accountId: string,
): Promise<{ wallet: string | null; holdUntil: Date | null; createdAt: Date }> {
  const { rows } = await db.query<{
    wallet_address: string | null;
    hold_until: Date | null;
    created_at: Date;
  }>(
    `SELECT wallet_address, created_at,
            CASE WHEN wallet_linked_at > now() - make_interval(hours => $2)
                 THEN wallet_linked_at + make_interval(hours => $2) END AS hold_until
       FROM accounts WHERE id = $1`,
    [accountId, WITHDRAWAL_RULES.holdHours],
  );
  const row = rows[0];
  if (row === undefined) throw new WithdrawalRefused('no_wallet');
  return { wallet: row.wallet_address, holdUntil: row.hold_until, createdAt: row.created_at };
}

/** What the account has withdrawn today, in base units, and the end of its wallet's hold. */
export async function todayFor(
  db: Database,
  accountId: string,
): Promise<{ withdrawnToday: bigint; holdUntil: Date | null }> {
  const today = await reservedToday(db, accountId);
  const { holdUntil } = await walletOf(db, accountId);
  return { withdrawnToday: today.mine, holdUntil };
}

async function balanceIn(db: Database | Transaction, accountId: string): Promise<bigint> {
  const { rows } = await db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE account_id = $1 AND kind = 'player'`,
    [accountId],
  );
  return BigInt(rows[0]?.balance ?? '0');
}

/**
 * Asks for a withdrawal of `tokens` whole tokens to the account's linked wallet. Asked again with
 * the same `idempotencyKey`, it answers the withdrawal it already made.
 */
export async function requestWithdrawal(
  db: Database,
  settings: WithdrawalSettings,
  accountId: string,
  tokens: bigint,
  idempotencyKey: string,
): Promise<WithdrawalRow> {
  if (settings.vault === null) throw new WithdrawalRefused('no_vault');
  const existing = await db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals WHERE account_id = $1 AND idempotency_key = $2`,
    [accountId, idempotencyKey],
  );
  if (existing.rows[0] !== undefined) return existing.rows[0];

  await expireUnsigned(db);
  if ((await pausedBecause(db)) !== null) throw new WithdrawalRefused('withdrawals_paused');
  const { wallet, holdUntil } = await walletOf(db, accountId);
  if (wallet === null) throw new WithdrawalRefused('no_wallet');
  if (holdUntil !== null) throw new WithdrawalRefused('wallet_on_hold', holdUntil);
  if (tokens < WITHDRAWAL_RULES.leastPerWithdrawal) throw new WithdrawalRefused('too_small');
  if (tokens > WITHDRAWAL_RULES.mostPerWithdrawal) throw new WithdrawalRefused('over_limit');

  const unit = 10n ** BigInt(settings.decimals);
  const amount = tokens * unit;
  await checkLimits(db, accountId, amount, unit);
  if ((await balanceIn(db, accountId)) < amount) throw new WithdrawalRefused('insufficient_funds');

  // One withdrawal waits for a signature at a time: asking again replaces the last.
  await db.query(
    `UPDATE withdrawals SET status = 'expired'
      WHERE account_id = $1 AND status = 'awaiting_signature'`,
    [accountId],
  );
  for (let attempt = 0; attempt < 5; attempt += 1) {
    try {
      const { rows } = await db.query<WithdrawalRow>(
        `INSERT INTO withdrawals (account_id, wallet, amount, idempotency_key, user_code, nonce,
                                  expires_at)
         VALUES ($1, $2, $3::numeric, $4, $5, $6, now() + make_interval(mins => $7))
         RETURNING ${COLUMNS}`,
        [
          accountId,
          wallet,
          amount.toString(),
          idempotencyKey,
          mintUserCode(),
          `0x${randomBytes(32).toString('hex')}`,
          WITHDRAWAL_RULES.signatureMinutes,
        ],
      );
      const row = rows[0];
      if (row === undefined) throw new Error('withdrawal insert returned nothing');
      return row;
    } catch (error) {
      const code = (error as { code?: string; constraint?: string }).code;
      const constraint = (error as { constraint?: string }).constraint ?? '';
      if (code === '23505' && constraint.includes('idempotency')) {
        return (
          await db.query<WithdrawalRow>(
            `SELECT ${COLUMNS} FROM withdrawals WHERE account_id = $1 AND idempotency_key = $2`,
            [accountId, idempotencyKey],
          )
        ).rows[0] as WithdrawalRow;
      }
      if (code !== '23505') throw error;
    }
  }
  throw new Error('could not draw a free withdrawal code');
}

async function lockByCode(tx: Transaction, userCode: string): Promise<WithdrawalRow | undefined> {
  const { rows } = await tx.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals WHERE user_code = $1 FOR UPDATE`,
    [userCode],
  );
  return rows[0];
}

/** What the page shows and has signed: the typed data, the amount and the wallet. */
export async function withdrawalChallenge(
  db: Database,
  settings: WithdrawalSettings,
  userCode: string,
) {
  const { rows } = await db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals WHERE user_code = $1`,
    [userCode],
  );
  const row = rows[0];
  if (row === undefined) throw new WithdrawalRefused('no_such_withdrawal');
  if (row.status !== 'awaiting_signature') throw new WithdrawalRefused('not_awaiting_signature');
  if (row.expires_at.getTime() <= Date.now()) throw new WithdrawalRefused('expired');
  return {
    typed_data: typedDataJson(row, settings),
    tokens: wholeTokens(row.amount, settings.decimals),
    wallet: row.wallet,
  };
}

/** Why a person should look at this withdrawal first, or null. */
async function reviewReason(
  tx: Transaction,
  row: WithdrawalRow,
  unit: bigint,
  createdAt: Date,
): Promise<string | null> {
  if (BigInt(row.amount) > WITHDRAWAL_RULES.reviewAbove * unit) return 'large';
  if (Date.now() - createdAt.getTime() < WITHDRAWAL_RULES.newAccountHours * 3_600_000) {
    return 'new_account';
  }
  // Only accounts sharing a mark with this one can be related to it, so only they are asked about.
  const { rows } = await tx.query<{ account_id: string }>(
    `SELECT DISTINCT w.account_id
       FROM withdrawals w
       JOIN account_marks theirs ON theirs.account_id = w.account_id
       JOIN account_marks mine ON mine.account_id = $1
                              AND mine.kind = theirs.kind AND mine.mark = theirs.mark
      WHERE w.account_id <> $1 AND w.signed_at > now() - interval '1 day'
        AND w.status = ANY($2::text[])`,
    [row.account_id, COUNTED],
  );
  for (const other of rows) {
    if ((await relation(tx, row.account_id, other.account_id)) !== null) return 'related_account';
  }
  return null;
}

async function signedByWallet(
  chain: ChainAccess | null,
  typed: ReturnType<typeof typedDataFor>,
  wallet: Address,
  signature: Hex,
): Promise<boolean> {
  try {
    return chain === null
      ? await verifyTypedData({ ...typed, address: wallet, signature })
      : await chain.client.verifyTypedData({ ...typed, address: wallet, signature });
  } catch {
    return false;
  }
}

/**
 * Takes the linked wallet's signature of the withdrawal showing `userCode` and reserves its coin.
 * It answers whether the withdrawal now waits for a person or for the signer.
 */
export async function signWithdrawal(
  db: Database,
  chain: ChainAccess | null,
  settings: WithdrawalSettings,
  userCode: string,
  signature: string,
): Promise<{ status: 'review' | 'approved'; reviewReason: string | null }> {
  const unit = 10n ** BigInt(settings.decimals);
  // The signature is checked before any lock is taken: a smart wallet's is asked of the chain,
  // and nobody else's withdrawal should wait on that. What it covers never changes once asked for.
  const { rows: found } = await db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals WHERE user_code = $1`,
    [userCode],
  );
  const asked = found[0];
  if (asked === undefined) throw new WithdrawalRefused('no_such_withdrawal');
  if (asked.status !== 'awaiting_signature') throw new WithdrawalRefused('not_awaiting_signature');
  if (asked.expires_at.getTime() <= Date.now()) throw new WithdrawalRefused('expired');
  const typed = typedDataFor(asked, settings);
  if (!(await signedByWallet(chain, typed, getAddress(asked.wallet), signature as Hex))) {
    throw new WithdrawalRefused('bad_signature');
  }

  return inTransaction(db, async (tx) => {
    // One reservation at a time, so two signed at once cannot pass a day's limit between them.
    await tx.query(`SELECT pg_advisory_xact_lock(hashtext('withdrawals-reserve'))`);
    const row = await lockByCode(tx, userCode);
    if (row === undefined || row.id !== asked.id) throw new WithdrawalRefused('no_such_withdrawal');
    if (row.status !== 'awaiting_signature') throw new WithdrawalRefused('not_awaiting_signature');
    if (row.expires_at.getTime() <= Date.now()) throw new WithdrawalRefused('expired');

    const account = await walletOf(tx, row.account_id);
    if (account.wallet !== row.wallet) throw new WithdrawalRefused('wallet_changed');
    if (account.holdUntil !== null)
      throw new WithdrawalRefused('wallet_on_hold', account.holdUntil);
    if ((await pausedBecause(tx)) !== null) throw new WithdrawalRefused('withdrawals_paused');
    await checkLimits(tx, row.account_id, BigInt(row.amount), unit);

    try {
      await recordIn(tx, {
        from: { purseId: await playerPurseIn(tx, row.account_id) },
        to: { purseId: await systemPurseIn(tx, 'outbound') },
        amount: row.amount,
        reason: 'withdrawal_reserved',
        idempotencyKey: `withdrawal:${row.id}:reserved`,
        detail: { withdrawal: row.id, to: row.wallet },
      });
    } catch (error) {
      if (error instanceof InsufficientFunds) throw new WithdrawalRefused('insufficient_funds');
      throw error;
    }
    const reason = await reviewReason(tx, row, unit, account.createdAt);
    const status = reason === null ? 'approved' : 'review';
    await tx.query(
      `UPDATE withdrawals
          SET status = $2, signature = $3, review_reason = $4, signed_at = now()
        WHERE id = $1`,
      [row.id, status, signature.toLowerCase(), reason],
    );
    return { status, reviewReason: reason };
  });
}

/** The account's withdrawals, newest first. */
export async function withdrawalsOf(db: Database, accountId: string): Promise<WithdrawalRow[]> {
  await expireUnsigned(db);
  const { rows } = await db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals WHERE account_id = $1
      ORDER BY created_at DESC LIMIT 50`,
    [accountId],
  );
  return rows;
}

/** One of the account's withdrawals, or null. Nobody sees another account's. */
export async function withdrawalOf(
  db: Database,
  accountId: string,
  id: string,
): Promise<WithdrawalRow | null> {
  await expireUnsigned(db);
  const { rows } = await db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals WHERE id = $1 AND account_id = $2`,
    [id, accountId],
  );
  return rows[0] ?? null;
}

/** A person approves a withdrawal that waited for review. */
export async function approveReview(db: Database, id: string): Promise<void> {
  const { rowCount } = await db.query(
    `UPDATE withdrawals SET status = 'approved' WHERE id = $1 AND status = 'review'`,
    [id],
  );
  if ((rowCount ?? 0) === 0) throw new WithdrawalRefused('not_in_review');
}

/**
 * Cancels a reserved withdrawal with no release that could still be paid, returning its coin: one
 * in review that a person turned down, or an approved one the signer has not sent, or whose
 * release the signer proved can never be paid. One with a release out cannot be cancelled: the
 * signer gives a release up only once its nonce is final and the vault says it was not paid.
 */
export async function cancelWithdrawal(db: Database, id: string, why: string): Promise<void> {
  await inTransaction(db, async (tx) => {
    const { rows } = await tx.query<WithdrawalRow>(
      `SELECT ${COLUMNS} FROM withdrawals WHERE id = $1 FOR UPDATE`,
      [id],
    );
    const row = rows[0];
    if (row === undefined) throw new WithdrawalRefused('no_such_withdrawal');
    if (row.tx_hash !== null || !['review', 'approved'].includes(row.status)) {
      throw new WithdrawalRefused('already_sent');
    }
    await recordIn(tx, {
      from: { purseId: await systemPurseIn(tx, 'outbound') },
      to: { purseId: await playerPurseIn(tx, row.account_id) },
      amount: row.amount,
      reason: 'withdrawal_returned',
      idempotencyKey: `withdrawal:${row.id}:returned`,
      detail: { withdrawal: row.id, why },
    });
    await tx.query(
      `UPDATE withdrawals SET status = 'cancelled', cancelled_at = now(), last_error = $2
        WHERE id = $1`,
      [row.id, why.slice(0, 500)],
    );
  });
}

/**
 * What the game is told about a withdrawal: never why a person is looking at it, since that would
 * say what ties accounts together (decision 0044). The code and the page to sign on are given
 * only while it waits for a signature.
 */
export function publicWithdrawal(
  row: WithdrawalRow,
  links: { readonly origin: string; readonly explorerUrl: string | null },
) {
  const waiting = row.status === 'awaiting_signature';
  return {
    id: row.id,
    status: row.status,
    wallet: row.wallet,
    // Base units as a decimal string, never a JSON number.
    amount: row.amount,
    user_code: waiting ? row.user_code : null,
    verification_uri_complete: waiting ? `${links.origin}/withdraw?code=${row.user_code}` : null,
    expires_at: waiting ? row.expires_at.toISOString() : null,
    tx_hash: row.tx_hash,
    explorer_url:
      links.explorerUrl === null || row.tx_hash === null
        ? null
        : `${links.explorerUrl}/tx/${row.tx_hash}`,
    created_at: row.created_at.toISOString(),
    finished_at: row.finished_at?.toISOString() ?? null,
  };
}
