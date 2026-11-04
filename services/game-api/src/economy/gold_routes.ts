/**
 * Gold over the wire: the balance, and the quartermaster.
 *
 * As with spending the token, the account comes from the session and never from the request,
 * and each act carries an idempotency key the client mints, scoped here by account and act so
 * a player can only ever collide with their own earlier requests.
 */

import type { FastifyInstance } from 'fastify';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import type { Catalogue } from '../content/catalogue.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { buy, GoldRefused, goldOf, repairForGold, sell } from './gold.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly catalogue: Catalogue;
}

const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
};

const KEYED = {
  type: 'object',
  required: ['idempotency-key'],
  properties: { 'idempotency-key': UUID },
};

const CODES: Record<string, number> = {
  too_poor: 402,
  not_for_sale: 404,
  no_room: 409,
  not_in_stash: 409,
  not_bought: 409,
  nothing_to_repair: 409,
  high_tier_is_coin: 409,
  kit: 409,
};

export function registerGoldRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, catalogue } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  app.get(
    '/v1/gold',
    {
      ...authenticated,
      schema: { querystring: { type: 'object', additionalProperties: false, properties: {} } },
    },
    async (request) => ({ gold: await goldOf(db, accountOf(request)) }),
  );

  /** What the quartermaster sells, and for how much. Content, not a balance. */
  app.get('/v1/store', { ...authenticated }, async () => ({ offers: catalogue.store }));

  app.post(
    '/v1/store/buy',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        headers: KEYED,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['definition'],
          properties: { definition: { type: 'string', maxLength: 64 } },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { definition } = request.body as { definition: string };
      const key = (request.headers as Record<string, string>)['idempotency-key'];
      try {
        const bought = await buy(db, catalogue, accountId, definition, `${accountId}:buy:${key}`);
        return reply.code(bought.duplicate ? 200 : 201).send(bought);
      } catch (error) {
        if (error instanceof GoldRefused) {
          return reply.code(CODES[error.refusal] ?? 409).send({ error: error.refusal });
        }
        throw error;
      }
    },
  );

  app.post(
    '/v1/store/sell',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        headers: KEYED,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['itemId'],
          properties: { itemId: UUID },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { itemId } = request.body as { itemId: string };
      const key = (request.headers as Record<string, string>)['idempotency-key'];
      try {
        const sold = await sell(db, catalogue, accountId, itemId, `${accountId}:sell:${key}`);
        return reply.send(sold);
      } catch (error) {
        if (error instanceof GoldRefused) {
          return reply.code(CODES[error.refusal] ?? 409).send({ error: error.refusal });
        }
        throw error;
      }
    },
  );

  /** The basic repair, for gold: anything below Epic. Decision 0040. */
  app.post(
    '/v1/store/repair',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        headers: KEYED,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['itemId'],
          properties: { itemId: UUID },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { itemId } = request.body as { itemId: string };
      const key = (request.headers as Record<string, string>)['idempotency-key'];
      try {
        const mended = await repairForGold(
          db,
          catalogue,
          accountId,
          itemId,
          `${accountId}:repair:${key}`,
        );
        return reply.send(mended);
      } catch (error) {
        if (error instanceof GoldRefused) {
          return reply.code(CODES[error.refusal] ?? 409).send({ error: error.refusal });
        }
        throw error;
      }
    },
  );
}
