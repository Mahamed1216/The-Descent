/**
 * The withdrawal endpoints and the page a wallet signs one on (decision 0049).
 *
 * The game asks for a withdrawal, lists its withdrawals and follows one, holding its session. The
 * page fetches what the wallet is to sign and hands the signature back, holding only the short
 * code. Nothing the page can call names an amount or a destination: the server wrote both when
 * the game asked, and the wallet signs exactly those.
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { FastifyInstance, FastifyReply } from 'fastify';
import { getAddress } from 'viem';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import type { Config } from '../config.js';
import type { ChainAccess } from '../chain/client.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { sendPage } from '../auth/wallet_routes.js';
import {
  pausedBecause,
  publicWithdrawal,
  requestWithdrawal,
  signWithdrawal,
  todayFor,
  withdrawalChallenge,
  withdrawalOf,
  withdrawalsOf,
  WithdrawalRefused,
  WITHDRAWAL_RULES,
  type WithdrawalRefusal,
  type WithdrawalSettings,
} from './withdrawals.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly config: Config;
  readonly chain: ChainAccess | null;
  readonly decimals: number;
}

/** The status each refusal is answered with. */
const STATUS: Record<WithdrawalRefusal, number> = {
  no_vault: 503,
  withdrawals_paused: 503,
  no_wallet: 409,
  wallet_on_hold: 409,
  too_small: 400,
  over_limit: 400,
  over_daily_limit: 409,
  over_global_limit: 409,
  insufficient_funds: 402,
  no_such_withdrawal: 404,
  expired: 410,
  not_awaiting_signature: 409,
  wallet_changed: 409,
  bad_signature: 401,
  not_in_review: 409,
  already_sent: 409,
};

const UUID = {
  type: 'string',
  pattern: '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
} as const;
const USER_CODE = { type: 'string', pattern: '^[A-Z]{4}-[A-Z]{4}$' } as const;
const NO_QUERY = { type: 'object', additionalProperties: false, properties: {} } as const;

function body(required: string[], properties: Record<string, unknown>) {
  return { type: 'object', additionalProperties: false, required, properties };
}

/** Where the page's files are, beside the service in development and in the image. */
const PAGE_DIRECTORY = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  '..',
  'public',
  'withdraw',
);

export function registerWithdrawalRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, config, chain, decimals } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };
  const settings: WithdrawalSettings = {
    origin: config.publicOrigin,
    chainId: config.chainId,
    vault: config.vaultAddress === null ? null : getAddress(config.vaultAddress),
    decimals,
  };
  const links = { origin: config.publicOrigin, explorerUrl: config.explorerUrl };
  const page = {
    html: readFileSync(join(PAGE_DIRECTORY, 'index.html'), 'utf8'),
    script: readFileSync(join(PAGE_DIRECTORY, 'withdraw.js'), 'utf8'),
  };

  async function refusing<T>(
    reply: FastifyReply,
    work: () => Promise<T>,
  ): Promise<T | FastifyReply> {
    try {
      return await work();
    } catch (error) {
      if (error instanceof WithdrawalRefused) {
        return reply.code(STATUS[error.code]).send({
          error: error.code,
          ...(error.until === null ? {} : { until: error.until.toISOString() }),
        });
      }
      throw error;
    }
  }

  /** The game asks to withdraw a whole number of tokens to the account's linked wallet. */
  app.post(
    '/v1/wallet/withdrawals',
    {
      ...authenticated,
      config: { rateLimit: { max: 20, timeWindow: '1 hour' } },
      schema: {
        // A retried request finds the withdrawal it already made rather than asking twice.
        headers: {
          type: 'object',
          required: ['idempotency-key'],
          properties: { 'idempotency-key': UUID },
        },
        // Tokens as a string of digits, never a JSON number, and no destination: there is only
        // the linked wallet.
        body: body(['tokens'], { tokens: { type: 'string', pattern: '^[1-9][0-9]{0,11}$' } }),
      },
    },
    async (request, reply) => {
      const accountId = accountOf(request);
      const { tokens } = request.body as { tokens: string };
      const key = (request.headers as Record<string, string>)['idempotency-key'] ?? '';
      return refusing(reply, async () => {
        const row = await requestWithdrawal(db, settings, accountId, BigInt(tokens), key);
        request.log.info({ accountId, withdrawal: row.id }, 'withdrawal asked for');
        return reply.code(201).send(publicWithdrawal(row, links));
      });
    },
  );

  /** The account's withdrawals, newest first, with the rules and what is left of today's. */
  app.get(
    '/v1/wallet/withdrawals',
    { ...authenticated, schema: { querystring: NO_QUERY } },
    async (request) => {
      const accountId = accountOf(request);
      const today = await todayFor(db, accountId);
      return {
        withdrawals: (await withdrawalsOf(db, accountId)).map((row) =>
          publicWithdrawal(row, links),
        ),
        // Whole tokens, as strings.
        rules: {
          per_withdrawal: WITHDRAWAL_RULES.mostPerWithdrawal.toString(),
          per_day: WITHDRAWAL_RULES.mostPerAccountPerDay.toString(),
          review_above: WITHDRAWAL_RULES.reviewAbove.toString(),
          hold_hours: WITHDRAWAL_RULES.holdHours,
        },
        // Base units, as strings.
        withdrawn_today: today.withdrawnToday.toString(),
        hold_until: today.holdUntil?.toISOString() ?? null,
        available: settings.vault !== null && (await pausedBecause(db)) === null,
      };
    },
  );

  /** One of the account's withdrawals, which the game follows until it is finished. */
  app.get(
    '/v1/wallet/withdrawals/:id',
    {
      ...authenticated,
      schema: {
        params: body(['id'], { id: UUID }),
        querystring: NO_QUERY,
      },
    },
    async (request, reply) => {
      const { id } = request.params as { id: string };
      const row = await withdrawalOf(db, accountOf(request), id.toLowerCase());
      if (row === null) return reply.code(404).send({ error: 'no_such_withdrawal' });
      return publicWithdrawal(row, links);
    },
  );

  /** The page asks what the wallet is to sign for the withdrawal showing this code. */
  app.post(
    '/v1/wallet/withdrawals/challenge',
    {
      schema: { body: body(['user_code'], { user_code: USER_CODE }) },
      config: { rateLimit: { max: 30, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const { user_code: userCode } = request.body as { user_code: string };
      return refusing(reply, () => withdrawalChallenge(db, settings, userCode));
    },
  );

  /** The page hands over the linked wallet's signature of it. */
  app.post(
    '/v1/wallet/withdrawals/verify',
    {
      schema: {
        body: body(['user_code', 'signature'], {
          user_code: USER_CODE,
          // An ordinary wallet's is 65 bytes; a smart wallet's (ERC-6492) can be far longer.
          signature: { type: 'string', pattern: '^0x[0-9a-fA-F]{130,16000}$' },
        }),
      },
      config: { rateLimit: { max: 30, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const { user_code: userCode, signature } = request.body as {
        user_code: string;
        signature: string;
      };
      return refusing(reply, async () => {
        const signed = await signWithdrawal(db, chain, settings, userCode, signature);
        request.log.info({ status: signed.status }, 'withdrawal signed');
        // Only whether a person looks first, never why.
        return { status: signed.status };
      });
    },
  );

  app.get('/withdraw', async (_request, reply) =>
    sendPage(reply, 'text/html; charset=utf-8', page.html),
  );
  app.get('/withdraw.js', async (_request, reply) =>
    sendPage(reply, 'text/javascript; charset=utf-8', page.script),
  );
}
