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

import type { TokenCaps } from './contracts/payout.js';

export type Environment = 'local' | 'test' | 'testnet';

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
}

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
  if (raw === 'local' || raw === 'test' || raw === 'testnet') return raw;
  // 'mainnet' is deliberately not a value this service will accept. No mainnet
  // deployment is authorised, and refusing to boot is a better guard than a
  // comment saying so.
  throw new Error(
    `DESCENT_ENV must be local, test or testnet, got ${JSON.stringify(raw)}. mainnet is not authorised.`,
  );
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

export function loadConfig(): Config {
  const environment = readEnvironment();
  return {
    environment,
    port: optionalNumber('API_PORT', 8080),
    host: process.env['API_HOST']?.trim() || '0.0.0.0',
    databaseUrl: required('DATABASE_URL'),
    redisUrl: required('REDIS_URL'),
    accessTokenSeconds: optionalNumber('ACCESS_TOKEN_SECONDS', 15 * 60),
    refreshTokenDays: optionalNumber('REFRESH_TOKEN_DAYS', 90),
    logLevel: process.env['LOG_LEVEL']?.trim() || 'info',
    contractTokenCaps: readTokenCaps(),
  };
}
