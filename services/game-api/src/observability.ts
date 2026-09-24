/**
 * Health and metrics.
 *
 * `/health` answers for the process. `/ready` answers for the process *and* the
 * things it cannot work without, which is the one a load balancer should ask:
 * an instance whose database has gone away is running perfectly and can serve
 * nothing, and taking it out of rotation is the whole point of the question.
 *
 * Neither endpoint needs a session, and neither says anything a stranger should
 * not hear. "not ready" is the whole answer; which dependency is down is in the
 * logs, not in the response.
 */

import type { FastifyInstance } from 'fastify';
import { Registry, collectDefaultMetrics, Gauge, Histogram } from '@prometheus-io/client';
import type { Cache } from './redis.js';
import type { Database } from './db.js';
import { audit, supplyOf } from './economy/ledger.js';

export interface ObservabilityDeps {
  readonly db: Database;
  readonly cache: Cache;
}

export function registerObservability(app: FastifyInstance, deps: ObservabilityDeps): void {
  const registry = new Registry();
  collectDefaultMetrics({ register: registry });

  const requestDuration = new Histogram({
    name: 'http_request_duration_seconds',
    help: 'How long requests take, by route and status.',
    // Labelled by the route *pattern* rather than the path, so an id in a URL
    // cannot turn one metric into a million of them.
    labelNames: ['method', 'route', 'status'] as const,
    buckets: [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
    registers: [registry],
  });

  app.addHook('onResponse', async (request, reply) => {
    requestDuration.observe(
      {
        method: request.method,
        route: request.routeOptions.url ?? 'unmatched',
        status: String(reply.statusCode),
      },
      reply.elapsedTime / 1000,
    );
  });

  /**
   * Whether every purse still adds up to what was minted less what was burned.
   *
   * A gauge rather than a job that logs, because the thing worth knowing is not
   * "did it drift once" but "is it drifting now", and an alert wants a number
   * it can watch. One means intact.
   *
   * Collected on scrape rather than on a timer: Prometheus already asks at an
   * interval somebody chose, and a second interval inside the process is a
   * second thing to tune.
   *
   * This closes a gap worth naming. `audit()` was written in Phase 8 and had no
   * production caller at all — the integrity check that justified the ledger
   * was never actually run outside its own test.
   */
  // Registered by construction via `registers`, so neither is bound to a name:
  // nothing calls them, Prometheus collects them.
  new Gauge({
    name: 'descent_ledger_intact',
    help: 'One when every purse balance is explained by the ledger, zero when it is not.',
    registers: [registry],
    async collect() {
      try {
        this.set((await audit(deps.db)) ? 1 : 0);
      } catch {
        // Unreachable is not the same as drifted. Left at its last value rather
        // than reported as a drift, which would page somebody about the wrong
        // thing; /ready is what says the database is gone.
      }
    },
  });

  new Gauge({
    name: 'descent_tokens_circulating',
    help: 'Tokens in circulation, in whole tokens. For the supply cap in decision 0013.',
    registers: [registry],
    async collect() {
      try {
        const supply = await supplyOf(deps.db);
        // Whole tokens: a billion with eighteen decimals is 10^27, which is
        // past what a float gauge represents exactly.
        this.set(Number(BigInt(supply.circulating) / 10n ** 18n));
      } catch {
        /* see above */
      }
    },
  });

  app.get('/health', async () => ({ status: 'ok' }));

  /**
   * The same audit, as an answer rather than a metric.
   *
   * Unauthenticated, like `/v1/economy/supply`: it says nothing about any
   * account, only whether the books balance, and that is a fact anybody holding
   * the token is entitled to. The load test reads it after the storm, which is
   * the one moment drift would appear if it were going to.
   */
  app.get('/v1/economy/audit', async () => ({ consistent: await audit(deps.db) }));

  app.get('/ready', async (request, reply) => {
    try {
      await deps.db.query('SELECT 1');
      await deps.cache.ping();
      return { status: 'ready' };
    } catch (error) {
      request.log.error({ err: error }, 'readiness check failed');
      return reply.code(503).send({ status: 'not_ready' });
    }
  });

  app.get('/metrics', async (_request, reply) => {
    reply.header('content-type', registry.contentType);
    return registry.metrics();
  });
}
