/**
 * The migration runner.
 *
 * Plain SQL files applied in filename order and recorded once each. No ORM and
 * no migration framework, deliberately: the security properties of this schema
 * are database properties - unique constraints on idempotency keys, and a
 * ledger the application role is not granted permission to update or delete -
 * and a tool that generates the schema from model classes hides exactly the
 * lines that are doing that work.
 *
 * Forward only. There are no down migrations, because rolling a schema
 * backwards over a table of what players own is not a thing anyone should be
 * one command away from.
 */

import { readdir, readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { Pool, PoolClient } from 'pg';

/** Postgres advisory lock id, so two instances booting together cannot both
 *  apply the same migration. Any constant will do; this one is arbitrary. */
const MIGRATION_LOCK = 8_273_419_001;

const MIGRATIONS_DIR = join(dirname(fileURLToPath(import.meta.url)), '..', 'migrations');

export interface AppliedMigration {
  readonly name: string;
  readonly alreadyApplied: boolean;
}

async function ensureBookkeeping(client: PoolClient): Promise<void> {
  await client.query(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
        name        text PRIMARY KEY,
        checksum    text NOT NULL,
        applied_at  timestamptz NOT NULL DEFAULT now()
    )
  `);
}

async function readMigrations(): Promise<{ name: string; sql: string }[]> {
  const names = (await readdir(MIGRATIONS_DIR)).filter((n) => n.endsWith('.sql')).sort();
  const files = [];
  for (const name of names) {
    files.push({ name, sql: await readFile(join(MIGRATIONS_DIR, name), 'utf8') });
  }
  return files;
}

function checksumOf(sql: string): string {
  // Line endings are normalised first. This repo is developed on Windows and
  // run on Linux, and a checksum that changed with the checkout would report
  // every migration as edited.
  return createHash('sha256').update(sql.replace(/\r\n/g, '\n')).digest('hex');
}

/**
 * Applies every migration that has not run yet.
 *
 * An already-applied migration whose file has since been edited stops the
 * process. The database and the repository disagreeing about what the schema is
 * is not something to warn about and continue past.
 */
export async function migrate(pool: Pool): Promise<AppliedMigration[]> {
  const client = await pool.connect();
  const results: AppliedMigration[] = [];
  try {
    await client.query('SELECT pg_advisory_lock($1)', [MIGRATION_LOCK]);
    await ensureBookkeeping(client);

    const applied = new Map<string, string>();
    const { rows } = await client.query<{ name: string; checksum: string }>(
      'SELECT name, checksum FROM schema_migrations',
    );
    for (const row of rows) applied.set(row.name, row.checksum);

    for (const file of await readMigrations()) {
      const checksum = checksumOf(file.sql);
      const previous = applied.get(file.name);

      if (previous !== undefined) {
        if (previous !== checksum) {
          throw new Error(
            `Migration ${file.name} has been edited since it was applied. ` +
              'Add a new migration instead: the database and the repository must not disagree.',
          );
        }
        results.push({ name: file.name, alreadyApplied: true });
        continue;
      }

      // One transaction per migration, so a failure leaves the schema at the
      // last whole step rather than half way through one.
      await client.query('BEGIN');
      try {
        await client.query(file.sql);
        await client.query('INSERT INTO schema_migrations (name, checksum) VALUES ($1, $2)', [
          file.name,
          checksum,
        ]);
        await client.query('COMMIT');
      } catch (error) {
        await client.query('ROLLBACK');
        throw error;
      }
      results.push({ name: file.name, alreadyApplied: false });
    }
    return results;
  } finally {
    await client.query('SELECT pg_advisory_unlock($1)', [MIGRATION_LOCK]);
    client.release();
  }
}

// Run directly: `npm run migrate`.
if (
  process.argv[1] !== undefined &&
  import.meta.url.endsWith(process.argv[1].replace(/\\/g, '/'))
) {
  const { loadConfig } = await import('./config.js');
  const { createPool } = await import('./db.js');
  const config = loadConfig();
  const pool = createPool(config);
  try {
    for (const result of await migrate(pool)) {
      process.stdout.write(
        `${result.alreadyApplied ? 'already applied' : 'applied'}  ${result.name}\n`,
      );
    }
  } finally {
    await pool.end();
  }
}
