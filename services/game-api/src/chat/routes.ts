/**
 * Talking in the dark (decision 0057): the player's own block list, kept in the menu. What is
 * said never passes through here; instance servers carry it, and speak to the service only for
 * the words to filter, and to block and report (see `instances/routes.ts`).
 */

import type { FastifyInstance, FastifyReply } from 'fastify';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { blockByName, blocksOf, ChatRefused, unblock } from './chat.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
}

const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
} as const;

const STATUS: Record<ChatRefused['code'], number> = {
  no_such_player: 404,
  yourself: 409,
  not_met: 404,
};

export function registerChatRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  async function refusing<T>(reply: FastifyReply, work: () => Promise<T>): Promise<T | undefined> {
    try {
      return await work();
    } catch (error) {
      if (error instanceof ChatRefused) {
        await reply.code(STATUS[error.code]).send({ error: error.code });
        return undefined;
      }
      throw error;
    }
  }

  /** Whom the player has blocked, by name. */
  app.get(
    '/v1/blocks',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: { querystring: { type: 'object', additionalProperties: false, properties: {} } },
    },
    async (request) => ({
      blocked: (await blocksOf(db, accountOf(request))).map((each) => ({
        account_id: each.accountId,
        username: each.username,
      })),
    }),
  );

  /** Blocks the player called [username]: never heard or read by this player again. */
  app.post(
    '/v1/blocks',
    {
      ...authenticated,
      config: { rateLimit: { max: 20, timeWindow: '1 minute' } },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['username'],
          properties: { username: { type: 'string', minLength: 3, maxLength: 16 } },
        },
      },
    },
    async (request, reply) => {
      const { username } = request.body as { username: string };
      return refusing(reply, async () => {
        const blocked = await blockByName(db, accountOf(request), username);
        return reply.code(201).send({ account_id: blocked });
      });
    },
  );

  /** Stops blocking the account [accountId]. Takes effect in the next instance. */
  app.post(
    '/v1/blocks/:accountId/unblock',
    {
      ...authenticated,
      config: { rateLimit: { max: 20, timeWindow: '1 minute' } },
      schema: {
        params: {
          type: 'object',
          additionalProperties: false,
          required: ['accountId'],
          properties: { accountId: UUID },
        },
        body: { type: ['object', 'null'], additionalProperties: false, properties: {} },
      },
    },
    async (request, reply) => {
      const { accountId } = request.params as { accountId: string };
      await unblock(db, accountOf(request), accountId);
      return reply.code(204).send();
    },
  );
}
