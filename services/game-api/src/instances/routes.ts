/**
 * Playing online with others (decision 0054): PLAY, and what instance servers report back.
 */

import type { FastifyInstance } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import type { ChainAccess } from '../chain/client.js';
import { refreshHolding } from '../chain/holdings.js';
import { mayPlay, type EntryPolicy } from '../economy/entry.js';
import { noteMarks, originOf } from '../accounts/marks.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import type { Launcher } from './launcher.js';
import {
  play,
  PlayRefused,
  takeEvents,
  type InstanceEvent,
  type InstanceRules,
} from './matchmaking.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly entry: EntryPolicy;
  readonly chain: ChainAccess | null;
  readonly accountMarkKey: string;
  /** Null when this server runs no instances: PLAY then answers that it is unavailable. */
  readonly launcher: Launcher | null;
  readonly rules: InstanceRules | null;
}

const NO_BODY = { type: 'object', additionalProperties: false, properties: {} } as const;
/** A uuid, so a malformed id is a 400 rather than a database error. */
const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
} as const;

export function registerInstanceRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, entry, chain, accountMarkKey, launcher, rules } = deps;

  /**
   * Seats the player in an instance at once and answers where it is and the ticket that lets them
   * in. Never how many are inside. Gated as a run is: by the entry holding (decision 0014), and by
   * a name, since other players see it.
   */
  app.post(
    '/v1/play',
    {
      preHandler: requireSession(db, cache),
      config: { rateLimit: { max: 12, timeWindow: '1 minute' } },
      schema: { body: NO_BODY },
    },
    async (request, reply) => {
      if (launcher === null || rules === null) {
        return reply.code(503).send({ error: 'unavailable' });
      }
      const accountId = accountOf(request);
      await refreshHolding(db, chain, accountId);
      const entitlement = await mayPlay(db, accountId, entry);
      if (!entitlement.allowed) {
        return reply.code(403).send({ error: 'not_entitled', reason: entitlement.reason });
      }
      await noteMarks(db, accountMarkKey, accountId, originOf(request, true));
      try {
        const seat = await play(db, launcher, rules, accountId);
        request.log.info(
          { accountId, instanceId: seat.instanceId, rejoining: seat.rejoining },
          'seated in an instance',
        );
        return {
          instance_id: seat.instanceId,
          host: seat.host,
          port: seat.port,
          ticket: seat.ticket,
          rejoining: seat.rejoining,
        };
      } catch (error) {
        if (error instanceof PlayRefused) {
          return reply.code(error.code === 'needs_name' ? 409 : 503).send({ error: error.code });
        }
        throw error;
      }
    },
  );

  /**
   * What an instance server says has happened to its players, under its own credential: the
   * bearer token it was started with, which nobody else holds.
   */
  app.post(
    '/v1/instances/:instanceId/events',
    {
      config: { rateLimit: { max: 600, timeWindow: '1 minute' } },
      schema: {
        params: {
          type: 'object',
          additionalProperties: false,
          required: ['instanceId'],
          properties: { instanceId: UUID },
        },
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['events'],
          properties: {
            events: {
              type: 'array',
              maxItems: 64,
              items: {
                type: 'object',
                additionalProperties: false,
                required: ['kind'],
                properties: {
                  kind: { enum: ['joined', 'dropped', 'rejoined', 'gone', 'ended'] },
                  account_id: UUID,
                },
              },
            },
          },
        },
      },
    },
    async (request, reply) => {
      const header = request.headers.authorization ?? '';
      const token = header.startsWith('Bearer ') ? header.slice(7) : '';
      const { instanceId } = request.params as { instanceId: string };
      const { events } = request.body as {
        events: { kind: InstanceEvent['kind']; account_id?: string }[];
      };
      const taken = await takeEvents(
        db,
        instanceId,
        token,
        events.map((event) => ({
          kind: event.kind,
          ...(event.account_id === undefined ? {} : { accountId: event.account_id }),
        })),
      );
      if (!taken) return reply.code(401).send({ error: 'unauthorised' });
      return reply.code(204).send();
    },
  );
}
