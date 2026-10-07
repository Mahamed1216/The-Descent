/**
 * Who is allowed to play.
 *
 * The owner's rule: connect a wallet, hold at least 50,000 tokens in it. The
 * holding is never taken and never moves - it is a condition, not a payment.
 * What a player spends in game comes from a separate deposit, so no re-roll
 * ever puts a wallet prompt in front of somebody mid-dungeon.
 *
 * **Checked when a session is issued, and not again.** That is the owner's
 * call, and its consequence is worth being plain about: a player can hold the
 * minimum, sign in, sell everything, and keep playing until the session ends.
 * `recheckSeconds` exists so that becomes a configuration change rather than a
 * rewrite; it is off by default because off is what was asked for.
 *
 * Nothing here reads a chain. It reads `wallet_holdings`, which Phase 10 fills
 * from an indexer and which a test fills directly. The rule is therefore
 * testable now, exactly as it will behave later.
 */

import type { Database } from '../db.js';
import { ASSET } from './ledger.js';

/** Whole tokens a wallet must hold. The owner set 5,000 (decision 0014), then raised it to 50,000 (decision 0038). */
export const ENTRY_MINIMUM_TOKENS = 50_000n;

/**
 * How old an observed holding may be and still count.
 *
 * A balance nobody has looked at in a long time is not a fact about now. With
 * login-only checking this is the only thing standing between the rule and a
 * holding that was true last week, so it is deliberately short.
 */
export const HOLDING_FRESHNESS_SECONDS = 600;

export type Refusal = 'no_wallet' | 'holding_too_small' | 'holding_stale';

export interface Entitlement {
  readonly allowed: boolean;
  readonly reason?: Refusal;
  /** Base units the wallet was last seen to hold. '0' when never observed. */
  readonly held: string;
  /** Base units required. */
  readonly required: string;
}

export interface EntryPolicy {
  readonly minimumTokens: bigint;
  readonly freshnessSeconds: number;
  /** Development and CI accounts have no wallet. Phase 10 makes a wallet the
   *  only way to obtain an account at all, at which point this turns off. */
  readonly allowAccountsWithoutWallet: boolean;
}

export const DEFAULT_POLICY: EntryPolicy = {
  minimumTokens: ENTRY_MINIMUM_TOKENS,
  freshnessSeconds: HOLDING_FRESHNESS_SECONDS,
  allowAccountsWithoutWallet: true,
};

/** The minimum, in base units, for an asset with `decimals` decimal places. */
export function minimumInBaseUnits(minimumTokens: bigint, decimals: number): string {
  return String(minimumTokens * 10n ** BigInt(decimals));
}

/**
 * Whether this account may start playing.
 *
 * Returns an answer rather than throwing, because being turned away for holding
 * too little is a normal outcome that the client has to explain to somebody.
 */
export async function mayPlay(
  db: Database,
  accountId: string,
  policy: EntryPolicy = DEFAULT_POLICY,
  asset = ASSET,
): Promise<Entitlement> {
  const { rows } = await db.query<{
    wallet_address: string | null;
    decimals: number;
    balance: string | null;
    age_seconds: number | null;
  }>(
    `SELECT a.wallet_address,
            s.decimals,
            h.balance::text                                   AS balance,
            EXTRACT(EPOCH FROM (now() - h.observed_at))::int   AS age_seconds
       FROM accounts a
       CROSS JOIN assets s
       LEFT JOIN wallet_holdings h
              ON h.wallet_address = a.wallet_address AND h.asset = s.code
      WHERE a.id = $1 AND s.code = $2`,
    [accountId, asset],
  );

  const row = rows[0];
  if (row === undefined) throw new Error(`no such account ${accountId}`);

  const required = minimumInBaseUnits(policy.minimumTokens, row.decimals);

  if (row.wallet_address === null) {
    return policy.allowAccountsWithoutWallet
      ? { allowed: true, held: '0', required }
      : { allowed: false, reason: 'no_wallet', held: '0', required };
  }

  if (row.balance === null) {
    // A wallet connected but never observed. Refused as too small rather than
    // as a separate case: from the player's side it is the same instruction,
    // which is to put tokens in the wallet and try again.
    return { allowed: false, reason: 'holding_too_small', held: '0', required };
  }

  if (row.age_seconds !== null && row.age_seconds > policy.freshnessSeconds) {
    return { allowed: false, reason: 'holding_stale', held: row.balance, required };
  }

  const allowed = BigInt(row.balance) >= BigInt(required);
  return allowed
    ? { allowed, held: row.balance, required }
    : { allowed, reason: 'holding_too_small', held: row.balance, required };
}

/**
 * Records what a wallet holds.
 *
 * Phase 10's indexer calls this with `source: 'chain'` after the confirmations
 * the token document requires. Nothing in the API lets a player call it: a
 * balance a client could report is not a balance worth checking.
 */
export async function recordHolding(
  db: Database,
  walletAddress: string,
  balance: string,
  source: 'chain' | 'recorded',
  asset = ASSET,
): Promise<void> {
  await db.query(
    `INSERT INTO wallet_holdings (wallet_address, asset, balance, source, observed_at)
     VALUES ($1, $2, $3::numeric, $4, now())
     ON CONFLICT (wallet_address, asset)
     DO UPDATE SET balance = EXCLUDED.balance,
                   source = EXCLUDED.source,
                   observed_at = EXCLUDED.observed_at`,
    [walletAddress.toLowerCase(), asset, balance, source],
  );
}

/**
 * Links a wallet to an account. One wallet, one account, enforced by the schema. Withdrawals wait
 * 72 hours after a link (decision 0049).
 */
export async function linkWallet(
  db: Database,
  accountId: string,
  walletAddress: string,
): Promise<void> {
  await db.query(
    `UPDATE accounts
        SET wallet_linked_at = CASE WHEN wallet_address IS DISTINCT FROM $1
                               THEN now() ELSE wallet_linked_at END,
            wallet_address = $1
      WHERE id = $2`,
    [walletAddress.toLowerCase(), accountId],
  );
}
