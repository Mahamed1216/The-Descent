import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['test/**/*.test.ts'],
    // The chain suite needs a running Anvil and the built contracts; `npm run test:chain` runs it.
    exclude: ['test/chain/**', 'node_modules/**'],
    // One file at a time. Every suite shares one PostgreSQL database and
    // truncates it between tests, so running them in parallel would have them
    // deleting each other's rows. The suite is small and the database is
    // local; correctness is worth more here than the seconds it saves.
    fileParallelism: false,
    // Generous, because the first run has to pull and start containers.
    testTimeout: 20_000,
    hookTimeout: 60_000,
  },
});
