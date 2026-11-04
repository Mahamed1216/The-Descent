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
import {
  DEVELOPMENT_MARK_KEY,
  LOCAL_CHAIN_ID,
  OWNER_PER_ACCOUNT_CAP,
  type Config,
} from '../src/config.js';
import { createPool, type Database } from '../src/db.js';
import { createRedis, type Cache } from '../src/redis.js';
import { migrate } from '../src/migrate.js';
import { buildServer } from '../src/server.js';
import type { Catalogue } from '../src/content/catalogue.js';
import { loadCatalogue } from '../src/content/catalogue.js';
import type { DeclaredSource } from '../src/runs/floors.js';
import type { ContractBook } from '../src/contracts/book.js';
import type { Launcher } from '../src/instances/launcher.js';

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
    // Funded for the suite, which has to prove payouts work; a real server is unfunded until
    // the owner sets the total.
    contractTokenCaps: { perAccount: OWNER_PER_ACCOUNT_CAP, total: '1000000' },
    // No proxy is trusted unless a test says so, as in production by default.
    trustProxy: false,
    accountMarkKey: DEVELOPMENT_MARK_KEY,
    metricsToken: null,
    // Wallets sign in to a page at this origin, bound to Anvil's chain, with no chain to read:
    // the suite signs with ordinary keys, and the chain suite (test:chain) brings its own.
    publicOrigin: 'http://127.0.0.1:8080',
    chainId: LOCAL_CHAIN_ID,
    chainRpcUrl: null,
    tokenAddress: null,
    vaultAddress: null,
    explorerUrl: null,
    allowAccountsWithoutWallet: true,
    // No instances unless a suite brings its own launcher (decision 0054).
    instances: null,
    // The suites still drive runs as a player's machine once did, to test what settling, claiming
    // and the rest decide; a deployed server refuses them (decision 0055).
    clientRuns: true,
    // Every build served, unless a suite names the oldest (decision 0061).
    minClientBuild: null,
    clientDownloadUrl: null,
    telemetryKeepDays: 90,
    // An open door unless a suite closes it (decision 0064).
    betaInviteOnly: false,
    termsVersion: null,
    minimumAge: 18,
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
  /** A contract board of the suite's own, in place of `content/contracts.json`. */
  readonly contracts?: ContractBook;
  /** How long the ledger audit's answer is kept. Nought unless a suite says otherwise, so a
   *  test that changes a balance sees the audit notice at once. */
  readonly auditCacheMs?: number;
  /** A launcher of the suite's own, standing in for instance servers (decision 0054). */
  readonly launcher?: Launcher;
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

  const app = await buildServer({
    config,
    db,
    cache,
    auditCacheMs: options.auditCacheMs ?? 0,
    ...(options.launcher === undefined ? {} : { launcher: options.launcher }),
    ...(options.contracts === undefined ? {} : { contracts: options.contracts }),
  });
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

/**
 * Registers a device and returns its credentials. From `remoteAddress` when given, since the
 * service registers at most five devices an hour from one address.
 */
export async function registerDevice(
  app: FastifyInstance,
  remoteAddress?: string,
): Promise<RegisteredDevice> {
  const response = await app.inject({
    method: 'POST',
    url: '/v1/auth/device',
    payload: {},
    ...(remoteAddress === undefined ? {} : { remoteAddress }),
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

/**
 * A floor like one the game builds for `biomeName`: its urns, its bodies (one of each of its
 * creatures in turn) and its piles of gold, in that order. What a test declares before it
 * claims anything, now that a floor's sources are declared rather than guessed.
 */
export function typicalFloor(catalogue: Catalogue, biomeName: string): DeclaredSource[] {
  const biome = catalogue.biomes.get(biomeName);
  if (biome === undefined) throw new Error(`no biome ${biomeName}`);
  const sources: DeclaredSource[] = [];
  for (let index = 0; index < biome.containerCount; index += 1) {
    sources.push({ kind: 'container', table: 'urn_loot' });
  }
  for (let index = 0; index < biome.enemyCount; index += 1) {
    const creature = biome.creatures[index % biome.creatures.length];
    if (creature !== undefined) sources.push({ kind: 'creature', creature: creature.id });
  }
  sources.push({ kind: 'gold' }, { kind: 'gold' });
  return sources;
}

let sharedCatalogue: Catalogue | null = null;

/** The game's content, read once for every suite that needs it. */
export async function testCatalogue(): Promise<Catalogue> {
  sharedCatalogue ??= await loadCatalogue();
  return sharedCatalogue;
}

/** Declares a typical floor for the run over HTTP, as the game will. Returns how many sources. */
export async function declareTypicalFloor(
  app: FastifyInstance,
  device: RegisteredDevice,
  runId: string,
  biomeName: string,
): Promise<number> {
  const sources = typicalFloor(await testCatalogue(), biomeName);
  const response = await app.inject({
    method: 'POST',
    url: `/v1/runs/${runId}/floor`,
    headers: asDevice(device),
    payload: { sources },
  });
  if (response.statusCode !== 200) {
    throw new Error(`declaring a floor answered ${response.statusCode}: ${response.body}`);
  }
  return sources.length;
}

/**
 * Gives the account a living character of `classId`, without its kit: what PLAY asks for
 * (decision 0069), for a suite about something else that places its own items in the stash.
 * Answers the character's id.
 */
export async function giveCharacter(
  db: Database,
  accountId: string,
  classId = 'knight',
): Promise<string> {
  const { rows } = await db.query<{ id: string }>(
    `INSERT INTO characters (account_id, class_id) VALUES ($1, $2) RETURNING id`,
    [accountId, classId],
  );
  return rows[0]!.id;
}
