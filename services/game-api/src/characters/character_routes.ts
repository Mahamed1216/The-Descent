/**
 * Making a character (decision 0069). The camp asks when there is no living character: the
 * service makes it of the class chosen and mints its kit into the stash, and the game reads both
 * back with the stash (`GET /v1/stash` answers the living character and the fallen).
 *
 * And looks (decision 0072): the one a character is made in, and up to five kept by name.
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
import {
  LookRefused,
  forgetLook,
  lookFrom,
  lookNameFrom,
  publicLook,
  saveLook,
  savedLooksOf,
} from './looks.js';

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
          properties: {
            classId: { type: 'string', minLength: 1, maxLength: 32 },
            // Held to the lists by lookFrom rather than here, so a colour the game does not
            // offer is refused by name.
            look: { type: 'object' },
          },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { classId, look: asked } = request.body as { classId: string; look?: unknown };
      const look = asked === undefined ? {} : lookFrom(catalogue.classes.looks, asked);
      if (look === null) return reply.code(400).send({ error: 'bad_look' });
      try {
        const made = await makeCharacter(db, catalogue, accountId, classId, look);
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

  /** The account's saved looks, in the order first saved, and how many it may keep. */
  app.get('/v1/looks', { preHandler: requireSession(db, cache) }, async (request) => {
    const looks = await savedLooksOf(db, accountOf(request));
    return { looks: looks.map(publicLook), mostSaved: catalogue.classes.looks.mostSaved };
  });

  /** Keeps a look by name: replacing one of that name, or added when there is room. */
  app.put(
    '/v1/looks/:name',
    {
      preHandler: requireSession(db, cache),
      config: { rateLimit: { max: 120, timeWindow: '1 hour' } },
      schema: {
        params: {
          type: 'object',
          required: ['name'],
          properties: { name: { type: 'string', minLength: 1, maxLength: 64 } },
        },
        body: {
          type: 'object',
          required: ['look'],
          properties: { look: { type: 'object' } },
        },
      },
    },
    async (request, reply) => {
      const rules = catalogue.classes.looks;
      const name = lookNameFrom(rules, (request.params as { name: string }).name);
      if (name === null) return reply.code(400).send({ error: 'bad_name' });
      const look = lookFrom(rules, (request.body as { look: unknown }).look);
      if (look === null) return reply.code(400).send({ error: 'bad_look' });
      try {
        return { look: publicLook(await saveLook(db, rules, accountOf(request), name, look)) };
      } catch (error) {
        if (error instanceof LookRefused) return reply.code(409).send({ error: error.code });
        throw error;
      }
    },
  );

  /** Forgets a look kept by name. */
  app.delete(
    '/v1/looks/:name',
    {
      preHandler: requireSession(db, cache),
      config: { rateLimit: { max: 120, timeWindow: '1 hour' } },
      schema: {
        params: {
          type: 'object',
          required: ['name'],
          properties: { name: { type: 'string', minLength: 1, maxLength: 64 } },
        },
      },
    },
    async (request, reply) => {
      const name = lookNameFrom(catalogue.classes.looks, (request.params as { name: string }).name);
      if (name === null || !(await forgetLook(db, accountOf(request), name))) {
        return reply.code(404).send({ error: 'no_such_look' });
      }
      return { forgotten: name };
    },
  );
}
