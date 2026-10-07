/**
 * Choosing a username (decision 0052). The game asks once a wallet has signed in, and the
 * player can change it later within the limits in src/accounts/usernames.ts.
 */

import type { FastifyInstance } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { chooseUsername, UsernameRefused, type UsernameRefusal } from './usernames.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
}

/** The status each refusal is answered with: a name that can never be anybody's is a bad
 *  request; one that is somebody's, or a change asked too soon, is a conflict. */
const STATUS: Record<UsernameRefusal, number> = {
  bad_shape: 400,
  reserved: 400,
  offensive: 400,
  looks_like_address: 400,
  taken: 409,
  recently_used: 409,
  too_soon: 409,
};

export function registerUsernameRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache } = deps;

  app.post(
    '/v1/account/username',
    {
      preHandler: requireSession(db, cache),
      config: { rateLimit: { max: 20, timeWindow: '1 hour' } },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['username'],
          properties: { username: { type: 'string', minLength: 1, maxLength: 32 } },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { username } = request.body as { username: string };
      try {
        const chosen = await chooseUsername(db, accountId, username);
        if (chosen.changed) request.log.info({ accountId }, 'username chosen');
        return { username: chosen.username };
      } catch (error) {
        if (error instanceof UsernameRefused) {
          return reply.code(STATUS[error.code]).send({
            error: error.code,
            ...(error.until === null ? {} : { until: error.until.toISOString() }),
          });
        }
        throw error;
      }
    },
  );
}
