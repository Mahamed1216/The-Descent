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
import { Registry, collectDefaultMetrics, Histogram } from '@prometheus-io/client';
import type { Cache } from './redis.js';
import type { Database } from './db.js';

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

  app.get('/health', async () => ({ status: 'ok' }));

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
