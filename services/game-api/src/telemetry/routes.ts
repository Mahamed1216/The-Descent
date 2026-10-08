/**
 * Where a game that was told yes sends its telemetry and crash reports, and asks for them to be
 * forgotten (milestone 12c, decision 0063). No session is asked for or read: what is sent is the
 * random id's, nobody's.
 */

import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { Database } from '../db.js';
import { BUILD_HEADER } from '../client_build.js';
import {
  BATCH_MOST,
  eventProblem,
  eventTime,
  forgetInstall,
  keepCrash,
  keepEvents,
  type EventKind,
  type TelemetryEvent,
} from './telemetry.js';

interface Dependencies {
  readonly db: Database;
}

const INSTALL = { type: 'string', pattern: '^[0-9a-f]{32}$' } as const;
const BUILD = { type: 'string', pattern: '^[0-9]{1,4}\\.[0-9]{1,4}\\.[0-9]{1,4}$' } as const;

const eventsBody = {
  type: 'object',
  required: ['install', 'build', 'events'],
  additionalProperties: false,
  properties: {
    install: INSTALL,
    build: BUILD,
    events: {
      type: 'array',
      minItems: 1,
      maxItems: BATCH_MOST,
      items: {
        type: 'object',
        required: ['kind', 'at', 'data'],
        additionalProperties: false,
        properties: {
          kind: { type: 'string', enum: ['session', 'run', 'performance', 'error'] },
          at: { type: 'string', maxLength: 40 },
          data: { type: 'object', maxProperties: 8 },
        },
      },
    },
  },
} as const;

const crashBody = {
  type: 'object',
  required: ['install', 'build', 'platform', 'at', 'summary', 'log_tail'],
  additionalProperties: false,
  properties: {
    install: INSTALL,
    build: BUILD,
    platform: { type: 'string', enum: ['windows', 'linux', 'macos', 'other'] },
    at: { type: 'string', maxLength: 40 },
    summary: { type: 'string', maxLength: 500 },
    log_tail: { type: 'string', maxLength: 20000 },
  },
} as const;

const installParams = {
  type: 'object',
  required: ['install'],
  additionalProperties: false,
  properties: { install: INSTALL },
} as const;

/**
 * Refuses a batch whose build is not the build that sent it: a game names itself in the header
 * too (decision 0061), and the two disagreeing is a client lying about one of them.
 */
async function sameBuild(request: FastifyRequest, reply: FastifyReply): Promise<void> {
  const named = request.headers[BUILD_HEADER];
  const body = request.body as { build?: unknown } | undefined;
  if (typeof named === 'string' && body?.build !== undefined && body.build !== named) {
    await reply.code(400).send({ error: 'invalid_request', detail: 'build' });
  }
}

export function registerTelemetryRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db } = deps;

  /** A batch of events, refused whole if any one carries what is not listed for its kind. */
  app.post(
    '/v1/telemetry',
    {
      schema: { body: eventsBody },
      preValidation: sameBuild,
      config: { rateLimit: { max: 30, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const body = request.body as { install: string; build: string; events: TelemetryEvent[] };
      const kept: { kind: EventKind; at: Date; data: Record<string, unknown> }[] = [];
      for (const event of body.events) {
        const problem = eventProblem(event);
        if (problem !== null)
          return reply.code(400).send({ error: 'invalid_event', detail: problem });
        const at = eventTime(event.at);
        if (at === null) return reply.code(400).send({ error: 'invalid_event', detail: 'at' });
        kept.push({ kind: event.kind, at, data: event.data });
      }
      await keepEvents(db, body.install, body.build, kept);
      return reply.code(204).send();
    },
  );

  /** A crash report: what the game saw, and the scrubbed end of its log. */
  app.post(
    '/v1/telemetry/crash',
    {
      schema: { body: crashBody },
      preValidation: sameBuild,
      config: { rateLimit: { max: 10, timeWindow: '1 hour' } },
    },
    async (request, reply) => {
      const body = request.body as {
        install: string;
        build: string;
        platform: string;
        at: string;
        summary: string;
        log_tail: string;
      };
      const at = eventTime(body.at);
      if (at === null) return reply.code(400).send({ error: 'invalid_event', detail: 'at' });
      await keepCrash(db, {
        install: body.install,
        build: body.build,
        platform: body.platform,
        at,
        summary: body.summary,
        logTail: body.log_tail,
      });
      return reply.code(204).send();
    },
  );

  /**
   * Forgets everything a game sent, when its player asks. The id is a random 128 bits only that
   * game knows, so holding it is the right to ask. The same answer whether there was anything.
   */
  app.delete(
    '/v1/telemetry/:install',
    {
      schema: { params: installParams },
      config: { rateLimit: { max: 10, timeWindow: '1 hour' } },
    },
    async (request, reply) => {
      const { install } = request.params as { install: string };
      await forgetInstall(db, install);
      return reply.code(204).send();
    },
  );
}
