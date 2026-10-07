/**
 * What a player may ask about their own currency.
 *
 * Read only, on purpose. Every endpoint here answers a question; none of them
 * moves anything. Spending arrives in 9d, and the reason it is not here is
 * worth writing down: pricing a repair means knowing the item's rarity, quality
 * and condition, the server does not own item rows until 9d, and taking the
 * client's word for what an item is would break the one rule this service is
 * built on. A sink that prices from client-supplied values is a sink that
 * prices whatever the client likes.
 *
 * Every balance is scoped to `accountOf(request)`. There is no parameter here
 * through which one player can read another's purse.
 */

import type { FastifyInstance } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import { accountOf, requireSession } from '../auth/sessions.js';
import { mayPlay, type EntryPolicy } from './entry.js';
import { ASSET, balanceOf, purseFor, supplyOf } from './ledger.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  /** Who may play: on testnet, only an account with a wallet (decision 0014). */
  readonly entry: EntryPolicy;
}

/** How many entries a statement returns at once. */
const PAGE = 50;

export function registerEconomyRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, entry } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  /**
   * What this player holds, and whether they are allowed to play.
   *
   * Both in one answer because the client needs both at the same moment - on
   * opening the hub - and two round trips to say "you have this much, and yes"
   * is one more than the question deserves.
   */
  app.get(
    '/v1/economy/balance',
    {
      ...authenticated,
      // No parameters at all, declared rather than assumed. A query string
      // naming an account is then refused outright instead of silently
      // ignored, which is the difference between a client bug that is noticed
      // and one that sits there looking like it works.
      schema: { querystring: { type: 'object', additionalProperties: false, properties: {} } },
    },
    async (request) => {
      const accountId = accountOf(request);
      const purseId = await purseFor(db, accountId);
      const [balance, entitlement] = await Promise.all([
        balanceOf(db, purseId),
        mayPlay(db, accountId, entry),
      ]);

      return {
        asset: ASSET,
        // A decimal string of base units, never a JSON number: a billion tokens
        // with 18 decimals is past what a double represents exactly.
        balance,
        entry: {
          allowed: entitlement.allowed,
          reason: entitlement.reason ?? null,
          held: entitlement.held,
          required: entitlement.required,
        },
      };
    },
  );

  /**
   * This account's own movements, newest first.
   *
   * The server's version of the statement the client already draws from its
   * local ledger. Scoped to the player's purse on both sides of every entry, so
   * a transfer is visible to the two people who were part of it and to nobody
   * else.
   */
  app.get(
    '/v1/economy/statement',
    {
      ...authenticated,
      schema: {
        querystring: {
          type: 'object',
          additionalProperties: false,
          properties: {
            // Text, as every query string is: the service converts nothing it is sent. An entry
            // id is a 64-bit number, so it stays text until the database reads it.
            before: { type: 'string', pattern: '^[1-9][0-9]{0,18}$' },
          },
        },
      },
    },
    async (request) => {
      const purseId = await purseFor(db, accountOf(request));
      const { before } = request.query as { before?: string };

      const { rows } = await db.query<{
        id: string;
        amount: string;
        reason: string;
        direction: string;
        created_at: Date;
      }>(
        `SELECT id::text,
                amount::text,
                reason,
                CASE WHEN destination_purse = $1 THEN 'in' ELSE 'out' END AS direction,
                created_at
           FROM ledger_entries
          WHERE (source_purse = $1 OR destination_purse = $1)
            AND ($2::bigint IS NULL OR id < $2::bigint)
          -- The table's own id, a number: plain "id" here would be the text it is selected as,
          -- which sorts "9" after "54".
          ORDER BY ledger_entries.id DESC
          LIMIT ${PAGE}`,
        [purseId, before ?? null],
      );

      return {
        entries: rows.map((row) => ({
          id: row.id,
          amount: row.amount,
          reason: row.reason,
          direction: row.direction,
          at: row.created_at.toISOString(),
        })),
      };
    },
  );

  /**
   * Supply: minted, burned, circulating, and the cap.
   *
   * Deliberately needs no session. It is a fact about the token rather than
   * about anybody's account, and "how much has been burned" is the number a
   * holder is most entitled to check without asking permission.
   */
  app.get(
    '/v1/economy/supply',
    { config: { rateLimit: { max: 60, timeWindow: '1 minute' } } },
    async () => {
      const supply = await supplyOf(db);
      return {
        asset: ASSET,
        minted: supply.minted,
        burned: supply.burned,
        circulating: supply.circulating,
        max_supply: supply.maxSupply,
      };
    },
  );
}
