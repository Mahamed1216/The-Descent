/**
 * Playing online with others (decisions 0054 and 0055): PLAY, and what instance servers report
 * back under their own credential.
 *
 * Everything under `/v1/instances/:instanceId/` is for the instance server alone: it carries the
 * bearer token the server was started with, which no player ever holds. A player's session opens
 * none of it, so a player's machine can no longer say what a floor held, what it opened or how its
 * run ended (T5 and T5a).
 */

import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import type { Catalogue } from '../content/catalogue.js';
import type { ContractBook } from '../contracts/book.js';
import type { ChainAccess } from '../chain/client.js';
import { refreshHolding } from '../chain/holdings.js';
import { mayPlay, type EntryPolicy } from '../economy/entry.js';
import { noteMarks, originOf } from '../accounts/marks.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { publicCharacter } from '../characters/characters.js';
import { publicItem } from '../runs/routes.js';
import type { DeclaredSource } from '../runs/floors.js';
import type { Outcome } from '../runs/settlement.js';
import type { Launcher } from './launcher.js';
import { layFallenArrows, spendAmmo } from './arrows.js';
import {
  credentialOf,
  play,
  PlayRefused,
  takeEvents,
  type InstanceEvent,
  type InstanceRules,
} from './matchmaking.js';
import {
  block,
  ChatRefused,
  filteredWords,
  metIn,
  strongWords,
  report,
  type ReportedLine,
} from '../chat/chat.js';
import {
  claimInstanceSource,
  declareInstanceFloor,
  descendInstanceRun,
  dropItems,
  InstanceRefused,
  loadoutOf,
  pickUpGold,
  pickUpItem,
  settleInstanceRun,
  useItem,
  type Ending,
} from './runs.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly catalogue: Catalogue;
  readonly contracts: ContractBook | null;
  readonly entry: EntryPolicy;
  readonly chain: ChainAccess | null;
  readonly accountMarkKey: string;
  /** Null when this server runs no instances: PLAY then answers that it is unavailable. */
  readonly launcher: Launcher | null;
  readonly rules: InstanceRules | null;
}

/** A uuid, so a malformed id is a 400 rather than a database error. */
const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
} as const;

const INSTANCE_PARAMS = {
  type: 'object',
  additionalProperties: false,
  required: ['instanceId'],
  properties: { instanceId: UUID },
} as const;

const DEPTH = { type: 'integer', minimum: 1, maximum: 100 } as const;

/** A body naming the player an instance server is speaking of, and what else it says. */
function aboutPlayer(
  properties: Record<string, unknown>,
  required: readonly string[] = [],
): Record<string, unknown> {
  return {
    type: 'object',
    additionalProperties: false,
    required: ['account_id', ...required],
    properties: { account_id: UUID, ...properties },
  };
}

/** What each refusal answers with: a conflict, or nothing there to act on. */
const STATUS: Record<InstanceRefused['code'], number> = {
  no_run: 404,
  floor_refused: 409,
  floor_not_declared: 409,
  no_such_source: 404,
  already_claimed: 409,
  not_on_floor: 404,
  no_such_pile: 404,
  already_picked: 409,
  not_carried: 409,
  bound: 409,
  kit: 409,
  too_much: 409,
  no_biome_for_depth: 409,
  not_ammo: 409,
  too_many_arrows: 409,
  cannot_merge: 409,
};

/** How many arrows a bundle can be said to hold: more than any stack. Decision 0070. */
const ARROW_COUNT = { type: 'integer', minimum: 0, maximum: 99 } as const;

export function registerInstanceRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, catalogue, contracts, entry, chain, accountMarkKey, launcher, rules } = deps;

  /**
   * Seats the player in an instance at once and answers where it is and the ticket that lets them
   * in. Never how many are inside. Gated as a run is: by the entry holding (decision 0014), and by
   * a name, since other players see it. A new seat opens a run carrying what was packed out of the
   * stash, and what of it is in the safe box (decision 0055); a player going back to the instance
   * they are still in carries nothing new.
   */
  app.post(
    '/v1/play',
    {
      preHandler: requireSession(db, cache),
      config: { rateLimit: { max: 12, timeWindow: '1 minute' } },
      schema: {
        body: {
          type: ['object', 'null'],
          additionalProperties: false,
          properties: {
            carry: { type: 'array', maxItems: 96, uniqueItems: true, items: UUID },
            safe_box: { type: 'array', maxItems: 4, uniqueItems: true, items: UUID },
          },
        },
      },
    },
    async (request, reply) => {
      if (launcher === null || rules === null) {
        return reply.code(503).send({ error: 'unavailable' });
      }
      const accountId = accountOf(request);
      const body = (request.body ?? {}) as { carry?: string[]; safe_box?: string[] };
      await refreshHolding(db, chain, accountId);
      const entitlement = await mayPlay(db, accountId, entry);
      if (!entitlement.allowed) {
        return reply.code(403).send({ error: 'not_entitled', reason: entitlement.reason });
      }
      await noteMarks(db, accountMarkKey, accountId, originOf(request, true));
      try {
        const seat = await play(db, launcher, rules, accountId, catalogue, {
          carry: body.carry ?? [],
          safeBox: body.safe_box ?? [],
        });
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
          const status =
            error.code === 'needs_name' ||
            error.code === 'needs_character' ||
            error.code === 'cannot_carry' ||
            error.code === 'safe_box_too_full'
              ? 409
              : 503;
          return reply
            .code(status)
            .send({ error: error.code, ...(error.items.length > 0 ? { items: error.items } : {}) });
        }
        throw error;
      }
    },
  );

  /**
   * Takes only an instance server's own credential: the bearer token it was started with, which
   * nobody else holds. An instance that is over takes nothing more.
   */
  const instanceOnly = {
    preHandler: async (request: FastifyRequest, reply: FastifyReply) => {
      const header = request.headers.authorization ?? '';
      const token = header.startsWith('Bearer ') ? header.slice(7) : '';
      const { instanceId } = request.params as { instanceId: string };
      const known = await credentialOf(db, instanceId, token);
      if (known === 'unauthorised') return reply.code(401).send({ error: 'unauthorised' });
      if (known === 'ended') return reply.code(409).send({ error: 'instance_over' });
      return undefined;
    },
    // Our own servers, a few calls a second each at most; bounded all the same.
    config: { rateLimit: { max: 6000, timeWindow: '1 minute' } },
  };

  /** Answers a refusal as what it is, and anything else as the fault it is. */
  async function answering<T>(reply: FastifyReply, work: () => Promise<T>): Promise<T | undefined> {
    try {
      return await work();
    } catch (error) {
      if (error instanceof InstanceRefused) {
        await reply.code(STATUS[error.code]).send({
          error: error.code,
          ...(error.detail === '' ? {} : { reason: error.detail }),
        });
        return undefined;
      }
      throw error;
    }
  }

  /**
   * What an instance server says has happened to its players: in, dropped, back in, or gone; and
   * that the instance is over, which settles everything it left open.
   */
  app.post(
    '/v1/instances/:instanceId/events',
    {
      config: { rateLimit: { max: 600, timeWindow: '1 minute' } },
      schema: {
        params: INSTANCE_PARAMS,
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
        catalogue,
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

  /** What a player brings into the instance: their run, what it carries, and the organ in them. */
  app.get(
    '/v1/instances/:instanceId/players/:accountId',
    {
      ...instanceOnly,
      schema: {
        params: {
          type: 'object',
          additionalProperties: false,
          required: ['instanceId', 'accountId'],
          properties: { instanceId: UUID, accountId: UUID },
        },
      },
    },
    async (request, reply) => {
      const { instanceId, accountId } = request.params as { instanceId: string; accountId: string };
      return answering(reply, async () => {
        const loadout = await loadoutOf(db, instanceId, accountId);
        return {
          run: { id: loadout.run.id, depth: loadout.run.depth, gold: loadout.run.gold },
          items: loadout.items.map((item) => ({
            ...publicItem(item),
            ...(item.inSafeBox ? { safe_box: true } : {}),
          })),
          organ: loadout.organ === null ? null : publicItem(loadout.organ),
          username: loadout.username,
          skulls: loadout.skulls,
          blocked: loadout.blocked,
          character: loadout.character === null ? null : publicCharacter(loadout.character),
        };
      });
    },
  );

  /** The floor at a depth, as the instance server built it: kept once, checked against its biome. */
  app.post(
    '/v1/instances/:instanceId/floors',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['depth', 'sources'],
          properties: {
            depth: DEPTH,
            sources: {
              type: 'array',
              maxItems: 1024,
              items: {
                type: 'object',
                additionalProperties: false,
                required: ['kind'],
                properties: {
                  kind: { type: 'string', enum: ['container', 'creature', 'gold'] },
                  table: { type: 'string', maxLength: 64 },
                  creature: { type: 'string', maxLength: 64 },
                },
              },
            },
          },
        },
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const { depth, sources } = request.body as { depth: number; sources: DeclaredSource[] };
      return answering(reply, async () => ({
        depth,
        sources: await declareInstanceFloor(db, catalogue, instanceId, depth, sources),
      }));
    },
  );

  /** A player opened a source: what it held, made here, lying on the floor now. */
  app.post(
    '/v1/instances/:instanceId/claims',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer({ depth: DEPTH, index: { type: 'integer', minimum: 0, maximum: 4095 } }, [
          'depth',
          'index',
        ]),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string; depth: number; index: number };
      return answering(reply, async () => {
        const claim = await claimInstanceSource(
          db,
          catalogue,
          instanceId,
          body.depth,
          body.index,
          body.account_id,
        );
        return reply.code(claim.duplicate ? 200 : 201).send({
          kind: claim.kind,
          items: claim.items.map(publicItem),
          gold: claim.gold,
          pile: claim.pile,
          reagents: claim.reagents,
          duplicate: claim.duplicate,
        });
      });
    },
  );

  /** A player picked an item up off the floor. */
  app.post(
    '/v1/instances/:instanceId/pickups',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer({ item_id: UUID, into: UUID }, ['item_id']),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string; item_id: string; into?: string };
      const into = body.into === undefined ? null : { catalogue, bundle: body.into };
      return answering(reply, async () => ({
        item: publicItem(await pickUpItem(db, instanceId, body.account_id, body.item_id, into)),
      }));
    },
  );

  /**
   * A bundle of arrows a player carries holds this many now: the rest were loosed. Only ever
   * lowers the count; a bundle spent to nothing is consumed (decision 0070).
   */
  app.post(
    '/v1/instances/:instanceId/ammo',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer({ item_id: UUID, remaining: ARROW_COUNT }, ['item_id', 'remaining']),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string; item_id: string; remaining: number };
      return answering(reply, async () => {
        const left = await spendAmmo(
          db,
          catalogue,
          instanceId,
          body.account_id,
          body.item_id,
          body.remaining,
        );
        return { item: left === null ? null : publicItem(left) };
      });
    },
  );

  /**
   * Arrows a player loosed fell whole: laid on the floor, as a bundle of their own or added to one
   * lying close by, and never more than the run has loosed (decision 0070).
   */
  app.post(
    '/v1/instances/:instanceId/fallen-arrows',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer(
          {
            definition: { type: 'string', pattern: '^[a-z0-9_]{1,40}$' },
            count: { type: 'integer', minimum: 1, maximum: 20 },
            into: UUID,
          },
          ['definition', 'count'],
        ),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as {
        account_id: string;
        definition: string;
        count: number;
        into?: string;
      };
      return answering(reply, async () => ({
        item: publicItem(
          await layFallenArrows(
            db,
            catalogue,
            instanceId,
            body.account_id,
            body.definition,
            body.count,
            body.into ?? null,
          ),
        ),
      }));
    },
  );

  /** A player picked up the gold a source tipped out. */
  app.post(
    '/v1/instances/:instanceId/gold',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer({ pile: { type: 'string', maxLength: 64 } }, ['pile']),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string; pile: string };
      return answering(reply, async () => ({
        gold: await pickUpGold(db, instanceId, body.account_id, body.pile),
      }));
    },
  );

  /** A player put things down on the floor. */
  app.post(
    '/v1/instances/:instanceId/drops',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer(
          {
            item_ids: { type: 'array', minItems: 1, maxItems: 96, uniqueItems: true, items: UUID },
          },
          ['item_ids'],
        ),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string; item_ids: string[] };
      return answering(reply, async () => ({
        dropped: await dropItems(db, instanceId, body.account_id, body.item_ids),
      }));
    },
  );

  /** Something a player carried was used up. */
  app.post(
    '/v1/instances/:instanceId/uses',
    {
      ...instanceOnly,
      schema: { params: INSTANCE_PARAMS, body: aboutPlayer({ item_id: UUID }, ['item_id']) },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string; item_id: string };
      return answering(reply, async () => {
        await useItem(db, instanceId, body.account_id, body.item_id);
        return { used: body.item_id };
      });
    },
  );

  /**
   * The words chat hides (decision 0057): the slurs every line said in the instance is filtered
   * for, and the milder words the instance server passes on to each player's machine, for those
   * who choose to hide them as well.
   */
  app.get(
    '/v1/instances/:instanceId/chat-filter',
    { ...instanceOnly, schema: { params: INSTANCE_PARAMS } },
    async () => {
      const slurs = filteredWords();
      const strong = strongWords();
      return {
        offensive: slurs.anywhere,
        offensive_whole: slurs.whole,
        strong: strong.anywhere,
        strong_whole: strong.whole,
      };
    },
  );

  /** A player blocks another, met in the dark: never heard or read by them again. */
  app.post(
    '/v1/instances/:instanceId/blocks',
    {
      ...instanceOnly,
      schema: { params: INSTANCE_PARAMS, body: aboutPlayer({ blocked: UUID }, ['blocked']) },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string; blocked: string };
      if (!(await metIn(db, instanceId, body.account_id, body.blocked))) {
        return reply.code(404).send({ error: 'not_met' });
      }
      await block(db, body.account_id, body.blocked);
      return reply.code(204).send();
    },
  );

  /**
   * A player reports another, with the lines the instance server delivered to them from that player,
   * for a person to review. Kept thirty days.
   */
  app.post(
    '/v1/instances/:instanceId/reports',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer(
          {
            reported: UUID,
            reason: { type: 'string', maxLength: 200 },
            lines: {
              type: 'array',
              maxItems: 50,
              items: {
                type: 'object',
                additionalProperties: false,
                required: ['text', 'at', 'channel'],
                properties: {
                  text: { type: 'string', maxLength: 120 },
                  at: { type: 'number' },
                  channel: { enum: ['near', 'party'] },
                },
              },
            },
          },
          ['reported', 'lines'],
        ),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as {
        account_id: string;
        reported: string;
        reason?: string;
        lines: ReportedLine[];
      };
      if (!(await metIn(db, instanceId, body.account_id, body.reported))) {
        return reply.code(404).send({ error: 'not_met' });
      }
      try {
        const id = await report(
          db,
          body.account_id,
          body.reported,
          instanceId,
          body.lines,
          body.reason ?? null,
        );
        return reply.code(201).send({ report: id });
      } catch (error) {
        if (error instanceof ChatRefused) return reply.code(409).send({ error: error.code });
        throw error;
      }
    },
  );

  /** A player went a floor deeper. */
  app.post(
    '/v1/instances/:instanceId/descents',
    { ...instanceOnly, schema: { params: INSTANCE_PARAMS, body: aboutPlayer({}) } },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as { account_id: string };
      return answering(reply, async () => {
        const run = await descendInstanceRun(db, instanceId, body.account_id);
        return { depth: run.depth };
      });
    },
  );

  /**
   * A player's run ended: through the gate, or by dying, or by walking away, which is a death. A
   * death says who or what caused it. Asked again, it settles nothing more.
   */
  app.post(
    '/v1/instances/:instanceId/settlements',
    {
      ...instanceOnly,
      schema: {
        params: INSTANCE_PARAMS,
        body: aboutPlayer(
          {
            outcome: { enum: ['extracted', 'died', 'abandoned'] },
            safe_box: { type: 'array', maxItems: 4, uniqueItems: true, items: UUID },
            killer: UUID,
            creature: { type: 'string', maxLength: 64 },
            cause: { enum: ['player', 'creature', 'trap', 'abandoned', 'other'] },
            unprovoked: { type: 'boolean' },
            betrayal: { type: 'boolean' },
            ammo: {
              type: 'object',
              maxProperties: 64,
              propertyNames: UUID,
              additionalProperties: ARROW_COUNT,
            },
          },
          ['outcome'],
        ),
      },
    },
    async (request, reply) => {
      const { instanceId } = request.params as { instanceId: string };
      const body = request.body as {
        account_id: string;
        outcome: Outcome;
        safe_box?: string[];
        killer?: string;
        creature?: string;
        cause?: Ending['cause'];
        unprovoked?: boolean;
        betrayal?: boolean;
        ammo?: Record<string, number>;
      };
      return answering(reply, async () => {
        const settled = await settleInstanceRun(
          db,
          catalogue,
          contracts,
          instanceId,
          body.account_id,
          {
            outcome: body.outcome,
            safeBox: body.safe_box ?? [],
            killer: body.killer ?? null,
            creature: body.creature ?? null,
            ...(body.cause === undefined ? {} : { cause: body.cause }),
            unprovoked: body.unprovoked === true,
            betrayal: body.betrayal === true,
            ...(body.ammo === undefined ? {} : { ammo: body.ammo }),
          },
        );
        return {
          already: settled.already,
          to_stash: settled.toStash,
          no_room: settled.noRoom,
          gold_banked: settled.goldBanked,
          reagents_banked: settled.reagentsBanked,
          protected_by_relic: settled.protectedByRelic,
          contracts: settled.contracts,
          dropped: settled.droppedItems.map(publicItem),
        };
      });
    },
  );
}
