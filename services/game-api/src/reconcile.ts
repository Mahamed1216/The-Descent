/**
 * Checks the books against the chain once (decision 0050): `npm run reconcile`.
 *
 * The indexer does this on its own every `RECONCILE_EVERY_MS`; this is for a person who wants to
 * look now, such as before resuming paused withdrawals. It reads the indexer's settings, holds no
 * secret, and sends nothing to the chain. It exits 0 when the books agree, 3 when they do not, in
 * which case it has paused withdrawals, and 1 when it could not look.
 */

import { getAddress } from 'viem';
import { loadIndexerConfig } from './config.js';
import { createPool } from './db.js';
import { chainError, connectChain } from './chain/client.js';
import { describeReconciliation, reconcileOnce } from './chain/reconcile.js';

async function main(): Promise<void> {
  try {
    process.loadEnvFile('.env');
  } catch {
    /* not every environment has one */
  }
  const config = loadIndexerConfig();
  const db = createPool(config);
  try {
    const chain = connectChain({ ...config, tokenAddress: config.tokenAddress });
    if (chain === null) throw new Error('no chain to read');
    const second =
      config.secondRpcUrl === null
        ? null
        : connectChain({
            chainId: config.chainId,
            chainRpcUrl: config.secondRpcUrl,
            tokenAddress: null,
          });
    const result = await reconcileOnce(
      db,
      chain,
      {
        chainId: config.chainId,
        token: getAddress(config.tokenAddress),
        vault: getAddress(config.vaultAddress),
        batchBlocks: config.batchBlocks,
      },
      second,
    );
    console.log(JSON.stringify(describeReconciliation(result), null, 2));
    if (result.block === null) console.log('The indexer has read nothing yet.');
    else if (!result.ready) console.log('Nothing to check yet: the treasury mint is not final.');
    else if (result.differences.length === 0) console.log('The books agree with the chain.');
    else console.log('The books disagree with the chain, and withdrawals are paused.');
    process.exitCode = result.differences.length === 0 ? 0 : 3;
  } finally {
    await db.end();
  }
}

main().catch((error: unknown) => {
  console.error(`could not check the books: ${chainError(error)}`);
  process.exit(1);
});
