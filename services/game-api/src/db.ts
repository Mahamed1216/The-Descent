/**
 * The PostgreSQL connection pool, and the one helper worth having.
 *
 * Sized for the scale target rather than left at the default. At around a
 * thousand concurrent players the API runs as a few stateless instances behind
 * a load balancer, and each one holding a large pool is how a database runs out
 * of connections while every instance reports itself healthy.
 */

import pg from 'pg';
import type { Config } from './config.js';

const { Pool } = pg;

/** Money is counted in whole units and there is never a fraction of one, so
 *  bigint columns come back as numbers rather than strings. Node handles
 *  integers exactly up to 2^53, which no balance in this game will reach. */
pg.types.setTypeParser(pg.types.builtins.INT8, (value: string) => Number.parseInt(value, 10));

export type Database = pg.Pool;
export type Transaction = pg.PoolClient;

export function createPool(config: Pick<Config, 'databaseUrl'>): Database {
  return new Pool({
    connectionString: config.databaseUrl,
    max: Number(process.env['DATABASE_POOL_MAX'] ?? 10),
    idleTimeoutMillis: 30_000,
    connectionTimeoutMillis: 5_000,
    // A query that has not finished in ten seconds is not going to, and holding
    // the connection open makes one slow query into an outage.
    statement_timeout: 10_000,
  });
}

/**
 * Runs `work` inside a transaction, committing on success and rolling back on
 * any throw.
 *
 * Every write that touches currency or ownership goes through this. The rule it
 * exists to keep is that a balance and the ledger entry explaining it are
 * written together or not at all.
 */
export async function inTransaction<T>(
  db: Database,
  work: (tx: Transaction) => Promise<T>,
): Promise<T> {
  const client = await db.connect();
  try {
    await client.query('BEGIN');
    const result = await work(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}
