/**
 * The entry point: load config, connect, migrate, listen, and shut down
 * cleanly when asked.
 *
 * Migrations run at boot rather than as a separate deploy step. With one
 * schema and a forward-only migration list that is the simplest thing that
 * cannot drift, and the advisory lock in `migrate.ts` means several instances
 * starting together is not a race.
 */

import { loadConfig } from './config.js';
import { createPool } from './db.js';
import { createRedis } from './redis.js';
import { migrate } from './migrate.js';
import { buildServer } from './server.js';
import { assetDecimals } from './economy/ledger.js';
import { settleEnded } from './market/market.js';
import { forgetOldMarks } from './accounts/marks.js';
import { forgetOldReports } from './chat/chat.js';
import { forgetOldTelemetry } from './telemetry/telemetry.js';
import { endExpiredSuspensions } from './beta/beta.js';

/** How often auctions whose time is up are settled when nobody has looked at them. */
const SETTLE_EVERY_MS = 60_000;
/** How often marks not seen for 180 days are forgotten (decision 0044). */
const FORGET_EVERY_MS = 60 * 60_000;

async function main(): Promise<void> {
  // Node reads this itself; no dotenv dependency needed. A missing file is not
  // an error, because in a real deployment the environment is already set.
  try {
    process.loadEnvFile('.env');
  } catch {
    /* not every environment has one */
  }

  const config = loadConfig();
  const db = createPool(config);
  const cache = createRedis(config);

  const applied = await migrate(db);
  const pending = applied.filter((m) => !m.alreadyApplied);

  const app = await buildServer({ config, db, cache });
  for (const migration of pending) app.log.info({ migration: migration.name }, 'migration applied');

  // The Night Market settles a listing when anyone looks at it after its end; this settles
  // the rest, so a seller is paid and a winner's item waits for them even if nobody looks.
  const decimals = await assetDecimals(db);
  const sweep = setInterval(() => {
    settleEnded(db, decimals).catch((error: unknown) =>
      app.log.error({ err: error }, 'settling ended listings failed'),
    );
  }, SETTLE_EVERY_MS);
  // What ties accounts to one player is kept for 180 days after it was last seen, and no longer;
  // a chat report, thirty days (decision 0057); telemetry, ninety (decision 0063).
  const forget = setInterval(() => {
    forgetOldMarks(db).catch((error: unknown) =>
      app.log.error({ err: error }, 'forgetting old account marks failed'),
    );
    forgetOldReports(db).catch((error: unknown) =>
      app.log.error({ err: error }, 'forgetting old chat reports failed'),
    );
    // Telemetry and crash reports, after the owner's ninety days (decision 0063).
    forgetOldTelemetry(db, config.telemetryKeepDays).catch((error: unknown) =>
      app.log.error({ err: error }, 'forgetting old telemetry failed'),
    );
    // A suspension with an end is over once it has passed (decision 0064).
    endExpiredSuspensions(db).catch((error: unknown) =>
      app.log.error({ err: error }, 'ending expired suspensions failed'),
    );
  }, FORGET_EVERY_MS);

  const close = async (signal: string): Promise<void> => {
    app.log.info({ signal }, 'shutting down');
    clearInterval(sweep);
    clearInterval(forget);
    // Stop accepting first, then let the connections go. The other order drops
    // requests that were already in flight.
    await app.close();
    await db.end();
    cache.disconnect();
    process.exit(0);
  };
  process.on('SIGTERM', () => void close('SIGTERM'));
  process.on('SIGINT', () => void close('SIGINT'));

  await app.listen({ port: config.port, host: config.host });
}

main().catch((error: unknown) => {
  process.stderr.write(`game-api failed to start: ${String(error)}\n`);
  process.exit(1);
});
