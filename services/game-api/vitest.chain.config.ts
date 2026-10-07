import { defineConfig } from 'vitest/config';

/**
 * The chain suite: what the service reads from a chain, against a real one (decision 0047).
 *
 * Kept out of `npm test`, which needs no chain, as `CLAUDE.md` asks of everything core. This one
 * needs a local Anvil with short epochs and the contracts built:
 *   ../../tools/foundry/anvil.exe --slots-in-an-epoch 1     (from contracts/, or anywhere)
 *   ../../tools/foundry/forge.exe build                     (in contracts/)
 *   npm run test:chain
 * Anvil's address is CHAIN_TEST_RPC, http://127.0.0.1:8545 when unset.
 */
export default defineConfig({
  test: {
    include: ['test/chain/**/*.test.ts'],
    fileParallelism: false,
    testTimeout: 30_000,
    hookTimeout: 60_000,
  },
});
