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

  const close = async (signal: string): Promise<void> => {
    app.log.info({ signal }, 'shutting down');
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
