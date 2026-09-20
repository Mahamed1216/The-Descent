/**
 * The shared test rig: a real server, a real database, a real Redis.
 *
 * No fakes and no mocking library, matching the Godot side of the repo, which
 * has none either. It matters more here: half of what makes this service
 * trustworthy is enforced by PostgreSQL - unique constraints, foreign keys, and
 * from 9c a ledger the application role cannot update - and a fake database
 * would wave every one of those through.
 *
 * Start the dependencies with `docker compose up -d` before running the suite.
 */

import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { FastifyInstance } from 'fastify';
import type { Config } from '../src/config.js';
import { createPool, type Database } from '../src/db.js';
import { createRedis, type Cache } from '../src/redis.js';
import { migrate } from '../src/migrate.js';
import { buildServer } from '../src/server.js';

const DEFAULT_DATABASE = 'postgres://descent:descent_local_only@127.0.0.1:55432/descent';
const DEFAULT_REDIS = 'redis://127.0.0.1:56379';

export function testConfig(overrides: Partial<Config> = {}): Config {
  return {
    environment: 'test',
    port: 0,
    host: '127.0.0.1',
    databaseUrl: process.env['TEST_DATABASE_URL'] ?? DEFAULT_DATABASE,
    redisUrl: process.env['TEST_REDIS_URL'] ?? DEFAULT_REDIS,
    accessTokenSeconds: 900,
    refreshTokenDays: 90,
    // Quiet by default. A failing test is easier to read without a request log
    // under it; set LOG_LEVEL to turn it back on while debugging one.
    logLevel: process.env['LOG_LEVEL'] ?? 'silent',
    ...overrides,
  };
}

export interface Harness {
  readonly app: FastifyInstance;
  readonly db: Database;
  readonly cache: Cache;
  readonly config: Config;
  close(): Promise<void>;
}

export interface HarnessOptions {
  readonly config?: Partial<Config>;
  /**
   * Routes to mount before the server boots.
   *
   * Fastify will not accept a route after `ready()`, so a suite that needs a
   * stand-in endpoint has to hand it over here rather than bolting it on
   * afterwards.
   */
  readonly routes?: (app: FastifyInstance, harness: Omit<Harness, 'app' | 'close'>) => void;
}

/** Everything wired together, migrated, and empty. */
export async function startHarness(options: HarnessOptions = {}): Promise<Harness> {
  const config = testConfig(options.config ?? {});
  const db = createPool(config);
  const cache = createRedis(config);

  try {
    await migrate(db);
  } catch (error) {
    throw new Error(
      `Could not reach the test database at ${config.databaseUrl}. ` +
        'Run `docker compose up -d` in services/game-api first. ' +
        `Original error: ${String(error)}`,
    );
  }

  await truncateAll(db);
  await cache.flushdb();

  const app = await buildServer({ config, db, cache });
  options.routes?.(app, { db, cache, config });
  await app.ready();

  return {
    app,
    db,
    cache,
    config,
    async close() {
      await app.close();
      await db.end();
      cache.disconnect();
    },
  };
}

/** The seed every test starts from, replayed rather than reimplemented. */
const GENESIS = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  'migrations',
  '0003_genesis_allocation.sql',
);

/**
 * Puts the database back to the state a fresh deployment starts in.
 *
 * Empties every table the migrations created, then replays the genesis file, so
 * each test begins with the asset, the system purses and the treasury
 * allocation exactly as a first boot would leave them - and with no trace of
 * whatever the last test did. The genesis file is replayed rather than
 * reimplemented here, so the seed under test is the seed that ships.
 */
export async function truncateAll(db: Database): Promise<void> {
  const { rows } = await db.query<{ tablename: string }>(
    `SELECT tablename FROM pg_tables
      WHERE schemaname = 'public' AND tablename <> 'schema_migrations'`,
  );
  if (rows.length === 0) return;
  const names = rows.map((row) => `"${row.tablename}"`).join(', ');
  await db.query(`TRUNCATE ${names} RESTART IDENTITY CASCADE`);
  await db.query(await readFile(GENESIS, 'utf8'));
}

export interface RegisteredDevice {
  readonly accountId: string;
  readonly refreshToken: string;
  readonly accessToken: string;
}

/** Registers a device and returns its credentials. */
export async function registerDevice(app: FastifyInstance): Promise<RegisteredDevice> {
  const response = await app.inject({
    method: 'POST',
    url: '/v1/auth/device',
    payload: {},
  });
  if (response.statusCode !== 201) {
    throw new Error(`device registration failed: ${response.statusCode} ${response.body}`);
  }
  const body = response.json() as {
    account_id: string;
    refresh_token: string;
    access_token: string;
  };
  return {
    accountId: body.account_id,
    refreshToken: body.refresh_token,
    accessToken: body.access_token,
  };
}

/** The header an authenticated request carries. */
export function asDevice(device: RegisteredDevice): Record<string, string> {
  return { authorization: `Bearer ${device.accessToken}` };
}
