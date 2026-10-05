/**
 * Collecting a finished contract at the board.
 *
 * Routine contracts pay gold. Hard ones pay the token from the treasury, the only way the
 * token enters play, so they are held to two daily caps: one per account and one for every
 * account together. Both are summed from today's 'contract' entries in the ledger while the
 * treasury purse is locked, so two collections at once cannot both slip under a cap.
 *
 * **The caps are the owner's:** 9,999 a day for one account (decision 0038) and 250,000 a day
 * for every account together (decision 0042), on testnet and locally. With the total set to
 * nought no contract pays the token: hard contracts can still be finished, and wait at the
 * board, collectable once a total is set and inside the grace period. See `config.ts`.
 */

import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';
import { changeGold } from '../economy/gold.js';
import { InsufficientFunds, recordIn, ASSET } from '../economy/ledger.js';
import type { ContractBook, Reward } from './book.js';
import { cadenceOfPeriod, endOfPeriod } from './board.js';

/** Whole tokens a day. Null means not set, and no token is paid. */
export interface TokenCaps {
  readonly perAccount: string | null;
  readonly total: string | null;
}

export type ContractRefusal =
  | 'not_found'
  | 'not_complete'
  | 'expired'
  | 'unfunded'
  | 'account_cap'
  | 'treasury_cap'
  | 'treasury_empty';

export class ContractRefused extends Error {
  constructor(readonly refusal: ContractRefusal) {
    super(refusal);
    this.name = 'ContractRefused';
  }
}

export interface Collected {
  readonly contract: string;
  readonly period: string;
  readonly reward: Reward;
  /** True when it had already been collected, and this changed nothing. */
  readonly duplicate: boolean;
}

/** What today's caps still allow, in whole tokens. Null when no cap is set. */
export interface Allowance {
  readonly funded: boolean;
  readonly accountLeft: string | null;
  readonly totalLeft: string | null;
}

const DAY_MS = 24 * 60 * 60 * 1000;

/** `whole` tokens in base units. */
export function baseUnits(whole: string, decimals: number): bigint {
  return BigInt(whole) * 10n ** BigInt(decimals);
}

export async function collect(
  db: Database,
  book: ContractBook,
  caps: TokenCaps,
  decimals: number,
  accountId: string,
  contractId: string,
  period: string,
  now: Date = new Date(),
): Promise<Collected> {
  const contract = book.contracts.get(contractId);
  const end = endOfPeriod(period);
  if (contract === undefined || end === null || cadenceOfPeriod(period) !== contract.cadence) {
    throw new ContractRefused('not_found');
  }
  return inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{ completed: boolean; collected: boolean }>(
      `SELECT completed_at IS NOT NULL AS completed, collected_at IS NOT NULL AS collected
         FROM contract_progress
        WHERE account_id = $1 AND contract = $2 AND period = $3 FOR UPDATE`,
      [accountId, contractId, period],
    );
    const row = rows[0];
    const answer = { contract: contractId, period, reward: contract.reward };
    if (row?.collected === true) return { ...answer, duplicate: true };
    if (row === undefined || !row.completed) throw new ContractRefused('not_complete');
    if (now.getTime() > end.getTime() + book.graceDays * DAY_MS) {
      throw new ContractRefused('expired');
    }

    const key = `contract:${accountId}:${contractId}:${period}`;
    const detail = { contract: contractId, period };
    if ('gold' in contract.reward) {
      await changeGold(tx, accountId, contract.reward.gold, 'contract', key, detail);
    } else {
      await payToken(tx, caps, decimals, accountId, contract.reward.token, key, detail);
    }
    await tx.query(
      `UPDATE contract_progress SET collected_at = now(), updated_at = now()
        WHERE account_id = $1 AND contract = $2 AND period = $3`,
      [accountId, contractId, period],
    );
    return { ...answer, duplicate: false };
  });
}

/** What today's caps still allow this account. */
export async function allowanceFor(
  db: Database,
  caps: TokenCaps,
  decimals: number,
  accountId: string,
): Promise<Allowance> {
  if (caps.perAccount === null || caps.total === null) {
    return { funded: false, accountLeft: null, totalLeft: null };
  }
  const client = await db.connect();
  try {
    const paid = await paidToday(client, accountId);
    const unit = 10n ** BigInt(decimals);
    const left = (cap: string, spent: bigint): string => {
      const remaining = baseUnits(cap, decimals) - spent;
      return (remaining > 0n ? remaining / unit : 0n).toString();
    };
    return {
      funded: true,
      accountLeft: left(caps.perAccount, paid.mine),
      totalLeft: left(caps.total, paid.total),
    };
  } finally {
    client.release();
  }
}

async function payToken(
  tx: Transaction,
  caps: TokenCaps,
  decimals: number,
  accountId: string,
  whole: string,
  key: string,
  detail: Record<string, unknown>,
): Promise<void> {
  if (caps.perAccount === null || caps.total === null) throw new ContractRefused('unfunded');
  const amount = baseUnits(whole, decimals);
  const treasury = await treasuryPurse(tx);
  // Locked before the caps are summed: every token payout passes through this row, so two
  // collections cannot both read the same total and both pay.
  await tx.query(`SELECT id FROM purses WHERE id = $1 FOR UPDATE`, [treasury]);
  const paid = await paidToday(tx, accountId);
  if (paid.total + amount > baseUnits(caps.total, decimals)) {
    throw new ContractRefused('treasury_cap');
  }
  if (paid.mine + amount > baseUnits(caps.perAccount, decimals)) {
    throw new ContractRefused('account_cap');
  }
  try {
    await recordIn(tx, {
      from: { purseId: treasury },
      to: { purseId: await playerPurse(tx, accountId) },
      amount: amount.toString(),
      reason: 'contract',
      idempotencyKey: key,
      detail,
    });
  } catch (error) {
    if (error instanceof InsufficientFunds) throw new ContractRefused('treasury_empty');
    throw error;
  }
}

/** Contract payouts since midnight UTC, by the database's clock, which wrote them. */
async function paidToday(
  tx: Transaction,
  accountId: string,
): Promise<{ total: bigint; mine: bigint }> {
  const { rows } = await tx.query<{ total: string; mine: string }>(
    `SELECT COALESCE(SUM(e.amount), 0)::text AS total,
            COALESCE(SUM(e.amount) FILTER (WHERE p.account_id = $1), 0)::text AS mine
       FROM ledger_entries e
       LEFT JOIN purses p ON p.id = e.destination_purse
      WHERE e.reason = 'contract' AND e.asset = $2
        AND e.created_at >= (date_trunc('day', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC')`,
    [accountId, ASSET],
  );
  return { total: BigInt(rows[0]?.total ?? '0'), mine: BigInt(rows[0]?.mine ?? '0') };
}

async function treasuryPurse(tx: Transaction): Promise<string> {
  const { rows } = await tx.query<{ id: string }>(
    `SELECT id FROM purses WHERE asset = $1 AND kind = 'treasury' AND account_id IS NULL`,
    [ASSET],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('no treasury purse');
  return id;
}

/** The player's purse, opened on first use as `purseFor` does. */
async function playerPurse(tx: Transaction, accountId: string): Promise<string> {
  await tx.query(
    `INSERT INTO purses (asset, kind, account_id) VALUES ($1, 'player', $2) ON CONFLICT DO NOTHING`,
    [ASSET, accountId],
  );
  const { rows } = await tx.query<{ id: string }>(
    `SELECT id FROM purses WHERE asset = $1 AND account_id = $2`,
    [ASSET, accountId],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('could not open a purse');
  return id;
}
