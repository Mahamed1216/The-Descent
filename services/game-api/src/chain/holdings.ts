/**
 * Keeping a wallet's observed holding fresh enough to count (decisions 0014 and 0047).
 *
 * The entry rule trusts an observation for `HOLDING_FRESHNESS_SECONDS`. Phase 10's indexer
 * (milestone 10d) will refresh holdings on every transfer; until it runs, a holding is read when a
 * wallet signs in and again when a run starts and the last reading has gone stale. Without the
 * second read, a testnet player would be turned away ten minutes after signing in.
 */

import { getAddress } from 'viem';
import type { Database } from '../db.js';
import { HOLDING_FRESHNESS_SECONDS, recordHolding } from '../economy/entry.js';
import { ASSET } from '../economy/ledger.js';
import { holdingOf, type ChainAccess } from './client.js';

/** Read again a minute before the entry rule would stop trusting the last reading. */
const REFRESH_MARGIN_SECONDS = 60;

/**
 * Reads `wallet`'s holding from the chain and records it. Whether there was anything to read: with
 * no chain or no token there is not, and the last recorded holding stands.
 */
export async function observeHolding(
  db: Database,
  chain: ChainAccess | null,
  wallet: string,
): Promise<boolean> {
  const held = await holdingOf(chain, getAddress(wallet));
  if (held === null) return false;
  await recordHolding(db, wallet, held.toString(), 'chain');
  return true;
}

/**
 * Reads the account's wallet holding again if the last reading is missing or about to go stale.
 * An account with no wallet, or a server with no chain, has nothing to refresh. A chain that does
 * not answer leaves the old reading, and the entry rule decides on that.
 */
export async function refreshHolding(
  db: Database,
  chain: ChainAccess | null,
  accountId: string,
): Promise<void> {
  if (chain === null || chain.token === null) return;
  const { rows } = await db.query<{ wallet_address: string | null; age: number | null }>(
    `SELECT a.wallet_address,
            EXTRACT(EPOCH FROM (now() - h.observed_at))::int AS age
       FROM accounts a
       LEFT JOIN wallet_holdings h ON h.wallet_address = a.wallet_address AND h.asset = $2
      WHERE a.id = $1`,
    [accountId, ASSET],
  );
  const row = rows[0];
  if (row?.wallet_address === undefined || row.wallet_address === null) return;
  if (row.age !== null && row.age < HOLDING_FRESHNESS_SECONDS - REFRESH_MARGIN_SECONDS) return;
  try {
    await observeHolding(db, chain, row.wallet_address);
  } catch {
    // The chain did not answer. The old reading, or none, is what the entry rule judges.
  }
}
