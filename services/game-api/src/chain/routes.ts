/**
 * What the game may ask about the chain (decisions 0047 and 0048): its public details, so the
 * game ships with no chain configuration of its own, and the deposits the indexer has credited to
 * the account asking. Read-only, like everything in the service that touches the chain.
 */

import type { FastifyInstance } from 'fastify';
import type { Cache } from '../redis.js';
import type { Database } from '../db.js';
import type { Config } from '../config.js';
import { accountOf, requireSession } from '../auth/sessions.js';

interface Dependencies {
  readonly db: Database;
  readonly cache: Cache;
  readonly config: Config;
  readonly decimals: number;
}

/** The most deposits one answer lists. */
const DEPOSITS_PAGE = 50;

const NO_QUERY = { type: 'object', additionalProperties: false, properties: {} } as const;

export function registerChainRoutes(app: FastifyInstance, deps: Dependencies): void {
  const { db, cache, config, decimals } = deps;
  const authenticated = { preHandler: requireSession(db, cache) };

  /** The chain, the explorer and the contracts, all public: where to deposit, and to check it. */
  app.get('/v1/chain', { schema: { querystring: NO_QUERY } }, async () => ({
    chain_id: config.chainId,
    explorer: config.explorerUrl,
    token: config.tokenAddress,
    vault: config.vaultAddress,
    decimals,
  }));

  /** The deposits credited to this account, newest first, each with what the chain says of it. */
  app.get(
    '/v1/wallet/deposits',
    { ...authenticated, schema: { querystring: NO_QUERY } },
    async (request) => {
      const { rows } = await db.query<{
        tx_hash: string;
        log_index: number;
        block_number: string;
        amount: string;
        from_address: string;
        observed_at: Date;
      }>(
        `SELECT tx_hash, log_index, block_number::text, amount::text, from_address, observed_at
           FROM chain_events
          WHERE account_id = $1 AND kind = 'deposit'
          ORDER BY block_number DESC, log_index DESC
          LIMIT $2`,
        [accountOf(request), DEPOSITS_PAGE],
      );
      return {
        deposits: rows.map((row) => ({
          tx_hash: row.tx_hash,
          log_index: row.log_index,
          block: row.block_number,
          // Base units as a decimal string, never a JSON number.
          amount: row.amount,
          from: row.from_address,
          credited_at: row.observed_at.toISOString(),
          explorer_url:
            config.explorerUrl === null ? null : `${config.explorerUrl}/tx/${row.tx_hash}`,
        })),
      };
    },
  );
}
