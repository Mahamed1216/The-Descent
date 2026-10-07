/**
 * The deposit indexer's process (decisions 0048 and 0050): `npm run indexer`.
 *
 * A worker of its own, apart from the API. It holds no secret and can move no token: it reads the
 * chain and writes the ledger's mirror of it. One runs per chain and token. A second started
 * beside it waits on the first's lock, so a restart or a deploy never has two reading at once;
 * and even if two ever did, a deposit is credited once (see src/chain/indexer.ts).
 *
 * It stops, and stays stopped, if the chain ever rewrites a block it had read past. That should
 * never happen below the finalized block, and if it does a person needs to look before anything
 * is credited on top of it. Every other failure, such as a slow or missing RPC, is retried.
 *
 * Once caught up, every `RECONCILE_EVERY_MS` it checks the books against the chain at its cursor
 * (src/chain/reconcile.ts), and pauses withdrawals on any difference.
 */

import { getAddress } from 'viem';
import { loadIndexerConfig } from './config.js';
import { createPool } from './db.js';
import { chainError, connectChain } from './chain/client.js';
import { ChainRewritten, indexOnce, type IndexerSettings } from './chain/indexer.js';
import { describeReconciliation, reconcileOnce } from './chain/reconcile.js';

/** Longest wait between tries after a failure. */
const MOST_BACKOFF_MS = 60_000;

function log(level: 'info' | 'warn' | 'error', message: string, fields: object = {}): void {
  console.log(JSON.stringify({ level, time: new Date().toISOString(), message, ...fields }));
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function main(): Promise<void> {
  const config = loadIndexerConfig();
  const db = createPool(config);
  const chain = connectChain({ ...config, tokenAddress: config.tokenAddress });
  if (chain === null) throw new Error('no chain to read');
  const settings: IndexerSettings = {
    chainId: config.chainId,
    token: getAddress(config.tokenAddress),
    vault: getAddress(config.vaultAddress),
    startBlock: config.startBlock,
    creditAt: config.creditAt,
    batchBlocks: config.batchBlocks,
  };

  // Held for the life of the process, on a connection of its own.
  const holder = await db.connect();
  const lock = `indexer-process:${settings.chainId}:${settings.token.toLowerCase()}`;
  log('info', 'waiting for the indexer lock', { lock });
  await holder.query('SELECT pg_advisory_lock(hashtext($1))', [lock]);
  log('info', 'indexing', {
    chainId: settings.chainId,
    token: settings.token,
    vault: settings.vault,
    creditAt: settings.creditAt,
  });

  let stopping = false;
  for (const signal of ['SIGINT', 'SIGTERM'] as const) {
    process.on(signal, () => {
      stopping = true;
    });
  }

  // Asked for the block the books are checked at, when one is named (decision 0050).
  const second =
    config.secondRpcUrl === null
      ? null
      : connectChain({
          chainId: config.chainId,
          chainRpcUrl: config.secondRpcUrl,
          tokenAddress: null,
        });
  let lastReconciled = 0;

  let backoff = 1_000;
  while (!stopping) {
    try {
      const range = await indexOnce(db, chain, settings);
      backoff = 1_000;
      if (range !== null && (range.transfers > 0 || range.vaultEvents > 0)) {
        log('info', 'read', {
          from: range.from.toString(),
          to: range.to.toString(),
          transfers: range.transfers,
          credited: range.credited,
          vaultEvents: range.vaultEvents,
          finished: range.finished,
          settled: range.settled,
        });
      }
      if (range !== null && range.unknown > 0) {
        log('error', 'the vault did what nobody asked for; withdrawals are paused', {
          from: range.from.toString(),
          to: range.to.toString(),
          events: range.unknown,
        });
      }
      if (range?.caughtUp === true && Date.now() - lastReconciled >= config.reconcileEveryMs) {
        lastReconciled = Date.now();
        try {
          const result = await reconcileOnce(db, chain, settings, second);
          log(
            result.paused ? 'error' : 'info',
            result.paused
              ? 'the books disagree with the chain; withdrawals are paused'
              : result.ready
                ? 'the books agree with the chain'
                : 'nothing to check yet: the treasury mint is not final',
            describeReconciliation(result),
          );
        } catch (error) {
          log('warn', 'could not check the books against the chain', { error: chainError(error) });
        }
      }
      if (range === null || range.caughtUp) await sleep(config.pollMs);
    } catch (error) {
      if (error instanceof ChainRewritten) {
        log('error', 'the chain rewrote a block already read past; stopping for a person', {
          block: error.blockNumber.toString(),
          expected: error.expected,
          found: error.found,
        });
        process.exitCode = 2;
        break;
      }
      log('warn', 'a read failed; trying again', { error: chainError(error), waitMs: backoff });
      await sleep(backoff);
      backoff = Math.min(backoff * 2, MOST_BACKOFF_MS);
    }
  }

  holder.release();
  await db.end();
  log('info', 'stopped');
}

main().catch((error: unknown) => {
  log('error', 'the indexer could not start', { error: chainError(error) });
  process.exit(1);
});
