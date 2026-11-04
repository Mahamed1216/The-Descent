/**
 * Spending, over the wire.
 *
 * The routes are thin on purpose: everything that decides anything lives in
 * `sinks.ts`, inside one transaction per act. What this file owns is the two
 * rules that have to hold at the boundary.
 *
 * **The account comes from the session.** Never from the body, never from a
 * path parameter. That single rule is what makes altering *another* player's
 * state impossible rather than merely hard, and it is why none of these routes
 * takes an account id at all.
 *
 * **The idempotency key comes from the client and is scoped by the server.**
 * Only the client knows whether this is a new act or a retry of one whose
 * answer it never received, so only the client can say. Deriving the key on the
 * server instead - from the item and its version, say - is the mistake that
 * looks safest and is not: a genuine retry arrives after the first call has
 * already committed, so a server-derived key would be a different key and the
 * charge would land twice.
 *
 * What the server owns is the scope. The key is prefixed with the account and
 * the sink, so a player can only ever collide with their own earlier requests.
 * An attacker can replay themselves, which is what idempotency is for, and can
 * reach nothing of anybody else's.
 *
 * The game's own hub built these keys from `Object.get_instance_id()`, which
 * Godot recycles, so a brand new item could inherit a freed one's id and have a
 * legitimate purchase refused as already-applied: the player was charged
 * nothing, got nothing, and was told they could not afford it. A key the client
 * mints fresh per action has no such failure mode.
 */

import type { FastifyInstance } from 'fastify';
import type { Catalogue } from '../content/catalogue.js';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { balanceOf, purseFor } from './ledger.js';
import {
  bind,
  dye,
  insure,
  installOrgan,
  removeOrgan,
  repair,
  reroll,
  SinkRefused,
  upgradeLight,
  wash,
  type SinkName,
  type SinkOutcome,
  type SinkRequest,
} from './sinks.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly catalogue: Catalogue;
  /** Decimals of the token, from config. Prices are whole tokens until here. */
  readonly decimals: number;
}

const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
};

/** Which refusals are the player's problem and which are a bad request. */
const CODES: Record<string, number> = {
  not_found: 404,
  not_in_stash: 409,
  wrong_kind: 409,
  nothing_to_repair: 409,
  already_insured: 409,
  no_upgrade: 409,
  out_of_rerolls: 409,
  organ_already_installed: 409,
  no_organ_installed: 409,
  insufficient_funds: 402,
  basic_repair_is_gold: 409,
  already_bound: 409,
  no_such_dye: 404,
  already_that_dye: 409,
  no_room: 409,
  kit: 409,
};

/** A body that says nothing, for every act that needs only its item. */
const NO_BODY = { type: 'object', additionalProperties: false, properties: {} };

/** A dye's body: which dye, and nothing about what it costs. Decision 0040. */
const DYE_BODY = {
  type: 'object',
  additionalProperties: false,
  required: ['dye'],
  properties: { dye: { type: 'string', pattern: '^[a-z0-9_]{1,48}$' } },
};

type Sink = (db: Database, catalogue: Catalogue, request: SinkRequest) => Promise<SinkOutcome>;

const SINKS: readonly [string, SinkName, Sink, Record<string, unknown>][] = [
  ['repair', 'repair', repair, NO_BODY],
  ['insure', 'insure', insure, NO_BODY],
  ['upgrade-light', 'light_upgrade', upgradeLight, NO_BODY],
  ['install-organ', 'organ_surgery', installOrgan, NO_BODY],
  ['remove-organ', 'organ_removal', removeOrgan, NO_BODY],
  ['reroll', 'reroll', reroll, NO_BODY],
  ['bind', 'bind', bind, NO_BODY],
  ['dye', 'dye', dye, DYE_BODY],
];

export function registerSinkRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, catalogue, decimals } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  for (const [path, name, run, body] of SINKS) {
    app.post(
      `/v1/items/:itemId/${path}`,
      {
        ...authenticated,
        config: {
          // Spending is rate limited harder than reading. A script that can
          // call these as fast as it likes is a script that can drain a wallet
          // on a bug, and nobody repairs sixty items a minute by hand.
          rateLimit: { max: 60, timeWindow: '1 minute' },
        },
        schema: {
          params: {
            type: 'object',
            additionalProperties: false,
            required: ['itemId'],
            properties: { itemId: UUID },
          },
          // The one thing the client sends, and it says nothing about value:
          // which act this is. Required, because a spend endpoint with no way
          // to recognise a retry double-charges on any dropped connection.
          headers: {
            type: 'object',
            required: ['idempotency-key'],
            properties: { 'idempotency-key': UUID },
          },
          // Declared empty rather than left open. A body naming an account, a
          // price or a rarity is then refused outright instead of silently
          // ignored, which is the difference between a client bug that is
          // noticed and one that sits there looking like it works.
          body,
        },
      },
      async (request, reply) => {
        const accountId = accountOf(request);
        const { itemId } = request.params as { itemId: string };
        const clientKey = (request.headers as Record<string, string>)['idempotency-key'];

        try {
          const outcome = await run(db, catalogue, {
            accountId,
            itemId,
            decimals,
            // Scoped, so the client's key can only collide with its own.
            idempotencyKey: `${accountId}:${name}:${clientKey}`,
            detail: (request.body ?? {}) as Record<string, unknown>,
          });

          const purse = await purseFor(db, accountId);
          return reply.send({ ...outcome, balance: await balanceOf(db, purse) });
        } catch (error) {
          if (error instanceof SinkRefused) {
            return reply
              .code(CODES[error.refusal] ?? 409)
              .send({ error: error.refusal, sink: name });
          }
          throw error;
        }
      },
    );
  }

  /** Washes an item's dye out, for nothing. Decision 0040. */
  app.post(
    '/v1/items/:itemId/wash',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        params: {
          type: 'object',
          additionalProperties: false,
          required: ['itemId'],
          properties: { itemId: UUID },
        },
        body: { type: ['object', 'null'], additionalProperties: false, properties: {} },
      },
    },
    async (request, reply) => {
      const { itemId } = request.params as { itemId: string };
      const washed = await wash(db, accountOf(request), itemId);
      return washed ? reply.send({ washed: true }) : reply.code(409).send({ error: 'no_dye' });
    },
  );
}
