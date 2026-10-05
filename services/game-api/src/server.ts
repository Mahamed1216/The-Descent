/**
 * Builds the application.
 *
 * Separated from `index.ts` so a test can stand one up against a real database
 * and a real Redis without binding a port or installing signal handlers. The
 * integration tests use this; see `test/helpers.ts`.
 */

import Fastify, { type FastifyInstance } from 'fastify';
import rateLimit from '@fastify/rate-limit';
import type { Config } from './config.js';
import type { Database } from './db.js';
import type { Cache } from './redis.js';
import { registerAuthRoutes } from './auth/routes.js';
import { registerObservability } from './observability.js';
import { registerEconomyRoutes } from './economy/routes.js';
import { registerSinkRoutes } from './economy/sink_routes.js';
import { registerRunRoutes } from './runs/routes.js';
import { registerGoldRoutes } from './economy/gold_routes.js';
import { loadCatalogue, type Catalogue } from './content/catalogue.js';
import { assetDecimals } from './economy/ledger.js';
import { loadContractBook, type ContractBook } from './contracts/book.js';
import { registerContractRoutes } from './contracts/routes.js';
import { registerCraftingRoutes } from './crafting/routes.js';

export interface BuildOptions {
  readonly config: Config;
  readonly db: Database;
  readonly cache: Cache;
  /** Supplied by tests that want content of their own. Read from
   *  `shared/schemas/` when omitted, which is what production does. */
  readonly catalogue?: Catalogue;
  /** Supplied by tests that want a board of their own. Read from `content/contracts.json`
   *  when omitted. */
  readonly contracts?: ContractBook;
}

export async function buildServer(options: BuildOptions): Promise<FastifyInstance> {
  const { config, db, cache } = options;

  const app = Fastify({
    logger: {
      level: config.logLevel,
      // A player's tokens must never reach a log file, and the easiest way to
      // be sure is to never let the header through in the first place.
      redact: {
        paths: ['req.headers.authorization', 'req.headers.cookie'],
        remove: true,
      },
    },
    // Every response carries the id its request was logged under, so a player
    // reporting a problem can hand over one string that finds it.
    genReqId: () => crypto.randomUUID(),
    requestIdHeader: false,
    // The client is on a local network or the internet; nothing sends bodies
    // this large, and accepting them is free memory pressure for an attacker.
    bodyLimit: 64 * 1024,
    trustProxy: true,
    ajv: {
      customOptions: {
        // Fastify's default is to quietly delete properties a schema does not
        // mention. Stripping is safe, but it hides the fact that a client sent
        // something nobody designed for, and this is exactly the service where
        // an unexpected field arriving is worth hearing about. Refuse instead.
        removeAdditional: false,
        // Likewise off by choice: the default turns the string "5" into the
        // number 5. Somewhere that decides what a player owns should be told
        // amounts as numbers, not talked into reading them that way.
        coerceTypes: false,
      },
    },
  });

  app.addHook('onSend', async (request, reply, payload) => {
    reply.header('x-request-id', request.id);
    return payload;
  });

  await app.register(rateLimit, {
    global: false,
    // Keyed per account once there is a session, and per address before there
    // is one. Without the account key, everyone behind one NAT shares a bucket.
    keyGenerator: (request) => request.accountId ?? request.ip,
    redis: cache,
    nameSpace: 'ratelimit:',
  });

  /**
   * One shape for every failure.
   *
   * Validation errors are answered with what was wrong, because that is a
   * client bug and hiding it helps nobody. Everything else is answered with
   * "internal", because an exception's message is written for a developer and
   * routinely names tables, columns and constraints.
   */
  app.setErrorHandler(async (error: unknown, request, reply) => {
    const failure = error as {
      validation?: unknown;
      statusCode?: number;
      code?: string;
      message?: string;
    };
    if (failure.validation !== undefined) {
      return reply.code(400).send({ error: 'invalid_request', detail: failure.message });
    }
    if (failure.statusCode !== undefined && failure.statusCode < 500) {
      return reply.code(failure.statusCode).send({ error: failure.code ?? 'request_failed' });
    }
    request.log.error({ err: error }, 'request failed');
    return reply.code(500).send({ error: 'internal' });
  });

  app.setNotFoundHandler(async (_request, reply) => reply.code(404).send({ error: 'not_found' }));

  registerObservability(app, { db, cache });
  registerAuthRoutes(app, { db, cache, config });
  registerEconomyRoutes(app, { db, cache });

  // Read once at boot rather than per request. The content is checked into the
  // repository and the asset's decimals never change; re-reading either on every
  // claim would be a file read and a query in the hot path for nothing.
  const catalogue = options.catalogue ?? (await loadCatalogue());
  const decimals = await assetDecimals(db);
  const contracts = options.contracts ?? (await loadContractBook(catalogue));
  registerRunRoutes(app, { db, cache, catalogue, contracts });
  registerSinkRoutes(app, { db, cache, catalogue, decimals });
  registerGoldRoutes(app, { db, cache, catalogue });
  registerCraftingRoutes(app, { db, cache, catalogue, decimals });
  registerContractRoutes(app, {
    db,
    cache,
    contracts,
    caps: config.contractTokenCaps,
    decimals,
  });

  return app;
}
