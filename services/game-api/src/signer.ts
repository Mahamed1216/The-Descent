/**
 * The signer's process (decisions 0049 and 0050): `npm run signer`.
 *
 * The one process with the vault's operator key, apart from the API, which never has it. It pays
 * approved withdrawals and burns from the vault what the sinks burnt (src/chain/signer.ts), and
 * does nothing while withdrawals are paused. One runs per chain and vault: a second started beside
 * it waits on the first's lock.
 *
 * On testnet its key is in `.env.signer`, beside `.env`, which Git ignores and which the owner
 * fills in themselves; locally, on Anvil, `SIGNER_UNLOCKED_ACCOUNT` names one of Anvil's unlocked
 * accounts and no key exists at all. It refuses to start unless that account holds the vault's
 * operator role. Nothing it logs ever includes the key.
 */

import { getAddress } from 'viem';
import { loadSignerConfig } from './config.js';
import { createPool } from './db.js';
import { chainError, connectChain } from './chain/client.js';
import { connectOperator, signOnce, type SignerSettings } from './chain/signer.js';
import { VAULT_ABI } from './chain/vault.js';
import { assetDecimals } from './economy/ledger.js';

/** Longest wait between tries after a failure. */
const MOST_BACKOFF_MS = 60_000;

function log(level: 'info' | 'warn' | 'error', message: string, fields: object = {}): void {
  console.log(JSON.stringify({ level, time: new Date().toISOString(), message, ...fields }));
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function main(): Promise<void> {
  // The shared settings, then the signer's own file with its key. Node reads both itself; a
  // value already in the environment wins, and a missing file is not an error.
  for (const file of ['.env', '.env.signer']) {
    try {
      process.loadEnvFile(file);
    } catch {
      /* not every environment has one */
    }
  }
  const config = loadSignerConfig();
  const db = createPool(config);
  const chain = connectChain(
    { chainId: config.chainId, chainRpcUrl: config.chainRpcUrl, tokenAddress: null },
    { pollingMs: 1_000 },
  );
  if (chain === null) throw new Error('no chain to send to');
  const operator = connectOperator(config.key, config.chainId, config.chainRpcUrl);
  const unit = 10n ** BigInt(await assetDecimals(db));
  const settings: SignerSettings = {
    vault: getAddress(config.vaultAddress),
    receiptTimeoutMs: 60_000,
    retryAfterMs: 60_000,
    rebroadcastAfterMs: 30_000,
    burnSettleAt: config.burnSettleAtTokens * unit,
    burnSettleEveryMs: config.burnSettleEveryHours * 3_600_000,
  };

  const role = await chain.client.readContract({
    address: settings.vault,
    abi: VAULT_ABI,
    functionName: 'OPERATOR_ROLE',
  });
  const isOperator = await chain.client.readContract({
    address: settings.vault,
    abi: VAULT_ABI,
    functionName: 'hasRole',
    args: [role, operator.address],
  });
  if (!isOperator) {
    throw new Error(`${operator.address} does not hold the vault's operator role.`);
  }

  // Held for the life of the process, on a connection of its own.
  const holder = await db.connect();
  const lock = `signer-process:${config.chainId}:${settings.vault.toLowerCase()}`;
  log('info', 'waiting for the signer lock', { lock });
  await holder.query('SELECT pg_advisory_lock(hashtext($1))', [lock]);
  log('info', 'signing releases and burns', {
    chainId: config.chainId,
    vault: settings.vault,
    operator: operator.address,
  });

  let stopping = false;
  for (const signal of ['SIGINT', 'SIGTERM'] as const) {
    process.on(signal, () => {
      stopping = true;
    });
  }

  let backoff = 1_000;
  let wasPaused = false;
  while (!stopping) {
    try {
      const pass = await signOnce(db, chain, operator, settings);
      backoff = 1_000;
      if (pass.paused !== wasPaused) {
        log(
          pass.paused ? 'warn' : 'info',
          pass.paused ? 'withdrawals paused' : 'withdrawals resumed',
        );
        wasPaused = pass.paused;
      }
      for (const id of pass.sent) log('info', 'release sent', { withdrawal: id });
      for (const id of pass.alreadyDone) log('info', 'already done on chain', { id });
      for (const id of pass.gaveUp) log('warn', 'a call never landed; it waits again', { id });
      for (const id of pass.gathered) log('info', 'burns gathered into a batch', { batch: id });
      for (const id of pass.settling) log('info', 'burn settlement sent', { batch: id });
      for (const refused of [...pass.refused, ...pass.burnsRefused]) {
        log('warn', 'the vault would refuse a call; trying later', {
          id: refused.id,
          error: refused.error,
        });
      }
      const busy = pass.sent.length + pass.settling.length + pass.alreadyDone.length;
      if (busy === 0) await sleep(config.pollMs);
    } catch (error) {
      log('warn', 'a pass failed; trying again', { error: chainError(error), waitMs: backoff });
      await sleep(backoff);
      backoff = Math.min(backoff * 2, MOST_BACKOFF_MS);
    }
  }

  holder.release();
  await db.end();
  log('info', 'stopped');
}

main().catch((error: unknown) => {
  log('error', 'the signer could not start', { error: chainError(error) });
  process.exit(1);
});
