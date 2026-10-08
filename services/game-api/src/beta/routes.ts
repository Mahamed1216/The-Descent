/**
 * The closed beta's door (milestone B3, decision 0064): what an account still needs to be let in,
 * accepting the terms, redeeming an invite, and the terms and privacy pages themselves.
 *
 * These are the routes a signed-in account may use before it is let in (`betaOpen`); every other
 * signed-in route answers `terms_needed` or `not_invited` until it is.
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { FastifyInstance } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import type { Config } from '../config.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { sendPage } from '../auth/wallet_routes.js';
import { acceptTerms, doorState, redeemInvite } from './beta.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly config: Config;
}

const PAGES = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'public', 'beta');

const termsBody = {
  type: 'object',
  required: ['version', 'adult'],
  additionalProperties: false,
  properties: {
    version: { type: 'string', maxLength: 40 },
    adult: { type: 'boolean' },
  },
} as const;

const redeemBody = {
  type: 'object',
  required: ['code'],
  additionalProperties: false,
  properties: { code: { type: 'string', minLength: 1, maxLength: 40 } },
} as const;

export function registerBetaRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, config } = deps;
  const open = { preHandler: requireSession(db, cache), config: { betaOpen: true } };
  // Read once, with the version and the age written in, so what is served is what was accepted.
  const page = (name: string): string =>
    readFileSync(join(PAGES, name), 'utf8')
      .replaceAll('{{version}}', config.termsVersion ?? 'none')
      .replaceAll('{{age}}', String(config.minimumAge));
  const terms = page('terms.html');
  const privacy = page('privacy.html');

  /** What this account still needs before it may play. */
  app.get('/v1/beta/status', open, async (request, reply) => {
    const state = await doorState(db, accountOf(request));
    return reply.send({
      invite_only: config.betaInviteOnly,
      invited: state.invited,
      terms_version: config.termsVersion,
      terms_needed: config.termsVersion !== null && state.termsVersion !== config.termsVersion,
      minimum_age: config.minimumAge,
      terms_url: `${config.publicOrigin}/terms`,
      privacy_url: `${config.publicOrigin}/privacy`,
    });
  });

  /**
   * The terms accepted, by the version served, by a player who says they are old enough. Any
   * other version, or no word about age, is refused: what was accepted must be what is served.
   */
  app.post(
    '/v1/beta/terms',
    {
      ...open,
      schema: { body: termsBody },
      config: { betaOpen: true, rateLimit: { max: 20, timeWindow: '1 hour' } },
    },
    async (request, reply) => {
      const body = request.body as { version: string; adult: boolean };
      if (config.termsVersion === null) return reply.code(204).send();
      if (body.version !== config.termsVersion) {
        return reply.code(409).send({ error: 'terms_changed', version: config.termsVersion });
      }
      if (!body.adult) return reply.code(403).send({ error: 'too_young' });
      await acceptTerms(db, accountOf(request), body.version);
      return reply.code(204).send();
    },
  );

  /** An invite code, redeemed once for this account. */
  app.post(
    '/v1/beta/redeem',
    {
      ...open,
      schema: { body: redeemBody },
      config: { betaOpen: true, rateLimit: { max: 10, timeWindow: '1 hour' } },
    },
    async (request, reply) => {
      const { code } = request.body as { code: string };
      const outcome = await redeemInvite(db, accountOf(request), code);
      if (outcome === 'invalid') return reply.code(400).send({ error: 'invalid_code' });
      return reply.code(204).send();
    },
  );

  /** The beta's terms, and its privacy notice: drafts until counsel has read them. */
  app.get('/terms', async (_request, reply) => sendPage(reply, 'text/html; charset=utf-8', terms));
  app.get('/privacy', async (_request, reply) =>
    sendPage(reply, 'text/html; charset=utf-8', privacy),
  );
}
