/**
 * The Night Market over the wire. Decision 0043.
 *
 * The account comes from the session, never the request. The client names the item, the
 * format, the price and the bid, and nothing else: not who it is, not the fee, not whether it
 * can afford it. Every act that moves tokens carries an idempotency key the client mints, so a
 * retry after a dropped answer is told what happened the first time rather than charged twice.
 */

import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { Catalogue } from '../content/catalogue.js';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { noteMarks, originOf } from '../accounts/marks.js';
import {
  buyNow,
  collect,
  createListing,
  MarketRefused,
  placeBid,
  withdraw,
  type Format,
  type ListRequest,
} from './market.js';
import { DURATIONS, MOST_PRICE } from './rules.js';
import { browse, detail, mine, pricesOf, type Filters, type Sort } from './views.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly catalogue: Catalogue;
  readonly decimals: number;
  /** The key the marks that tie accounts to one player are hashed with (decision 0044). */
  readonly accountMarkKey: string;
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

const PRICE = { type: 'integer', minimum: 1, maximum: MOST_PRICE };
const SMALL = { type: 'string', pattern: '^[0-9]{1,4}$' };

const CODES: Readonly<Record<string, number>> = {
  not_found: 404,
  not_yours: 403,
  too_poor: 402,
  related_account: 403,
  bad_price: 422,
  bad_duration: 422,
  bid_too_low: 422,
  use_buy_now: 422,
};

function refused(reply: FastifyReply, error: unknown): FastifyReply {
  if (error instanceof MarketRefused) {
    return reply.code(CODES[error.refusal] ?? 409).send({ error: error.refusal });
  }
  throw error;
}

function keyOf(headers: unknown): string {
  return (headers as Record<string, string>)['idempotency-key'] ?? '';
}

export function registerMarketRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, catalogue, decimals, accountMarkKey } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  /**
   * Notes the install and the network a trade comes from, before the trade asks whether its two
   * sides look like one player's (decision 0044).
   */
  async function noteTrader(request: FastifyRequest): Promise<string> {
    const accountId = accountOf(request);
    await noteMarks(db, accountMarkKey, accountId, originOf(request, true));
    return accountId;
  }

  /** What is for sale now, filtered and sorted. */
  app.get(
    '/v1/market/listings',
    {
      ...authenticated,
      config: { rateLimit: { max: 120, timeWindow: '1 minute' } },
      schema: {
        querystring: {
          type: 'object',
          additionalProperties: false,
          properties: {
            format: { type: 'string', enum: ['fixed', 'auction'] },
            kind: { type: 'string', pattern: '^[a-z_]{1,32}$' },
            slot: SMALL,
            rarity_min: SMALL,
            rarity_max: SMALL,
            q: { type: 'string', maxLength: 64 },
            sort: { type: 'string', enum: ['ending', 'newest', 'price_low', 'price_high'] },
            limit: SMALL,
            offset: SMALL,
          },
        },
      },
    },
    async (request) => {
      const query = request.query as Record<string, string | undefined>;
      const number = (value: string | undefined): number | undefined =>
        value === undefined ? undefined : Number(value);
      const filters: Filters = {
        ...(query['format'] === undefined ? {} : { format: query['format'] as Format }),
        ...(query['kind'] === undefined ? {} : { kind: query['kind'] }),
        ...(query['slot'] === undefined ? {} : { slot: Number(query['slot']) }),
        ...(query['rarity_min'] === undefined
          ? {}
          : { rarityMin: number(query['rarity_min']) as number }),
        ...(query['rarity_max'] === undefined
          ? {}
          : { rarityMax: number(query['rarity_max']) as number }),
        ...(query['q'] === undefined ? {} : { q: query['q'] }),
        ...(query['sort'] === undefined ? {} : { sort: query['sort'] as Sort }),
        ...(query['limit'] === undefined ? {} : { limit: Number(query['limit']) }),
        ...(query['offset'] === undefined ? {} : { offset: Number(query['offset']) }),
      };
      return { listings: await browse(db, catalogue, decimals, accountOf(request), filters) };
    },
  );

  /** One listing, with its item's history. */
  app.get(
    '/v1/market/listings/:id',
    {
      ...authenticated,
      schema: { params: { type: 'object', required: ['id'], properties: { id: UUID } } },
    },
    async (request, reply) => {
      const { id } = request.params as { id: string };
      const found = await detail(db, decimals, accountOf(request), id);
      if (found === null) return reply.code(404).send({ error: 'not_found' });
      return { listing: found };
    },
  );

  /** What a kind of item, one definition at one rarity, has sold for lately. */
  app.get(
    '/v1/market/prices',
    {
      ...authenticated,
      config: { rateLimit: { max: 120, timeWindow: '1 minute' } },
      schema: {
        querystring: {
          type: 'object',
          additionalProperties: false,
          required: ['definition', 'rarity'],
          properties: {
            definition: { type: 'string', pattern: '^[a-z0-9_]{1,64}$' },
            rarity: SMALL,
          },
        },
      },
    },
    async (request, reply) => {
      const query = request.query as { definition: string; rarity: string };
      if (!catalogue.items.has(query.definition)) {
        return reply.code(404).send({ error: 'not_found' });
      }
      return { prices: await pricesOf(db, query.definition, Number(query.rarity)) };
    },
  );

  /** Lists an item from the stash, at a fixed price or at auction. */
  app.post(
    '/v1/market/listings',
    {
      ...authenticated,
      config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
      schema: {
        headers: KEYED,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['item', 'format', 'hours'],
          properties: {
            item: UUID,
            format: { type: 'string', enum: ['fixed', 'auction'] },
            price: PRICE,
            start_bid: PRICE,
            buy_now: PRICE,
            hours: { type: 'integer', enum: [...DURATIONS] },
          },
        },
      },
    },
    async (request, reply) => {
      const body = request.body as {
        item: string;
        format: Format;
        price?: number;
        start_bid?: number;
        buy_now?: number;
        hours: number;
      };
      const listing: ListRequest = {
        itemId: body.item,
        format: body.format,
        hours: body.hours,
        ...(body.price === undefined ? {} : { price: body.price }),
        ...(body.start_bid === undefined ? {} : { startBid: body.start_bid }),
        ...(body.buy_now === undefined ? {} : { buyNow: body.buy_now }),
      };
      try {
        const made = await createListing(
          db,
          catalogue,
          await noteTrader(request),
          listing,
          keyOf(request.headers),
        );
        return reply
          .code(made.duplicate ? 200 : 201)
          .send({ listing: await detail(db, decimals, accountOf(request), made.listing.id) });
      } catch (error) {
        return refused(reply, error);
      }
    },
  );

  /** Buys a listing at its price, or an auction at its buy-now price, into the stash. */
  app.post(
    '/v1/market/listings/:id/buy',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        headers: KEYED,
        params: { type: 'object', required: ['id'], properties: { id: UUID } },
      },
    },
    async (request, reply) => {
      const { id } = request.params as { id: string };
      try {
        const bought = await buyNow(
          db,
          catalogue,
          decimals,
          await noteTrader(request),
          id,
          keyOf(request.headers),
        );
        return reply
          .code(bought.duplicate ? 200 : 201)
          .send({ listing: await detail(db, decimals, accountOf(request), bought.listing.id) });
      } catch (error) {
        return refused(reply, error);
      }
    },
  );

  /** Bids on an auction. */
  app.post(
    '/v1/market/listings/:id/bids',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        headers: KEYED,
        params: { type: 'object', required: ['id'], properties: { id: UUID } },
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['amount'],
          properties: { amount: PRICE },
        },
      },
    },
    async (request, reply) => {
      const { id } = request.params as { id: string };
      const { amount } = request.body as { amount: number };
      try {
        const bid = await placeBid(
          db,
          decimals,
          await noteTrader(request),
          id,
          amount,
          keyOf(request.headers),
        );
        return reply
          .code(bid.duplicate ? 200 : 201)
          .send({ listing: await detail(db, decimals, accountOf(request), bid.listing.id) });
      } catch (error) {
        return refused(reply, error);
      }
    },
  );

  /** Takes a listing down, while nobody has bid on it. */
  app.post(
    '/v1/market/listings/:id/withdraw',
    {
      ...authenticated,
      schema: { params: { type: 'object', required: ['id'], properties: { id: UUID } } },
    },
    async (request, reply) => {
      const { id } = request.params as { id: string };
      try {
        const taken = await withdraw(db, catalogue, await noteTrader(request), id);
        return {
          listing: await detail(db, decimals, accountOf(request), taken.listing.id),
          placed: taken.placed,
        };
      } catch (error) {
        return refused(reply, error);
      }
    },
  );

  /** The player's own listings, bids, and what waits for them to collect. */
  app.get(
    '/v1/market/mine',
    { ...authenticated, config: { rateLimit: { max: 120, timeWindow: '1 minute' } } },
    async (request) => mine(db, decimals, accountOf(request)),
  );

  /** Takes an item that waits at the market into the stash. */
  app.post(
    '/v1/market/collect',
    {
      ...authenticated,
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['item'],
          properties: { item: UUID },
        },
      },
    },
    async (request, reply) => {
      const { item } = request.body as { item: string };
      try {
        await collect(db, catalogue, decimals, await noteTrader(request), item);
        return { collected: item };
      } catch (error) {
        return refused(reply, error);
      }
    },
  );
}
