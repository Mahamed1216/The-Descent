/**
 * Making a character (decision 0069). The camp asks when there is no living character: the
 * service makes it of the class chosen and mints its kit into the stash, and the game reads both
 * back with the stash (`GET /v1/stash` answers the living character and the fallen).
 */

import type { FastifyInstance } from 'fastify';
import type { Catalogue } from '../content/catalogue.js';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import {
  CharacterRefused,
  makeCharacter,
  publicCharacter,
  type CharacterRefusal,
} from './characters.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly catalogue: Catalogue;
}

/** A class nobody can be is a bad request; the rest are the player's state. */
const STATUS: Record<CharacterRefusal, number> = {
  unknown_class: 400,
  not_playable: 409,
  already_living: 409,
  no_room: 409,
};

export function registerCharacterRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, catalogue } = deps;

  app.post(
    '/v1/characters',
    {
      preHandler: requireSession(db, cache),
      config: { rateLimit: { max: 30, timeWindow: '1 hour' } },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['classId'],
          properties: { classId: { type: 'string', minLength: 1, maxLength: 32 } },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { classId } = request.body as { classId: string };
      try {
        const made = await makeCharacter(db, catalogue, accountId, classId);
        request.log.info({ accountId, classId }, 'character made');
        return { character: publicCharacter(made) };
      } catch (error) {
        if (error instanceof CharacterRefused) {
          return reply.code(STATUS[error.code]).send({ error: error.code });
        }
        throw error;
      }
    },
  );
}
