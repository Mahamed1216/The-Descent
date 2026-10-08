/**
 * Sessions: issuing them, resolving them, and ending them.
 *
 * This file is where the single most important rule in the service is kept:
 *
 * > **The account id comes from the session, never from the request.**
 *
 * Everything else is defence in depth. That one rule is what makes it
 * impossible for a player to touch another player's stash, balance or items,
 * because there is no field anywhere in the API through which they could name
 * another account. `requireSession` is the only thing that ever sets an account
 * id on a request, and it reads it out of Redis, keyed by a token the player
 * would have to have stolen rather than guessed.
 */

import type { FastifyReply, FastifyRequest } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import { hashToken, mintToken, sessionKey } from './tokens.js';

declare module 'fastify' {
  interface FastifyRequest {
    /** Set only by `requireSession`. Never populated from a body or a query. */
    accountId?: string;
  }
  interface FastifyInstance {
    /** Who may play beyond signing in (decision 0064), set once as the server is built. */
    access?: AccessRules;
  }
  interface FastifyContextConfig {
    /** A route an account may use before it is let in: the beta's own door (decision 0064). */
    betaOpen?: boolean;
  }
}

/**
 * Who may play beyond signing in (decision 0064): only accounts that came in with an invite, when
 * the door is invite only; and only those that accepted the terms named, when there are terms.
 */
export interface AccessRules {
  readonly inviteOnly: boolean;
  readonly termsVersion: string | null;
}

/** Whether an account is suspended now: a suspension with an end that has passed is over. */
export function isSuspended(
  account: { status: string; suspended_until: Date | null },
  now: Date = new Date(),
): boolean {
  if (account.status !== 'suspended') return false;
  return account.suspended_until === null || account.suspended_until > now;
}

export interface IssuedSession {
  readonly accessToken: string;
  readonly expiresInSeconds: number;
}

/** Puts a new access token in front of an existing account. */
export async function issueSession(
  cache: Cache,
  accountId: string,
  ttlSeconds: number,
): Promise<IssuedSession> {
  const accessToken = mintToken();
  await cache.set(sessionKey(accessToken), accountId, 'EX', ttlSeconds);
  return { accessToken, expiresInSeconds: ttlSeconds };
}

/** Ends one session immediately. */
export async function revokeSession(cache: Cache, accessToken: string): Promise<void> {
  await cache.del(sessionKey(accessToken));
}

/** Pulls the bearer token out of the header, or null if there is not one. */
export function bearerToken(request: FastifyRequest): string | null {
  const header = request.headers.authorization;
  if (typeof header !== 'string') return null;
  const [scheme, value] = header.split(' ');
  if (scheme?.toLowerCase() !== 'bearer' || value === undefined || value === '') return null;
  return value;
}

/**
 * Resolves the session, refuses the request if there is not one, and refuses it
 * again if the account has been suspended.
 *
 * The suspension check is a database read on every authenticated request. That
 * is a deliberate cost: a suspended account whose access token has not expired
 * yet would otherwise keep playing for up to fifteen minutes, and "we banned
 * them but they are still taking loot" is not a thing worth having to explain.
 */
export function requireSession(db: Database, cache: Cache) {
  return async function (request: FastifyRequest, reply: FastifyReply): Promise<void> {
    const token = bearerToken(request);
    if (token === null) {
      await reply.code(401).send({ error: 'unauthenticated' });
      return;
    }

    const accountId = await cache.get(sessionKey(token));
    if (accountId === null) {
      await reply.code(401).send({ error: 'unauthenticated' });
      return;
    }

    const { rows } = await db.query<{
      status: string;
      suspended_until: Date | null;
      invited_at: Date | null;
      terms_version: string | null;
    }>('SELECT status, suspended_until, invited_at, terms_version FROM accounts WHERE id = $1', [
      accountId,
    ]);
    const account = rows[0];
    if (account === undefined || isSuspended(account)) {
      await revokeSession(cache, token);
      await reply
        .code(403)
        .send({ error: 'account_suspended', until: account?.suspended_until ?? null });
      return;
    }

    request.accountId = accountId;

    // The beta's door (decision 0064): the terms first, then the invite. Its own routes are open,
    // so an account can be let in at all.
    const access = request.server.access;
    if (access !== undefined && request.routeOptions.config.betaOpen !== true) {
      if (access.termsVersion !== null && account.terms_version !== access.termsVersion) {
        await reply.code(403).send({ error: 'terms_needed', version: access.termsVersion });
        return;
      }
      if (access.inviteOnly && account.invited_at === null) {
        await reply.code(403).send({ error: 'not_invited' });
        return;
      }
    }
  };
}

/**
 * The account this request is acting as.
 *
 * Throws rather than returning undefined. A handler reaching this without a
 * session is a routing mistake, and the safe failure for a routing mistake in
 * this service is a 500, not a query that quietly runs against `undefined`.
 */
export function accountOf(request: FastifyRequest): string {
  const accountId = request.accountId;
  if (accountId === undefined) {
    throw new Error('accountOf called on a request with no session. Add requireSession to it.');
  }
  return accountId;
}

/** The hash that identifies a device row, for callers that only have the token. */
export function deviceLookupHash(refreshToken: string): string {
  return hashToken(refreshToken);
}
