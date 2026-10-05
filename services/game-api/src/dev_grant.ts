/**
 * Gives an account on a local development server the holding the entry rule asks for, so the
 * game can be played online against a database with no chain behind it.
 *
 *     npm run dev:grant -- <account id>
 *
 * The holding is written with `source: 'recorded'`, exactly as the test suite records one, and
 * the entry rule itself is untouched: the account passes because it holds enough, not because
 * the rule was switched off. Refuses to run unless `DESCENT_ENV` is `local`, so it can never be
 * pointed at a testnet or anything with real value behind it.
 *
 * It also moves some coin from the treasury into the account's purse, once, so the crucible and
 * the other spends can be played locally (decision 0039).
 */

import { loadConfig } from './config.js';
import { createPool } from './db.js';
import { linkWallet, recordHolding } from './economy/entry.js';
import { purseFor, record, systemPurse } from './economy/ledger.js';

const ONE = 10n ** 18n;
const GRANTED = 100_000n * ONE;
/** Coin to spend at the crucible and on repairs, moved from the treasury once per account. */
const SPENDING = 20_000n * ONE;

async function main(): Promise<void> {
  const config = loadConfig();
  if (config.environment !== 'local') {
    throw new Error(
      `dev:grant only runs against a local server, and this one is ${config.environment}`,
    );
  }
  const accountId = process.argv[2];
  if (accountId === undefined || !/^[0-9a-f-]{36}$/i.test(accountId)) {
    throw new Error('usage: npm run dev:grant -- <account id>');
  }
  const db = createPool(config);
  try {
    const wallet = `0x${accountId.replace(/-/g, '').padEnd(40, '0')}`.toLowerCase();
    await linkWallet(db, accountId, wallet);
    await recordHolding(db, wallet, GRANTED.toString(), 'recorded');
    // Keyed by the account, so running this twice moves the coin once.
    await record(db, {
      from: { purseId: await systemPurse(db, 'treasury') },
      to: { purseId: await purseFor(db, accountId) },
      amount: SPENDING.toString(),
      reason: 'dev_grant',
      idempotencyKey: `dev_grant:${accountId}`,
      detail: { note: 'local play only' },
    });
    console.log(
      `account ${accountId} now holds the entry amount and has coin to spend, for local play`,
    );
  } finally {
    await db.end();
  }
}

main().catch((error: unknown) => {
  console.error(String(error));
  process.exit(1);
});
