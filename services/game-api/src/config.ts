/**
 * Configuration, read once from the environment and validated loudly.
 *
 * Every value the service needs is here, and anything missing stops the process
 * at boot rather than failing on the first request that happens to need it. A
 * service that decides what players own should not start at all if it is not
 * sure what database it is talking to.
 *
 * Nothing in this file has a production default. `CLAUDE.md` is explicit that
 * secrets live in local environment files excluded from Git, and the repo's
 * `.env.example` carries the names with empty values.
 */

import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { TokenCaps } from './contracts/payout.js';

/**
 * Where the service runs. `beta` is a server the public can reach with no chain behind it yet
 * (decision 0062): as strict as `testnet` in everything that guards players, and without its
 * chain. Neither is `local`: a server strangers can reach never takes a development default.
 */
export type Environment = 'local' | 'test' | 'beta' | 'testnet';

/** Whether [environment] is a server strangers can reach, held to every rule that guards them. */
export function isPublic(environment: Environment): boolean {
  return environment === 'beta' || environment === 'testnet';
}

export interface Config {
  readonly environment: Environment;
  readonly port: number;
  readonly host: string;
  readonly databaseUrl: string;
  readonly redisUrl: string;
  /** How long an access token is good for. Short, because it cannot be revoked
   *  individually once issued - only the session behind it can. */
  readonly accessTokenSeconds: number;
  /** How long a device may stay signed in without playing. */
  readonly refreshTokenDays: number;
  readonly logLevel: string;
  /** The daily caps on tokens contracts pay from the treasury, decision 0037. */
  readonly contractTokenCaps: TokenCaps;
  /**
   * Which proxies may say what a client's address is: none (`false`), a count of hops, or the
   * proxies' own addresses. Anything else lets a client name its own address.
   */
  readonly trustProxy: false | number | string;
  /** The key the marks that tie accounts to one player are hashed with (decision 0044). */
  readonly accountMarkKey: string;
  /**
   * What `/metrics` asks for, as a bearer token, or null. Without one a testnet server does not
   * answer it at all; locally and in tests it answers anybody.
   */
  readonly metricsToken: string | null;
  /**
   * The origin players reach the wallet sign-in page at, such as `https://descent.example`. A
   * Sign-In with Ethereum message names it, and a wallet warns when the page it is signing on is
   * somewhere else (decision 0047).
   */
  readonly publicOrigin: string;
  /** The chain wallet sign-ins are bound to: Anvil's 31337 locally, 46630 on testnet. */
  readonly chainId: number;
  /**
   * Where the chain is read from: smart-contract wallets' signatures and wallets' holdings. Null
   * locally when there is no chain, which leaves ordinary wallets able to sign in.
   */
  readonly chainRpcUrl: string | null;
  /** The token's address, once it is deployed (milestone 10b), to read holdings from. */
  readonly tokenAddress: string | null;
  /** The vault's address, once it is deployed: where deposits go (decision 0048). */
  readonly vaultAddress: string | null;
  /** The chain's explorer, for the links the game shows beside a deposit. */
  readonly explorerUrl: string | null;
  /**
   * Whether an account with no wallet may play. Locally and in tests it may, so the game and the
   * suites need no chain; on testnet a wallet is the only way in (decision 0014).
   */
  readonly allowAccountsWithoutWallet: boolean;
  /** Playing online with others (decision 0054), or null when this server runs no instances. */
  readonly instances: InstanceSettings | null;
  /**
   * The oldest build of the game this server serves, such as `0.1.0`, or null to serve any
   * (decision 0061). Older builds are refused with `426 client_outdated`.
   */
  readonly minClientBuild: string | null;
  /** Where a player gets the current build, told to an outdated one; null for nowhere. */
  readonly clientDownloadUrl: string | null;
  /** How long telemetry and crash reports are kept, in days: ninety, the owner's (decision 0063). */
  readonly telemetryKeepDays: number;
  /**
   * Whether only accounts that came in with an invite code may play (decision 0064): on a beta
   * server unless `BETA_INVITE_ONLY=0`, and elsewhere only if `BETA_INVITE_ONLY=1`.
   */
  readonly betaInviteOnly: boolean;
  /**
   * The terms a player must have accepted to play, by version, or null for none: the current
   * version on a public server, which serves the page it names (decision 0064).
   */
  readonly termsVersion: string | null;
  /** How old a player must say they are, in years. A placeholder for the owner and counsel. */
  readonly minimumAge: number;
  /**
   * Whether a player's machine may still run a floor itself and say what it held, what it opened
   * and how its run ended: the way online runs were played before instances (decision 0055). Off
   * unless `ALLOW_CLIENT_RUNS=1` on a local server or in tests, and never on testnet: online, the
   * game is played in instances, whose servers report under their own credential. That is what
   * closes T5 and T5a.
   */
  readonly clientRuns: boolean;
}

/** How this server seats players in instances and starts them (decision 0054). */
export interface InstanceSettings {
  /** The secret tickets are signed with, shared with every instance server. */
  readonly ticketSecret: string;
  /** How instance servers are started: as children of this process, or not by it at all. */
  readonly launcher: 'local' | 'none';
  /** Where players reach instance servers this machine starts. */
  readonly publicHost: string;
  /** The ports those servers may listen on. */
  readonly ports: { readonly first: number; readonly last: number };
  /**
   * The game's engine and its folder, for the local launcher; or an exported build of the game,
   * which carries its own, with no folder (`INSTANCE_GAME_PATH=none`, decision 0062).
   */
  readonly godot: string;
  readonly gamePath: string | null;
  /** How long a new instance takes parties, in seconds, and how many it takes. */
  readonly joinWindowSeconds: number;
  readonly maxParties: number;
  /** This service's address, which instance servers report back to. */
  readonly apiUrl: string;
  /**
   * Whether instance servers are started with their test hooks, which let a test player be moved
   * beside what it needs to reach. Only where `INSTANCE_TEST_HOOKS=1` says so, and never on
   * testnet.
   */
  readonly testHooks?: boolean;
}

/** Anvil's chain, which a local server signs wallets in to when no other is named. */
export const LOCAL_CHAIN_ID = 31_337;

/** Robinhood Chain Testnet. */
export const TESTNET_CHAIN_ID = 46_630;

/** Robinhood Chain mainnet, which this service refuses outright: no mainnet action is authorised. */
export const MAINNET_CHAIN_ID = 4663;

/**
 * The mark key locally and in tests, where no address recorded is anybody's. A testnet server is
 * given its own (`ACCOUNT_MARK_KEY`) and refuses to start without it.
 */
export const DEVELOPMENT_MARK_KEY = 'development-only-account-mark-key-not-for-testnet';

/**
 * The most one account may draw from contracts in a day, in whole tokens. The owner set it on
 * 2026-10-05 (decision 0038).
 */
export const OWNER_PER_ACCOUNT_CAP = '9999';

/**
 * The most every account together may draw from contracts in a day, in whole tokens, from the
 * treasury decision 0013 sets aside. The owner approved it on 2026-10-05 from the economy
 * simulation's recommendation (decisions 0041 and 0042), which funds contracts on testnet and
 * locally; mainnet remains unauthorised.
 */
export const OWNER_TOTAL_CAP = '250000';

/** Reads a required value, or explains exactly what is missing. */
function required(name: string): string {
  const value = process.env[name];
  if (value === undefined || value.trim() === '') {
    throw new Error(
      `${name} is not set. Copy .env.example to .env and fill it in, or export it in the environment.`,
    );
  }
  return value.trim();
}

function optionalNumber(name: string, fallback: number): number {
  const raw = process.env[name];
  if (raw === undefined || raw.trim() === '') return fallback;
  const parsed = Number(raw);
  if (!Number.isFinite(parsed) || parsed <= 0) {
    throw new Error(`${name} must be a positive number, got ${JSON.stringify(raw)}.`);
  }
  return parsed;
}

function readEnvironment(): Environment {
  const raw = (process.env['DESCENT_ENV'] ?? 'local').trim();
  if (raw === 'local' || raw === 'test' || raw === 'beta' || raw === 'testnet') return raw;
  // 'mainnet' is deliberately not a value this service will accept. No mainnet
  // deployment is authorised, and refusing to boot is a better guard than a
  // comment saying so.
  throw new Error(
    `DESCENT_ENV must be local, test, beta or testnet, got ${JSON.stringify(raw)}. mainnet is not authorised.`,
  );
}

/** The oldest build served, from `MIN_CLIENT_BUILD`: three whole numbers, or null for any. */
function readMinClientBuild(): string | null {
  const raw = process.env['MIN_CLIENT_BUILD']?.trim() ?? '';
  if (raw === '') return null;
  if (!/^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$/.test(raw)) {
    throw new Error(`MIN_CLIENT_BUILD must be a build such as 0.1.0, got ${JSON.stringify(raw)}.`);
  }
  return raw;
}

/**
 * Where the current build is downloaded, from `CLIENT_DOWNLOAD_URL`, or null. An outdated game is
 * told it, so a public server names an https address.
 */
function readClientDownloadUrl(environment: Environment): string | null {
  const raw = process.env['CLIENT_DOWNLOAD_URL']?.trim() ?? '';
  if (raw === '') return null;
  if (!/^https?:\/\/[^\s]+$/.test(raw) || raw.length > 300) {
    throw new Error('CLIENT_DOWNLOAD_URL must be an http(s) address.');
  }
  if (isPublic(environment) && !raw.startsWith('https://')) {
    throw new Error('CLIENT_DOWNLOAD_URL must be https on a public server.');
  }
  return raw;
}

function optionalWholeTokens(name: string): string | null {
  const raw = process.env[name]?.trim();
  if (raw === undefined || raw === '') return null;
  if (!/^[1-9][0-9]{0,11}$/.test(raw)) {
    throw new Error(`${name} must be a whole number of tokens, got ${JSON.stringify(raw)}.`);
  }
  return raw;
}

/**
 * Both caps are the owner's numbers unless overridden: 9,999 a day for one account and 250,000
 * a day for every account together (decisions 0038 and 0042). `CONTRACT_TOKEN_CAP_TOTAL=0`
 * leaves contracts unfunded again, so no contract pays the token.
 */
function readTokenCaps(): TokenCaps {
  const total = process.env['CONTRACT_TOKEN_CAP_TOTAL']?.trim();
  return {
    perAccount: optionalWholeTokens('CONTRACT_TOKEN_CAP_PER_ACCOUNT') ?? OWNER_PER_ACCOUNT_CAP,
    total:
      total === '0' ? null : (optionalWholeTokens('CONTRACT_TOKEN_CAP_TOTAL') ?? OWNER_TOTAL_CAP),
  };
}

/**
 * Which proxies may tell the service a client's address, from `TRUST_PROXY`. Unset trusts none:
 * `X-Forwarded-For` is ignored and the address is the connection's own, so a client cannot name
 * an address to dodge a rate limit or to pass for somebody else. Behind a load balancer, name the
 * balancer's addresses (`10.0.0.0/8`, or several separated by commas) or how many hops to trust
 * (`1`). `true` would trust every client, which is the hole this closes, so it is refused.
 */
function readTrustProxy(): false | number | string {
  const raw = process.env['TRUST_PROXY']?.trim() ?? '';
  if (raw === '' || raw === 'false') return false;
  if (raw === 'true') {
    throw new Error(
      'TRUST_PROXY=true would believe any client about its own address. Name the proxy addresses, or how many hops to trust.',
    );
  }
  if (/^[0-9]{1,2}$/.test(raw)) return Number(raw);
  return raw;
}

/**
 * The key a player's install and network address are hashed with before they are stored
 * (decision 0044), so the table holds nothing anyone could read back or guess. Locally and in
 * tests the development key does; a testnet server must be given its own, from the secret
 * manager, at least 32 characters long.
 */
function readMarkKey(environment: Environment): string {
  const raw = process.env['ACCOUNT_MARK_KEY']?.trim() ?? '';
  if (raw === '') {
    if (isPublic(environment)) {
      throw new Error('ACCOUNT_MARK_KEY is not set. A public server needs a key of its own.');
    }
    return DEVELOPMENT_MARK_KEY;
  }
  if (raw.length < 32) throw new Error('ACCOUNT_MARK_KEY must be at least 32 characters long.');
  return raw;
}

/** The token `/metrics` asks for, from `METRICS_TOKEN`, or null for none. */
function readMetricsToken(): string | null {
  const raw = process.env['METRICS_TOKEN']?.trim() ?? '';
  if (raw === '') return null;
  if (raw.length < 24) throw new Error('METRICS_TOKEN must be at least 24 characters long.');
  return raw;
}

/**
 * The origin the sign-in page is served at, from `PUBLIC_ORIGIN`: a scheme and a host, with a port
 * if it needs one, and nothing after. Locally it is this server's own address; a testnet server
 * must be told, because a wallet compares it with the page's address.
 */
function readPublicOrigin(environment: Environment, port: number): string {
  const raw = process.env['PUBLIC_ORIGIN']?.trim() ?? '';
  if (raw === '') {
    if (isPublic(environment)) {
      throw new Error(
        'PUBLIC_ORIGIN is not set. A public server must name where players reach it.',
      );
    }
    return `http://127.0.0.1:${port}`;
  }
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    throw new Error(
      `PUBLIC_ORIGIN must be an origin such as https://example.com, got ${JSON.stringify(raw)}.`,
    );
  }
  if (
    (url.protocol !== 'https:' && url.protocol !== 'http:') ||
    url.origin !== raw.replace(/\/$/, '')
  ) {
    throw new Error(`PUBLIC_ORIGIN must be only a scheme and a host, got ${JSON.stringify(raw)}.`);
  }
  if (isPublic(environment) && url.protocol !== 'https:') {
    throw new Error('PUBLIC_ORIGIN must be https on a public server: players sign in there.');
  }
  return url.origin;
}

/**
 * The chain sign-ins are bound to, from `CHAIN_ID`. Mainnet is refused whatever the environment,
 * and a testnet server must be on Robinhood Chain Testnet.
 */
function readChainId(environment: Environment): number {
  const raw = process.env['CHAIN_ID']?.trim() ?? '';
  // A beta server's wallets, once it has any, are on the testnet too.
  const id = raw === '' ? (isPublic(environment) ? TESTNET_CHAIN_ID : LOCAL_CHAIN_ID) : Number(raw);
  if (!Number.isSafeInteger(id) || id <= 0) {
    throw new Error(`CHAIN_ID must be a chain id, got ${JSON.stringify(raw)}.`);
  }
  if (id === MAINNET_CHAIN_ID)
    throw new Error('CHAIN_ID 4663 is mainnet, which is not authorised.');
  if (isPublic(environment) && id !== TESTNET_CHAIN_ID) {
    throw new Error(`A public server is on chain ${TESTNET_CHAIN_ID}, not ${id}.`);
  }
  return id;
}

/** Where the chain is read from, from `CHAIN_RPC_URL`; required on testnet. */
function readChainRpcUrl(environment: Environment): string | null {
  const raw = process.env['CHAIN_RPC_URL']?.trim() ?? '';
  if (raw === '') {
    if (environment === 'testnet') {
      throw new Error('CHAIN_RPC_URL is not set. A testnet server reads wallets from the chain.');
    }
    return null;
  }
  if (!/^(https?|wss?):\/\//.test(raw)) {
    throw new Error('CHAIN_RPC_URL must be an http(s) or ws(s) address.');
  }
  return raw;
}

/** A contract's address from `name`, lower case; null until it is deployed. */
function readAddress(name: string): string | null {
  const raw = process.env[name]?.trim() ?? '';
  if (raw === '') return null;
  if (!/^0x[0-9a-fA-F]{40}$/.test(raw)) {
    throw new Error(`${name} must be an address, got ${JSON.stringify(raw)}.`);
  }
  return raw.toLowerCase();
}

/** The explorer's address, from `CHAIN_EXPLORER_URL`, with no trailing slash. */
function readExplorerUrl(): string | null {
  const raw = process.env['CHAIN_EXPLORER_URL']?.trim() ?? '';
  if (raw === '') return null;
  if (!/^https?:\/\//.test(raw)) throw new Error('CHAIN_EXPLORER_URL must be an http(s) address.');
  return raw.replace(/\/+$/, '');
}

/**
 * Instances (decision 0054), from `INSTANCE_TICKET_SECRET` and the rest: null, so PLAY answers
 * that it is unavailable, unless the secret is set. The secret is at least 32 characters, and the
 * same one goes to every instance server.
 */
function readInstanceSettings(port: number, environment: Environment): InstanceSettings | null {
  const secret = process.env['INSTANCE_TICKET_SECRET']?.trim() ?? '';
  if (secret === '') return null;
  const testHooks = process.env['INSTANCE_TEST_HOOKS']?.trim() === '1';
  if (testHooks && isPublic(environment)) {
    throw new Error('INSTANCE_TEST_HOOKS is for tests, and a public server refuses it.');
  }
  if (secret.length < 32) throw new Error('INSTANCE_TICKET_SECRET must be at least 32 characters.');
  const launcher = process.env['INSTANCE_LAUNCHER']?.trim() || 'local';
  if (launcher !== 'local' && launcher !== 'none') {
    throw new Error(`INSTANCE_LAUNCHER must be local or none, got ${JSON.stringify(launcher)}.`);
  }
  const range = process.env['INSTANCE_PORTS']?.trim() || '17100-17199';
  const match = /^([0-9]{4,5})-([0-9]{4,5})$/.exec(range);
  const first = Number(match?.[1]);
  const last = Number(match?.[2]);
  if (match === null || first < 1024 || last > 65535 || first > last) {
    throw new Error(
      `INSTANCE_PORTS must be a range such as 17100-17199, got ${JSON.stringify(range)}.`,
    );
  }
  const repository = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
  return {
    ticketSecret: secret,
    launcher,
    publicHost: process.env['INSTANCE_PUBLIC_HOST']?.trim() || '127.0.0.1',
    ports: { first, last },
    godot:
      process.env['INSTANCE_GODOT']?.trim() ||
      join(repository, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe'),
    gamePath: readGamePath(repository),
    joinWindowSeconds: optionalNumber('INSTANCE_JOIN_WINDOW_SECONDS', 240),
    maxParties: optionalNumber('INSTANCE_MAX_PARTIES', 6),
    apiUrl: process.env['INSTANCE_API_URL']?.trim() || `http://127.0.0.1:${port}`,
    testHooks,
  };
}

/**
 * The project folder the local launcher runs the engine in, from `INSTANCE_GAME_PATH`: the
 * repository's own `game` when empty, or none at all when it says `none`, for an exported build
 * of the game that carries its own pack, as the beta host runs (decision 0062).
 */
function readGamePath(repository: string): string | null {
  const raw = process.env['INSTANCE_GAME_PATH']?.trim() ?? '';
  if (raw === 'none') return null;
  return raw === '' ? join(repository, 'game') : raw;
}

/**
 * The version of the terms and privacy notice the service serves at /terms and /privacy (decision
 * 0064). Changing either page means changing this, and every player accepts again before playing.
 */
export const TERMS_VERSION = '2026-10-08-draft';

/** Whether the door is invite only, from `BETA_INVITE_ONLY`: on a beta server unless it says 0. */
function readInviteOnly(environment: Environment): boolean {
  const raw = process.env['BETA_INVITE_ONLY']?.trim() ?? '';
  if (raw === '') return environment === 'beta';
  if (raw !== '0' && raw !== '1') {
    throw new Error(`BETA_INVITE_ONLY must be 0 or 1, got ${JSON.stringify(raw)}.`);
  }
  return raw === '1';
}

/** How old a player must say they are, from `BETA_MIN_AGE`: 18 unless it says otherwise. */
function readMinimumAge(): number {
  const age = optionalNumber('BETA_MIN_AGE', 18);
  if (!Number.isInteger(age) || age < 13 || age > 21) {
    throw new Error(`BETA_MIN_AGE must be a whole number from 13 to 21, got ${age}.`);
  }
  return age;
}

/** Whether a player's machine may run its own floors; see [Config.clientRuns]. */
function readClientRuns(environment: Environment): boolean {
  const allowed = process.env['ALLOW_CLIENT_RUNS']?.trim() === '1';
  if (allowed && isPublic(environment)) {
    throw new Error(
      'ALLOW_CLIENT_RUNS would let players declare their own floors, and a public server refuses it.',
    );
  }
  return allowed;
}

export function loadConfig(): Config {
  const environment = readEnvironment();
  const port = optionalNumber('API_PORT', 8080);
  return {
    environment,
    port,
    host: process.env['API_HOST']?.trim() || '0.0.0.0',
    databaseUrl: required('DATABASE_URL'),
    redisUrl: required('REDIS_URL'),
    accessTokenSeconds: optionalNumber('ACCESS_TOKEN_SECONDS', 15 * 60),
    refreshTokenDays: optionalNumber('REFRESH_TOKEN_DAYS', 90),
    logLevel: process.env['LOG_LEVEL']?.trim() || 'info',
    contractTokenCaps: readTokenCaps(),
    trustProxy: readTrustProxy(),
    accountMarkKey: readMarkKey(environment),
    metricsToken: readMetricsToken(),
    publicOrigin: readPublicOrigin(environment, port),
    chainId: readChainId(environment),
    chainRpcUrl: readChainRpcUrl(environment),
    tokenAddress: readAddress('TOKEN_CONTRACT_ADDRESS'),
    vaultAddress: readAddress('VAULT_CONTRACT_ADDRESS'),
    explorerUrl: readExplorerUrl(),
    // A wallet is the only way in on testnet (decision 0014). The closed beta, with no token
    // deployed for anybody to hold, lets in the accounts it invited without one: decision 0064,
    // flagged for the owner.
    allowAccountsWithoutWallet: environment !== 'testnet',
    instances: readInstanceSettings(port, environment),
    clientRuns: readClientRuns(environment),
    minClientBuild: readMinClientBuild(),
    clientDownloadUrl: readClientDownloadUrl(environment),
    telemetryKeepDays: optionalNumber('TELEMETRY_KEEP_DAYS', 90),
    betaInviteOnly: readInviteOnly(environment),
    termsVersion: isPublic(environment) ? TERMS_VERSION : null,
    minimumAge: readMinimumAge(),
  };
}

/** What the deposit indexer needs, and nothing it does not: no Redis, no secret of any kind. */
export interface IndexerConfig {
  readonly databaseUrl: string;
  readonly chainId: number;
  readonly chainRpcUrl: string;
  readonly tokenAddress: string;
  readonly vaultAddress: string;
  /** The block the contracts were deployed in, from deployments/<chain id>.json. */
  readonly startBlock: bigint;
  /** The newest block a deposit counts from: the owner chose finalized (decision 0048). */
  readonly creditAt: 'finalized' | 'safe';
  /** The most blocks one read of the chain covers. */
  readonly batchBlocks: bigint;
  /** How long to wait, once caught up, before reading again. */
  readonly pollMs: number;
  /** How often, once caught up, the books are checked against the chain (decision 0050). */
  readonly reconcileEveryMs: number;
  /**
   * A second provider, asked for the block the books are checked at, or null. Its address may
   * carry a provider's key, so it is never logged.
   */
  readonly secondRpcUrl: string | null;
}

function requiredAddress(name: string): string {
  const address = readAddress(name);
  if (address === null)
    throw new Error(`${name} is not set. This process needs the deployed contracts.`);
  return address;
}

/** Reads the indexer's settings from the environment, as strictly as the server's. */
export function loadIndexerConfig(): IndexerConfig {
  const environment = readEnvironment();
  const rpc = readChainRpcUrl(environment);
  if (rpc === null) throw new Error('CHAIN_RPC_URL is not set. The indexer reads the chain.');
  const start = process.env['CHAIN_START_BLOCK']?.trim() ?? '';
  if (!/^[0-9]{1,15}$/.test(start)) {
    throw new Error(
      'CHAIN_START_BLOCK must be the deployment block from deployments/<chain id>.json.',
    );
  }
  const creditAt = process.env['DEPOSIT_CREDIT_AT']?.trim() || 'finalized';
  if (creditAt !== 'finalized' && creditAt !== 'safe') {
    throw new Error(
      `DEPOSIT_CREDIT_AT must be finalized or safe, got ${JSON.stringify(creditAt)}.`,
    );
  }
  return {
    databaseUrl: required('DATABASE_URL'),
    chainId: readChainId(environment),
    chainRpcUrl: rpc,
    tokenAddress: requiredAddress('TOKEN_CONTRACT_ADDRESS'),
    vaultAddress: requiredAddress('VAULT_CONTRACT_ADDRESS'),
    startBlock: BigInt(start),
    creditAt,
    batchBlocks: BigInt(optionalNumber('INDEXER_BATCH_BLOCKS', 5000)),
    pollMs: optionalNumber('INDEXER_POLL_MS', 5000),
    reconcileEveryMs: optionalNumber('RECONCILE_EVERY_MS', 10 * 60_000),
    secondRpcUrl: readSecondRpcUrl(),
  };
}

/** The second provider reconciliation asks, from `RECONCILE_SECOND_RPC_URL`; optional. */
function readSecondRpcUrl(): string | null {
  const raw = process.env['RECONCILE_SECOND_RPC_URL']?.trim() ?? '';
  if (raw === '') return null;
  if (!/^(https?|wss?):\/\//.test(raw)) {
    throw new Error('RECONCILE_SECOND_RPC_URL must be an http(s) or ws(s) address.');
  }
  return raw;
}

/**
 * The key the signer signs releases with (decision 0049): a private key, read from the signer's
 * own git-ignored file (`.env.signer`) and never from this repository; or, on a local Anvil chain
 * only, one of Anvil's unlocked accounts, which Anvil signs for, so no key exists at all.
 */
export type SignerKey =
  | { readonly kind: 'private_key'; readonly privateKey: `0x${string}` }
  | { readonly kind: 'unlocked'; readonly address: string };

/** What the signer needs: the database, the chain, the vault and its key. No Redis. */
export interface SignerConfig {
  readonly databaseUrl: string;
  readonly chainId: number;
  readonly chainRpcUrl: string;
  readonly vaultAddress: string;
  readonly key: SignerKey;
  /** How long to wait, with nothing to send, before looking again. */
  readonly pollMs: number;
  /** Burns are settled on chain once this many whole tokens wait (decision 0050)... */
  readonly burnSettleAtTokens: bigint;
  /** ...or once this many hours have passed since the last settlement. */
  readonly burnSettleEveryHours: number;
}

/**
 * Reads the signer's settings. The private key is taken out of the environment as it is read, so
 * nothing the process starts afterwards inherits it, and no message here ever repeats it.
 */
export function loadSignerConfig(): SignerConfig {
  const environment = readEnvironment();
  const chainId = readChainId(environment);
  const rpc = readChainRpcUrl(environment);
  if (rpc === null) throw new Error('CHAIN_RPC_URL is not set. The signer sends to the chain.');
  const privateKey = process.env['SIGNER_PRIVATE_KEY']?.trim() ?? '';
  delete process.env['SIGNER_PRIVATE_KEY'];
  const unlocked = readAddress('SIGNER_UNLOCKED_ACCOUNT');
  if ((privateKey === '') === (unlocked === null)) {
    throw new Error(
      'Set one of SIGNER_PRIVATE_KEY, in the git-ignored .env.signer, or SIGNER_UNLOCKED_ACCOUNT, on a local Anvil chain only.',
    );
  }
  let key: SignerKey;
  if (unlocked !== null) {
    if (chainId !== LOCAL_CHAIN_ID) {
      throw new Error('SIGNER_UNLOCKED_ACCOUNT is for a local Anvil chain only.');
    }
    key = { kind: 'unlocked', address: unlocked };
  } else {
    if (!/^0x[0-9a-fA-F]{64}$/.test(privateKey)) {
      throw new Error('SIGNER_PRIVATE_KEY must be 0x and 64 hexadecimal digits.');
    }
    key = { kind: 'private_key', privateKey: privateKey as `0x${string}` };
  }
  return {
    databaseUrl: required('DATABASE_URL'),
    chainId,
    chainRpcUrl: rpc,
    vaultAddress: requiredAddress('VAULT_CONTRACT_ADDRESS'),
    key,
    pollMs: optionalNumber('SIGNER_POLL_MS', 5000),
    burnSettleAtTokens: BigInt(optionalWholeTokens('BURN_SETTLE_AT') ?? '10000'),
    burnSettleEveryHours: optionalNumber('BURN_SETTLE_EVERY_HOURS', 24),
  };
}

/** What the withdrawals desk needs: the database, and the chain when there is one to ask. */
export interface DeskConfig {
  readonly databaseUrl: string;
  readonly chainId: number;
  readonly chainRpcUrl: string | null;
  readonly vaultAddress: string | null;
}

export function loadDeskConfig(): DeskConfig {
  const environment = readEnvironment();
  return {
    databaseUrl: required('DATABASE_URL'),
    chainId: readChainId(environment),
    chainRpcUrl: readChainRpcUrl(environment),
    vaultAddress: readAddress('VAULT_CONTRACT_ADDRESS'),
  };
}
