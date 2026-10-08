/**
 * The wallet sign-in endpoints and the page a wallet signs on (decision 0047).
 *
 * The game calls `start` or `link`, `poll`, then `finish` or `cancel`, holding the device code.
 * The page calls `challenge` and `verify`, holding only the short code. Nothing the page can call
 * hands out a session: only the device code collects one, and only the game has it.
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { FastifyInstance, FastifyReply } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import type { Config } from '../config.js';
import type { ChainAccess } from '../chain/client.js';
import { observeHolding } from '../chain/holdings.js';
import { noteMarks, originOf } from '../accounts/marks.js';
import { accountOf, issueSession, requireSession } from './sessions.js';
import {
  approveSignIn,
  cancelSignIn,
  finishSignIn,
  issueChallenge,
  pollSignIn,
  startSignIn,
  WalletRefused,
  type SignInSettings,
  type StartedSignIn,
  type WalletRefusal,
} from './wallet.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly config: Config;
  readonly chain: ChainAccess | null;
}

/** The status each refusal is answered with. */
const STATUS: Record<WalletRefusal, number> = {
  no_such_sign_in: 404,
  expired: 410,
  refused: 403,
  too_many_tries: 429,
  not_challenged: 409,
  already_signed: 409,
  not_approved: 409,
  already_finished: 409,
  bad_address: 400,
  wrong_domain: 400,
  wrong_chain: 400,
  wrong_nonce: 400,
  wrong_address: 400,
  not_the_message: 400,
  bad_signature: 401,
  wallet_taken: 409,
  account_has_wallet: 409,
  account_suspended: 403,
};

const USER_CODE = { type: 'string', pattern: '^[A-Z]{4}-[A-Z]{4}$' } as const;
const DEVICE_CODE = { type: 'string', pattern: '^[A-Za-z0-9_-]{43}$' } as const;
const NO_BODY = { type: 'object', additionalProperties: false, properties: {} } as const;

function body(required: string[], properties: Record<string, unknown>) {
  return { type: 'object', additionalProperties: false, required, properties };
}

/** Where the page's three files are, beside the service in development and in the image. */
const PAGE_DIRECTORY = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  '..',
  'public',
  'connect',
);

/**
 * The page may run only its own script and talk only to this service. It never loads anything
 * from elsewhere, so a compromised CDN or an injected tag has nothing to stand on.
 */
const PAGE_POLICY = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self'",
  // Wallets announce themselves with an icon as a data URL.
  "img-src 'self' data:",
  "connect-src 'self'",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join('; ');

/** Sends one of the wallet pages' files, under the pages' policy. The withdrawal page uses it too. */
export function sendPage(reply: FastifyReply, contentType: string, content: string): FastifyReply {
  return reply
    .header('content-type', contentType)
    .header('content-security-policy', PAGE_POLICY)
    .header('x-content-type-options', 'nosniff')
    .header('x-frame-options', 'DENY')
    .header('referrer-policy', 'no-referrer')
    .header('cache-control', 'no-store')
    .send(content);
}

export function registerWalletRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, config, chain } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };
  const settings: SignInSettings = { origin: config.publicOrigin, chainId: config.chainId };
  const page = {
    html: readFileSync(join(PAGE_DIRECTORY, 'index.html'), 'utf8'),
    script: readFileSync(join(PAGE_DIRECTORY, 'connect.js'), 'utf8'),
    style: readFileSync(join(PAGE_DIRECTORY, 'connect.css'), 'utf8'),
  };

  function started(started: StartedSignIn) {
    const page = `${config.publicOrigin}/connect`;
    return {
      device_code: started.deviceCode,
      user_code: started.userCode,
      verification_uri: page,
      verification_uri_complete: `${page}?code=${started.userCode}`,
      expires_in: started.expiresIn,
      interval: started.interval,
    };
  }

  async function refusing<T>(
    reply: FastifyReply,
    work: () => Promise<T>,
  ): Promise<T | FastifyReply> {
    try {
      return await work();
    } catch (error) {
      if (error instanceof WalletRefused) {
        return reply.code(STATUS[error.code]).send({ error: error.code });
      }
      throw error;
    }
  }

  /** A game that is not signed in asks to sign a wallet in. */
  app.post(
    '/v1/auth/wallet/start',
    { schema: { body: NO_BODY }, config: { rateLimit: { max: 20, timeWindow: '1 hour' } } },
    async (_request, reply) => reply.code(201).send(started(await startSignIn(db, null))),
  );

  /** A signed-in game asks to link a wallet to its account. */
  app.post(
    '/v1/auth/wallet/link',
    {
      ...authenticated,
      schema: { body: NO_BODY },
      config: { rateLimit: { max: 20, timeWindow: '1 hour' } },
    },
    async (request, reply) =>
      reply.code(201).send(started(await startSignIn(db, accountOf(request)))),
  );

  /** The page asks for the message a wallet is to sign. */
  app.post(
    '/v1/auth/wallet/challenge',
    {
      schema: {
        body: body(['user_code', 'address'], {
          user_code: USER_CODE,
          address: { type: 'string', pattern: '^0x[0-9a-fA-F]{40}$' },
        }),
      },
      config: { rateLimit: { max: 30, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const { user_code: userCode, address } = request.body as {
        user_code: string;
        address: string;
      };
      return refusing(reply, () => issueChallenge(db, settings, userCode, address));
    },
  );

  /** The page hands over the wallet's signature of that message. */
  app.post(
    '/v1/auth/wallet/verify',
    {
      schema: {
        body: body(['user_code', 'message', 'signature'], {
          user_code: USER_CODE,
          message: { type: 'string', minLength: 1, maxLength: 2000 },
          // An ordinary wallet's is 65 bytes; a smart wallet's (ERC-6492) can be far longer.
          signature: { type: 'string', pattern: '^0x[0-9a-fA-F]{130,16000}$' },
        }),
      },
      config: { rateLimit: { max: 30, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const { user_code, message, signature } = request.body as {
        user_code: string;
        message: string;
        signature: string;
      };
      return refusing(reply, () =>
        approveSignIn(db, chain, settings, user_code, message, signature),
      );
    },
  );

  /** The game asks whether its wallet has signed. */
  app.post(
    '/v1/auth/wallet/poll',
    {
      schema: { body: body(['device_code'], { device_code: DEVICE_CODE }) },
      config: { rateLimit: { max: 240, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const { device_code } = request.body as { device_code: string };
      return refusing(reply, () => pollSignIn(db, device_code));
    },
  );

  /**
   * The game's player confirmed the wallet it showed: the wallet is linked, or signed in with a
   * new device. Its holding is read from the chain, when there is one, so the entry rule has a
   * fresh reading to judge.
   */
  app.post(
    '/v1/auth/wallet/finish',
    {
      schema: {
        body: body(['device_code'], {
          device_code: DEVICE_CODE,
          user_agent: { type: 'string', maxLength: 200 },
        }),
      },
      config: { rateLimit: { max: 20, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const { device_code, user_agent } = request.body as {
        device_code: string;
        user_agent?: string;
      };
      return refusing(reply, async () => {
        const finished = await finishSignIn(
          db,
          device_code,
          config.refreshTokenDays,
          user_agent ?? null,
        );
        try {
          await observeHolding(db, chain, finished.wallet);
        } catch (error) {
          request.log.warn({ err: error }, 'could not read a holding at sign-in');
        }
        await noteMarks(db, config.accountMarkKey, finished.accountId, originOf(request, false));
        request.log.info(
          { accountId: finished.accountId, linked: finished.linked },
          'wallet signed in',
        );
        if (finished.refreshToken === null) {
          return { account_id: finished.accountId, wallet_address: finished.wallet, linked: true };
        }
        const session = await issueSession(cache, finished.accountId, config.accessTokenSeconds);
        return {
          account_id: finished.accountId,
          wallet_address: finished.wallet,
          linked: false,
          refresh_token: finished.refreshToken,
          access_token: session.accessToken,
          expires_in: session.expiresInSeconds,
        };
      });
    },
  );

  /** The game's player did not know the wallet it showed, or changed their mind. */
  app.post(
    '/v1/auth/wallet/cancel',
    {
      schema: { body: body(['device_code'], { device_code: DEVICE_CODE }) },
      config: { rateLimit: { max: 20, timeWindow: '10 minutes' } },
    },
    async (request, reply) => {
      const { device_code } = request.body as { device_code: string };
      await cancelSignIn(db, device_code);
      return reply.code(204).send();
    },
  );

  /**
   * Who this session is: the account, its wallet and its username, each if it has one, and the
   * skulls it carries (decision 0056), which others see beside the name.
   */
  app.get(
    '/v1/account',
    {
      ...authenticated,
      schema: { querystring: { type: 'object', additionalProperties: false, properties: {} } },
    },
    async (request) => {
      const accountId = accountOf(request);
      const { rows } = await db.query<{
        wallet_address: string | null;
        username: string | null;
        red: number;
        purple: number;
      }>(
        `SELECT wallet_address, username, red_skull_games AS red, purple_skull_games AS purple
           FROM accounts WHERE id = $1`,
        [accountId],
      );
      return {
        account_id: accountId,
        wallet_address: rows[0]?.wallet_address ?? null,
        username: rows[0]?.username ?? null,
        skulls: { red: rows[0]?.red ?? 0, purple: rows[0]?.purple ?? 0 },
      };
    },
  );

  app.get('/connect', async (_request, reply) =>
    sendPage(reply, 'text/html; charset=utf-8', page.html),
  );
  app.get('/connect.js', async (_request, reply) =>
    sendPage(reply, 'text/javascript; charset=utf-8', page.script),
  );
  app.get('/connect.css', async (_request, reply) =>
    sendPage(reply, 'text/css; charset=utf-8', page.style),
  );
}
