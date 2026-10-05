/**
 * The contract board over the wire: what is on it, how far this player has come, and
 * collecting what they finished.
 *
 * The account always comes from the session. Collecting is idempotent through the contract
 * itself (one account, one contract, one period, collected once), so a retry after a dropped
 * answer is told what happened the first time rather than paid twice.
 */

import type { FastifyInstance } from 'fastify';
import type { Database } from '../db.js';
import type { Cache } from '../redis.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { targetOf, type Cadence, type Contract, type ContractBook } from './book.js';
import { boardFor, endOfPeriod, periodOf, turnsOver } from './board.js';
import { allowanceFor, collect, ContractRefused, type TokenCaps } from './payout.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly contracts: ContractBook;
  readonly caps: TokenCaps;
  readonly decimals: number;
}

const CODES: Record<string, number> = {
  not_found: 404,
  not_complete: 409,
  expired: 410,
  unfunded: 409,
  account_cap: 409,
  treasury_cap: 409,
  treasury_empty: 409,
};

interface ProgressRow {
  contract: string;
  period: string;
  progress: number;
  completed: boolean;
  collected: boolean;
}

const DAY_MS = 24 * 60 * 60 * 1000;

export function registerContractRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, contracts, caps, decimals } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  /** Today's board, this week's, anything finished earlier and not yet collected, and what
   *  today's token caps still allow. */
  app.get('/v1/contracts', { ...authenticated }, async (request) => {
    const accountId = accountOf(request);
    const now = new Date();
    const { rows } = await db.query<ProgressRow>(
      `SELECT contract, period, progress,
              completed_at IS NOT NULL AS completed, collected_at IS NOT NULL AS collected
         FROM contract_progress
        WHERE account_id = $1 AND (period = ANY($2::text[]) OR
              (completed_at IS NOT NULL AND collected_at IS NULL))`,
      [accountId, [periodOf('daily', now), periodOf('weekly', now)]],
    );
    const mine = new Map(rows.map((row) => [`${row.contract}@${row.period}`, row]));
    const view = (contract: Contract, period: string) => {
      const row = mine.get(`${contract.id}@${period}`);
      return {
        id: contract.id,
        title: contract.title,
        text: contract.text,
        cadence: contract.cadence,
        tier: contract.tier,
        period,
        goal: contract.goal,
        target: targetOf(contract.goal),
        progress: row?.progress ?? 0,
        completed: row?.completed ?? false,
        collected: row?.collected ?? false,
        reward: contract.reward,
      };
    };
    const board = (cadence: Cadence) => {
      const period = periodOf(cadence, now);
      return {
        period,
        turnsOver: turnsOver(cadence, now).toISOString(),
        contracts: boardFor(contracts, cadence, period).map((contract) => view(contract, period)),
      };
    };
    const current = new Set([periodOf('daily', now), periodOf('weekly', now)]);
    const owed = rows
      .filter((row) => row.completed && !row.collected && !current.has(row.period))
      .filter((row) => {
        const end = endOfPeriod(row.period);
        return end !== null && now.getTime() <= end.getTime() + contracts.graceDays * DAY_MS;
      })
      .flatMap((row) => {
        const contract = contracts.contracts.get(row.contract);
        return contract === undefined ? [] : [view(contract, row.period)];
      });
    return {
      daily: board('daily'),
      weekly: board('weekly'),
      owed,
      tokens: await allowanceFor(db, caps, decimals, accountId),
    };
  });

  app.post(
    '/v1/contracts/collect',
    {
      ...authenticated,
      config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
      schema: {
        body: {
          type: 'object',
          additionalProperties: false,
          required: ['contract', 'period'],
          properties: {
            contract: { type: 'string', pattern: '^[a-z0-9_]{1,48}$' },
            period: { type: 'string', pattern: '^[0-9]{4}-(W[0-9]{2}|[0-9]{2}-[0-9]{2})$' },
          },
        },
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { contract, period } = request.body as { contract: string; period: string };
      try {
        const collected = await collect(db, contracts, caps, decimals, accountId, contract, period);
        return reply.code(collected.duplicate ? 200 : 201).send(collected);
      } catch (error) {
        if (error instanceof ContractRefused) {
          return reply.code(CODES[error.refusal] ?? 409).send({ error: error.refusal });
        }
        throw error;
      }
    },
  );
}
