/**
 * A run, from the gate down to whatever happened at the bottom.
 *
 * This is the half of the acceptance criterion that says "the client cannot
 * manufacture loot". It cannot, because every item it ever sees came out of a
 * claim against a run this service issued, rolled from a seed this service
 * minted, bounded by a budget this service decided. The client's part is to say
 * *when* something was opened. It has never been trusted to say what was in it,
 * and now it cannot be asked.
 *
 * What a modified client can still do is lie about the journey: claim a
 * container it never walked to, or survive a fight it should have lost. It
 * gains time, not value. Closing that needs the simulation to move server-side,
 * which is Phase 11 and is written down as such in `docs/THREAT_MODEL.md`
 * rather than left as an impression that this is airtight.
 *
 * Every handler scopes by `accountOf(request)`. There is no route parameter
 * here through which one player reaches another's run, and a run belonging to
 * somebody else answers 404 rather than 403, so the API does not confirm it
 * exists.
 */

import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { Catalogue } from '../content/catalogue.js';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import type { ContractBook } from '../contracts/book.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { fallenOf, livingCharacterOf, publicCharacter } from '../characters/characters.js';
import { mayPlay, type EntryPolicy } from '../economy/entry.js';
import type { ChainAccess } from '../chain/client.js';
import { refreshHolding } from '../chain/holdings.js';
import { noteMarks, originOf } from '../accounts/marks.js';
import { settleRun, type Outcome } from './settlement.js';
import {
  ClaimRefused,
  claimSource,
  declareFloor,
  FloorRefused,
  type DeclaredSource,
} from './floors.js';
import { SafeBoxRefused, setSafeBox } from './safe_box.js';
import { InvalidPlacement, validatePlacements, STASH_HEIGHT, STASH_WIDTH } from './stash.js';
import { inTransaction } from '../db.js';
import {
  activeRun,
  CarryRefused,
  descend,
  itemsById,
  RunConflict,
  runFor,
  runItems,
  startRun,
  stashItems,
  type Run,
  type StoredItem,
} from './store.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly catalogue: Catalogue;
  readonly contracts: ContractBook | null;
  /** The key the marks that tie accounts to one player are hashed with (decision 0044). */
  readonly accountMarkKey: string;
  /** Who may play: on testnet, only an account with a wallet (decision 0014). */
  readonly entry: EntryPolicy;
  /** Where a wallet's holding is read again when the last reading is stale (decision 0047). */
  readonly chain: ChainAccess | null;
  /**
   * Whether a player's machine may drive a run itself: start it, say what its floor held, open its
   * sources and settle it. Refused on a deployed server, where runs are played in instances and
   * their servers report them (decision 0055); the suites allow it, to test what the rules decide.
   */
  readonly clientRuns: boolean;
}

/** A uuid, so a malformed id is a 400 rather than a database error. */
const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
};

/**
 * Declared rather than left open.
 *
 * An endpoint with no body schema accepts any body and ignores it, so a client
 * saying `{"depth": 40}` on a descend is answered with a cheerful 200 and no
 * descent - which reads, to whoever wrote that client, as though it worked.
 * Refusing is the difference between a client bug that is noticed and one that
 * sits there looking like it works.
 *
 * `null` is allowed alongside the empty object because a POST with no body at
 * all is a perfectly good request for "extract this run", and answering that
 * with a 400 would be refusing the correct thing in order to refuse the wrong
 * one.
 */
const NO_BODY = {
  type: ['object', 'null'],
  additionalProperties: false,
  properties: {},
};

const RUN_PARAMS = {
  type: 'object',
  additionalProperties: false,
  required: ['runId'],
  properties: { runId: UUID },
};

/**
 * What a run looks like from outside.
 *
 * The seed is not in it. It is the server's and telling the client would hand
 * back the one thing that makes claiming in a clever order worthless: a client
 * that knows the seed can derive the whole manifest and open the best container
 * first. The depth is included because the player can see how deep they are.
 */
function publicRun(run: Run): Record<string, unknown> {
  return {
    id: run.id,
    biome: run.biome,
    depth: run.depth,
    state: run.state,
    sources: run.manifestSize,
    startedAt: run.startedAt,
    expiresAt: run.expiresAt,
    // A decimal string, like every 64-bit number this API carries: a JSON number cannot hold
    // one exactly.
    layoutSeed: run.layoutSeed.toString(),
    gold: run.gold,
  };
}

export function publicItem(item: StoredItem): Record<string, unknown> {
  return {
    id: item.id,
    definition: item.definition,
    rarity: item.rarity,
    quality: item.quality,
    condition: item.condition,
    affixes: item.affixes,
    charges: item.chargesRemaining,
    rerolls: item.rerollCount,
    ...(item.serial === null ? {} : { serial: item.serial }),
    ...(item.craftedFrom === null ? {} : { craftedFrom: item.craftedFrom }),
    ...(item.bound ? { bound: true } : {}),
    ...(item.dye === null ? {} : { dye: item.dye }),
    ...(item.kitOf === null ? {} : { kitOf: item.kitOf }),
  };
}

export function registerRunRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, catalogue, contracts, accountMarkKey, entry, chain, clientRuns } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };
  // What a player's machine could once say about a run of its own: what its floor held, what it
  // opened, how it ended. Gone wherever runs are played in instances, which is what closes T5 and
  // T5a: the client is no longer asked.
  // One function, as the session guard alone is: the rate limiter keys by the account the guard
  // finds, and runs after a route's own guard only when that is a single function.
  const session = requireSession(db, cache);
  const playedByClient = {
    preHandler: async (request: FastifyRequest, reply: FastifyReply): Promise<void> => {
      if (!clientRuns) {
        await reply.code(410).send({ error: 'played_in_instances' });
        return;
      }
      await session(request, reply);
    },
  };

  /**
   * Opens a run.
   *
   * The seed, the id, the depth and the budget are all decided here. Every one
   * of them was a client value before: the seed came off the wall clock, which
   * made shopping for a floor-one Legendary a matter of restarting until one
   * turned up; the depth was incremented by the client and drives both loot
   * quality and what the floor yields; and the run id was the only thing
   * standing between a settlement and being applied twice.
   */
  app.post(
    '/v1/runs',
    {
      ...playedByClient,
      config: {
        // A run is cheap to start and expensive to have running. Tight, because
        // nobody legitimately starts more than one of these a minute.
        rateLimit: { max: 10, timeWindow: '1 minute' },
      },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['biome'],
          properties: {
            biome: { type: 'string', maxLength: 64 },
            // What the player packed: stash items, taken out and put at risk. The bag, what
            // is worn and the safe box together never hold more than this.
            carry: { type: 'array', maxItems: 96, uniqueItems: true, items: UUID },
          },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { biome, carry } = request.body as { biome: string; carry?: string[] };

      // The entry gate, checked at the one moment it means anything. Decision
      // 0014: holding the token is what buys a descent. A wallet's holding is read
      // again first if the last reading is going stale (decision 0047).
      await refreshHolding(db, chain, accountId);
      const entitlement = await mayPlay(db, accountId, entry);
      if (!entitlement.allowed) {
        return reply.code(403).send({ error: 'not_entitled', reason: entitlement.reason });
      }
      // Where the account plays from, so the market knows its owner's other accounts (decision
      // 0044). Noted only once the entry holding is shown, so empty accounts note nothing.
      await noteMarks(db, accountMarkKey, accountId, originOf(request, true));

      const config = catalogue.biomes.get(biome);
      if (config === undefined) return reply.code(404).send({ error: 'no_such_biome' });

      try {
        const run = await startRun(db, accountId, biome, config, carry ?? []);
        return reply
          .code(201)
          .send({ run: publicRun(run), items: (await runItems(db, run.id)).map(publicItem) });
      } catch (error) {
        if (error instanceof CarryRefused) {
          return reply.code(409).send({ error: 'cannot_carry', items: error.itemIds });
        }
        if (error instanceof RunConflict) {
          // Answered with the run they already have rather than only a refusal,
          // so a client that lost its connection mid-run can pick it back up.
          const open = await activeRun(db, accountId);
          return reply
            .code(409)
            .send({ error: 'run_already_open', run: open === null ? null : publicRun(open) });
        }
        throw error;
      }
    },
  );

  /** The run this player has open, if any. What a client asks on reconnecting. */
  app.get(
    '/v1/runs/current',
    {
      ...authenticated,
      schema: { querystring: { type: 'object', additionalProperties: false, properties: {} } },
    },
    async (request, reply) => {
      const run = await activeRun(db, accountOf(request));
      if (run === null) return reply.send({ run: null, items: [] });
      return reply.send({
        run: publicRun(run),
        items: (await runItems(db, run.id)).map(publicItem),
      });
    },
  );

  /**
   * Says what is on the floor the run is on, once: so many of each container, these
   * creatures, so many piles of gold. Checked against the most a floor of the biome holds and
   * kept; asked again, it answers with what was kept. Decision 0036.
   */
  app.post(
    '/v1/runs/:runId/floor',
    {
      ...playedByClient,
      config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
      schema: {
        params: RUN_PARAMS,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['sources'],
          properties: {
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
      const accountId = accountOf(request);
      const { runId } = request.params as { runId: string };
      const { sources } = request.body as { sources: DeclaredSource[] };

      const run = await runFor(db, accountId, runId);
      if (run === null) return reply.code(404).send({ error: 'not_found' });
      if (run.state !== 'active') return reply.code(409).send({ error: 'run_is_over' });
      try {
        const kept = await declareFloor(db, catalogue, run, sources);
        return reply.send({ depth: run.depth, sources: kept });
      } catch (error) {
        if (error instanceof FloorRefused) {
          return reply.code(409).send({ error: 'floor_refused', reason: error.refusal });
        }
        throw error;
      }
    },
  );

  /**
   * Opens one of the floor's loot sources.
   *
   * The client picks the index and cannot see what any index holds, so the
   * order buys it nothing: claiming every source the instant a run starts
   * yields exactly what playing properly would have yielded, only sooner.
   *
   * Idempotent by `(run_id, claim_index)`. A retry after a dropped connection
   * is otherwise a duplicated Legendary, and it is the single most valuable
   * request in the service to be able to repeat safely.
   */
  app.post(
    '/v1/runs/:runId/claims',
    {
      ...playedByClient,
      config: {
        // Generous, because a fast player genuinely opens a lot of urns, and the
        // manifest bound is the real cap. This is here to stop a script hammering
        // the database, not to pace the game.
        rateLimit: { max: 240, timeWindow: '1 minute' },
      },
      schema: {
        params: RUN_PARAMS,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['index'],
          properties: { index: { type: 'integer', minimum: 0, maximum: 4095 } },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { runId } = request.params as { runId: string };
      const { index } = request.body as { index: number };

      const run = await runFor(db, accountId, runId);
      if (run === null) return reply.code(404).send({ error: 'not_found' });
      if (run.state !== 'active') return reply.code(409).send({ error: 'run_is_over' });

      try {
        const claim = await claimSource(db, catalogue, run, index);
        return reply.code(claim.wasDuplicate ? 200 : 201).send({
          kind: claim.kind,
          items: claim.items.map(publicItem),
          gold: claim.gold,
          reagents: claim.reagents,
          duplicate: claim.wasDuplicate,
        });
      } catch (error) {
        if (error instanceof ClaimRefused) {
          return reply.code(409).send({ error: error.refusal });
        }
        throw error;
      }
    },
  );

  /** What is in the safe box. Replaces whatever was there; see `safe_box.ts`. */
  app.put(
    '/v1/runs/:runId/safe-box',
    {
      ...playedByClient,
      schema: {
        params: RUN_PARAMS,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['items'],
          properties: {
            // Four one-cell items is the most that can ever fit, so a longer
            // list is refused before any of it is read.
            items: { type: 'array', maxItems: 4, items: UUID },
          },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { runId } = request.params as { runId: string };
      const { items } = request.body as { items: string[] };

      const run = await runFor(db, accountId, runId);
      if (run === null) return reply.code(404).send({ error: 'not_found' });
      if (run.state !== 'active') return reply.code(409).send({ error: 'run_is_over' });

      try {
        return reply.send({ items: await setSafeBox(db, catalogue, accountId, runId, items) });
      } catch (error) {
        if (error instanceof SafeBoxRefused) {
          return reply.code(409).send({ error: 'safe_box_refused', reason: error.refusal });
        }
        throw error;
      }
    },
  );

  /** Going deeper. The depth is the server's, so this is the only way it moves. */
  app.post(
    '/v1/runs/:runId/descend',
    { ...playedByClient, schema: { params: RUN_PARAMS, body: NO_BODY } },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { runId } = request.params as { runId: string };

      const run = await descend(db, accountId, runId);
      if (run === null) {
        // Either it is not theirs, not there, or over. All answered alike.
        const known = await runFor(db, accountId, runId);
        if (known === null) return reply.code(404).send({ error: 'not_found' });
        return reply.code(409).send({ error: 'run_is_over' });
      }
      return reply.send({ run: publicRun(run) });
    },
  );

  for (const [path, outcome] of [
    ['extract', 'extracted'],
    ['die', 'died'],
    ['abandon', 'abandoned'],
  ] as [string, Outcome][]) {
    /**
     * Ends a run one of the three ways it can end.
     *
     * One handler for all three because they are the same question asked three
     * ways - what leaves the floor - and `settleRun` answers it. Abandoning is
     * here because the game never had a way to say it: `RunOutcome.ABANDONED`
     * exists and no production code has ever passed it, so quitting mid-run
     * settled nothing at all and the items simply stayed in limbo.
     *
     * Idempotent through the run's own state: settling a settled run writes
     * nothing and reports what it found, so a client retrying an extraction
     * after a dropped connection banks its loot once.
     */
    app.post(
      `/v1/runs/:runId/${path}`,
      {
        ...playedByClient,
        config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
        schema: { params: RUN_PARAMS, body: NO_BODY },
      },
      async (request, reply) => {
        const accountId = accountOf(request);
        const { runId } = request.params as { runId: string };

        const run = await runFor(db, accountId, runId);
        if (run === null) return reply.code(404).send({ error: 'not_found' });

        const result = await settleRun(db, catalogue, run, outcome, contracts);
        const settled = await runFor(db, accountId, runId);
        return reply.send({
          run: settled === null ? null : publicRun(settled),
          outcome: settled?.state ?? outcome,
          settlement: result,
          // Already the new stash, because the client's next screen is the hub
          // and asking for it separately is a round trip for nothing.
          stash: (await stashItems(db, accountId)).map(publicItem),
        });
      },
    );
  }

  /**
   * Something carried on the run was used up: a draught drunk, a rope climbed, a key broken
   * in a lock. Gone from the run, so extraction cannot bank it a second time. Not erased: it
   * moves to 'lost', like everything else that leaves a player.
   */
  app.post(
    '/v1/runs/:runId/use',
    {
      ...playedByClient,
      config: { rateLimit: { max: 120, timeWindow: '1 minute' } },
      schema: {
        params: RUN_PARAMS,
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['itemId'],
          properties: { itemId: UUID },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { runId } = request.params as { runId: string };
      const { itemId } = request.body as { itemId: string };
      const used = await db.query(
        `UPDATE items SET location = 'lost', run_id = NULL, updated_at = now()
          WHERE id = $1 AND account_id = $2 AND run_id = $3 AND location = 'run'
            AND EXISTS (SELECT 1 FROM runs WHERE id = $3 AND state = 'active')`,
        [itemId, accountId, runId],
      );
      if (used.rowCount === 0) return reply.code(404).send({ error: 'not_carried' });
      return reply.send({ used: itemId });
    },
  );

  /**
   * Throws an item in the stash away. Nothing in the camp catches it, so it is gone for good
   * to the player; to the service it moves to 'lost' rather than being erased.
   */
  app.post(
    '/v1/stash/discard',
    {
      ...authenticated,
      config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['itemId'],
          properties: { itemId: UUID },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { itemId } = request.body as { itemId: string };
      const thrown = await db.query(
        `UPDATE items SET location = 'lost', stash_x = NULL, stash_y = NULL, updated_at = now()
          WHERE id = $1 AND account_id = $2 AND location = 'stash'`,
        [itemId, accountId],
      );
      if (thrown.rowCount === 0) return reply.code(404).send({ error: 'not_in_stash' });
      return reply.send({ discarded: itemId });
    },
  );

  /** The stash, and the shape of the grid it sits in. */
  app.get(
    '/v1/stash',
    {
      ...authenticated,
      schema: { querystring: { type: 'object', additionalProperties: false, properties: {} } },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { rows } = await db.query<{
        id: string;
        stash_x: number;
        stash_y: number;
        rotated: boolean;
      }>(
        `SELECT id, stash_x, stash_y, rotated FROM items
          WHERE account_id = $1 AND location = 'stash'`,
        [accountId],
      );
      const placedBy = new Map(rows.map((row) => [row.id, row]));

      // The reagents at home, counted beside the stash; decision 0039.
      const wallet = await db.query<{ reagent: string; count: number }>(
        `SELECT reagent, count FROM reagent_wallets WHERE account_id = $1 AND count > 0`,
        [accountId],
      );
      // The organ fitted to the player, which is in their body rather than the stash, so a new
      // install of the game knows it too.
      const fitted = await db.query<{ installed_organ_item: string | null }>(
        `SELECT installed_organ_item FROM accounts WHERE id = $1`,
        [accountId],
      );
      const organId = fitted.rows[0]?.installed_organ_item ?? null;
      const [organ] = organId === null ? [] : await itemsById(db, [organId]);
      // The living character, and those who fell, newest first; decision 0069.
      const living = await livingCharacterOf(db, accountId);
      const fallen = await fallenOf(db, accountId);
      return reply.send({
        width: STASH_WIDTH,
        height: STASH_HEIGHT,
        installed_organ: organ === undefined ? null : publicItem(organ),
        character: living === null ? null : publicCharacter(living),
        fallen: fallen.map(publicCharacter),
        reagents: Object.fromEntries(wallet.rows.map((row) => [row.reagent, row.count])),
        items: (await stashItems(db, accountId)).map((item) => {
          const place = placedBy.get(item.id);
          return {
            ...publicItem(item),
            x: place?.stash_x ?? 0,
            y: place?.stash_y ?? 0,
            rotated: place?.rotated ?? false,
          };
        }),
      });
    },
  );

  /**
   * Rearranges the stash.
   *
   * The client proposes and the server validates. Placement is a user interface
   * problem the client already solves well; what the server owns is the part
   * that has to be right - the footprint comes from its own copy of the
   * definition, so a client cannot declare a breastplate to be one cell and fit
   * forty of them in.
   */
  app.put(
    '/v1/stash/placements',
    {
      ...authenticated,
      config: { rateLimit: { max: 120, timeWindow: '1 minute' } },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['placements'],
          properties: {
            placements: {
              type: 'array',
              maxItems: STASH_WIDTH * STASH_HEIGHT,
              items: {
                type: 'object',
                additionalProperties: false,
                required: ['itemId', 'x', 'y'],
                properties: {
                  itemId: UUID,
                  x: { type: 'integer', minimum: 0, maximum: STASH_WIDTH - 1 },
                  y: { type: 'integer', minimum: 0, maximum: STASH_HEIGHT - 1 },
                  rotated: { type: 'boolean' },
                },
              },
            },
          },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const body = request.body as {
        placements: { itemId: string; x: number; y: number; rotated?: boolean }[];
      };
      const placements = body.placements.map((placement) => ({
        itemId: placement.itemId,
        x: placement.x,
        y: placement.y,
        rotated: placement.rotated === true,
      }));

      try {
        await inTransaction(db, async (tx) => {
          await validatePlacements(tx, catalogue, accountId, placements);
          for (const placement of placements) {
            await tx.query(
              `UPDATE items SET stash_x = $2, stash_y = $3, rotated = $4, updated_at = now()
                WHERE id = $1 AND account_id = $5 AND location = 'stash'`,
              [placement.itemId, placement.x, placement.y, placement.rotated, accountId],
            );
          }
        });
      } catch (error) {
        if (error instanceof InvalidPlacement) {
          return reply
            .code(409)
            .send({ error: 'invalid_placement', reason: error.refusal, itemId: error.itemId });
        }
        throw error;
      }

      return reply.send({ placements: placements.length });
    },
  );
}
