/**
 * Parties in the menu (decision 0056): who a player goes down with, invitations by name, and
 * leaving. Asked again every few seconds by the menu while it is open, rather than pushed: a
 * party changes rarely, and polling needs nothing the service does not already have.
 */

import type { FastifyInstance, FastifyReply } from 'fastify';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import {
  answer,
  invitationsFor,
  invite,
  leave,
  partyOf,
  PartyRefused,
  type Named,
  type Party,
} from './parties.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
}

const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
} as const;

const STATUS: Record<PartyRefused['code'], number> = {
  no_such_player: 404,
  yourself: 409,
  already_together: 409,
  party_full: 409,
  already_invited: 409,
  no_such_invite: 404,
  not_in_a_party: 409,
  cannot_invite: 409,
};

/** Somebody as the menu shows them: their name and their skulls, never more. */
function named(person: Named): Record<string, unknown> {
  return {
    account_id: person.accountId,
    username: person.username,
    skulls: { red: person.red, purple: person.purple },
  };
}

function shownParty(party: Party | null): Record<string, unknown> | null {
  if (party === null) return null;
  return { id: party.id, leader: party.leader, members: party.members.map(named) };
}

export function registerPartyRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  async function refusing<T>(reply: FastifyReply, work: () => Promise<T>): Promise<T | undefined> {
    try {
      return await work();
    } catch (error) {
      if (error instanceof PartyRefused) {
        await reply.code(STATUS[error.code]).send({ error: error.code });
        return undefined;
      }
      throw error;
    }
  }

  /** The player's party, if any, and the invitations waiting for their answer. */
  app.get(
    '/v1/party',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: { querystring: { type: 'object', additionalProperties: false, properties: {} } },
    },
    async (request) => {
      const accountId = accountOf(request);
      return {
        party: shownParty(await partyOf(db, accountId)),
        invitations: (await invitationsFor(db, accountId)).map((invitation) => ({
          id: invitation.id,
          from: named(invitation.from),
          expires_at: invitation.expiresAt,
        })),
      };
    },
  );

  /** Invites the player called [username] to the party, making one if there is none. */
  app.post(
    '/v1/party/invites',
    {
      ...authenticated,
      config: { rateLimit: { max: 20, timeWindow: '1 minute' } },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['username'],
          properties: { username: { type: 'string', minLength: 3, maxLength: 16 } },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { username } = request.body as { username: string };
      return refusing(reply, async () => {
        const id = await invite(db, accountId, username);
        return reply
          .code(201)
          .send({ invitation: id, party: shownParty(await partyOf(db, accountId)) });
      });
    },
  );

  for (const [path, accepted] of [
    ['accept', true],
    ['decline', false],
  ] as [string, boolean][]) {
    /** Answers an invitation: accepted, the player leaves any party they were in and joins. */
    app.post(
      `/v1/party/invites/:inviteId/${path}`,
      {
        ...authenticated,
        config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
        schema: {
          params: {
            type: 'object',
            additionalProperties: false,
            required: ['inviteId'],
            properties: { inviteId: UUID },
          },
          body: { type: ['object', 'null'], additionalProperties: false, properties: {} },
        },
      },
      async (request, reply) => {
        const accountId = accountOf(request);
        const { inviteId } = request.params as { inviteId: string };
        return refusing(reply, async () => ({
          party: shownParty(await answer(db, accountId, inviteId, accepted)),
        }));
      },
    );
  }

  /** Leaves the party. A party left with one member ends. */
  app.post(
    '/v1/party/leave',
    {
      ...authenticated,
      config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
      schema: { body: { type: ['object', 'null'], additionalProperties: false, properties: {} } },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      return refusing(reply, async () => {
        await leave(db, accountId);
        return reply.code(204).send();
      });
    },
  );
}
