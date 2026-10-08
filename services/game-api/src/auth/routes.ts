/**
 * The three endpoints a device needs: register, refresh, sign out.
 *
 * There is no password to get wrong and no email to verify. A fresh install
 * asks for an account, is given one along with a refresh token to keep, and
 * exchanges that token for a short-lived access token whenever it starts up.
 *
 * Phase 10 adds wallet login by linking a wallet to an account that already
 * exists, so nothing here has to be unpicked for it.
 */

import type { FastifyInstance } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import type { Config } from '../config.js';
import { inTransaction } from '../db.js';
import { hashToken, mintToken } from './tokens.js';
import { bearerToken, isSuspended, issueSession, revokeSession } from './sessions.js';
import { noteMarks, originOf } from '../accounts/marks.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly config: Config;
}

/** Request bodies are declared as schemas so Fastify rejects anything else.
 *  `additionalProperties: false` is the half that matters: it means a field
 *  nobody designed for cannot arrive and be read by accident later. */
const refreshBody = {
  type: 'object',
  required: ['refresh_token'],
  additionalProperties: false,
  properties: {
    refresh_token: { type: 'string', minLength: 16, maxLength: 200 },
  },
} as const;

const registerBody = {
  type: 'object',
  additionalProperties: false,
  properties: {
    user_agent: { type: 'string', maxLength: 200 },
  },
} as const;

function refreshExpiry(days: number): Date {
  return new Date(Date.now() + days * 24 * 60 * 60 * 1000);
}

export function registerAuthRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, config } = deps;

  /**
   * A brand new account and the device that will act as it.
   *
   * Rate limited harder than anything else in the service. This is the only
   * endpoint that creates rows without already being authenticated, so it is
   * the one an unattended script would point at first.
   */
  app.post(
    '/v1/auth/device',
    {
      schema: { body: registerBody },
      config: { rateLimit: { max: 5, timeWindow: '1 hour' } },
    },
    async (request, reply) => {
      const body = (request.body ?? {}) as { user_agent?: string };
      const refreshToken = mintToken();

      const accountId = await inTransaction(db, async (tx) => {
        const account = await tx.query<{ id: string }>(
          'INSERT INTO accounts DEFAULT VALUES RETURNING id',
        );
        const id = account.rows[0]?.id;
        if (id === undefined) throw new Error('account insert returned no id');

        await tx.query(
          `INSERT INTO devices (account_id, refresh_token_hash, expires_at, user_agent)
           VALUES ($1, $2, $3, $4)`,
          [
            id,
            hashToken(refreshToken),
            refreshExpiry(config.refreshTokenDays),
            body.user_agent ?? null,
          ],
        );
        return id;
      });

      // The install it signed in from, so a second account from it is known for one player's
      // (decision 0044). The address waits until the account plays or trades.
      await noteMarks(db, config.accountMarkKey, accountId, originOf(request, false));
      const session = await issueSession(cache, accountId, config.accessTokenSeconds);
      request.log.info({ accountId }, 'device registered');

      return reply.code(201).send({
        account_id: accountId,
        refresh_token: refreshToken,
        access_token: session.accessToken,
        expires_in: session.expiresInSeconds,
      });
    },
  );

  /**
   * Trades a refresh token for a new access token, and a new refresh token.
   *
   * Rotation on every use is what turns a stolen token into a detectable event
   * rather than a permanent one: the moment the thief or the owner uses the old
   * value, it is gone and the other one is signed out.
   */
  app.post(
    '/v1/auth/refresh',
    {
      schema: { body: refreshBody },
      config: { rateLimit: { max: 60, timeWindow: '1 hour' } },
    },
    async (request, reply) => {
      const { refresh_token: presented } = request.body as { refresh_token: string };
      const rotated = mintToken();

      const accountId = await inTransaction(db, async (tx) => {
        // Locked for the length of the transaction, so two refreshes racing
        // cannot both rotate from the same starting token.
        const { rows } = await tx.query<{
          id: string;
          account_id: string;
          status: string;
          suspended_until: Date | null;
        }>(
          `SELECT d.id, d.account_id, a.status, a.suspended_until
             FROM devices d
             JOIN accounts a ON a.id = d.account_id
            WHERE d.refresh_token_hash = $1
              AND d.revoked_at IS NULL
              AND d.expires_at > now()
            FOR UPDATE OF d`,
          [hashToken(presented)],
        );
        const device = rows[0];
        if (device === undefined || isSuspended(device)) return null;

        await tx.query(
          `UPDATE devices
              SET refresh_token_hash = $1, last_seen_at = now(), expires_at = $2
            WHERE id = $3`,
          [hashToken(rotated), refreshExpiry(config.refreshTokenDays), device.id],
        );
        return device.account_id;
      });

      if (accountId === null) {
        // One message for expired, revoked, unknown and suspended alike. Which
        // of those it was is not information worth handing out.
        return reply.code(401).send({ error: 'unauthenticated' });
      }

      await noteMarks(db, config.accountMarkKey, accountId, originOf(request, false));
      const session = await issueSession(cache, accountId, config.accessTokenSeconds);
      return reply.send({
        account_id: accountId,
        refresh_token: rotated,
        access_token: session.accessToken,
        expires_in: session.expiresInSeconds,
      });
    },
  );

  /**
   * Ends this session.
   *
   * Always answers the same way, whether or not there was a session to end.
   * Signing out is not a place to discover whether a token was valid.
   */
  app.post('/v1/auth/logout', async (request, reply) => {
    const token = bearerToken(request);
    if (token !== null) await revokeSession(cache, token);
    return reply.code(204).send();
  });
}
