/**
 * The crucible over the wire. Decision 0039.
 *
 * The account comes from the session, never the request. The client says what goes in and
 * nothing else: not the recipe, not the fee, not whether it took. Each attempt carries an
 * idempotency key the client mints, so a retry after a dropped answer is told what happened
 * the first time rather than charged twice.
 */

import type { FastifyInstance } from 'fastify';
import type { Catalogue, RecipeLine } from '../content/catalogue.js';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { publicItem } from '../runs/routes.js';
import { itemsById } from '../runs/store.js';
import { craft, CraftRefused } from './craft.js';
import { reagentsOf } from './reagents.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly catalogue: Catalogue;
  readonly decimals: number;
}

const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
};

const CODES: Record<string, number> = {
  invalid_mixture: 400,
  not_enough: 409,
  no_room: 409,
  too_poor: 402,
  made_out: 409,
};

export function registerCraftingRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, catalogue, decimals } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  /** The reagents at home: what the crucible draws on beside the stash's trophies. */
  app.get('/v1/reagents', { ...authenticated }, async (request) => ({
    reagents: await reagentsOf(db, accountOf(request)),
  }));

  app.post(
    '/v1/crafting/attempt',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        headers: {
          type: 'object',
          required: ['idempotency-key'],
          properties: { 'idempotency-key': UUID },
        },
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['mixture'],
          properties: {
            mixture: {
              type: 'array',
              minItems: 1,
              maxItems: 9,
              items: {
                type: 'object',
                additionalProperties: false,
                required: ['ingredient', 'quantity'],
                properties: {
                  ingredient: { type: 'string', pattern: '^[a-z0-9_]{1,64}$' },
                  quantity: { type: 'integer', minimum: 1, maximum: 99 },
                },
              },
            },
          },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { mixture } = request.body as { mixture: RecipeLine[] };
      const key = (request.headers as Record<string, string>)['idempotency-key'] ?? '';
      try {
        const attempt = await craft(db, catalogue, decimals, accountId, mixture, key);
        return reply.code(attempt.duplicate ? 200 : 201).send({
          result: attempt.result,
          fee: attempt.fee,
          items: (await itemsById(db, attempt.itemIds)).map(publicItem),
          duplicate: attempt.duplicate,
        });
      } catch (error) {
        if (error instanceof CraftRefused) {
          return reply.code(CODES[error.refusal] ?? 409).send({ error: error.refusal });
        }
        throw error;
      }
    },
  );
}
