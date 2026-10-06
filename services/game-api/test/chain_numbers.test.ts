/**
 * The token on chain and the ledger off it agree on their numbers (decision 0046).
 *
 * Reconciliation (Phase 10) holds the vault's balance and the token's supply to the ledger, so
 * the cap, the treasury and the decimals must be the same in both places. They are written in
 * three files and two languages: the token's source, the deploy script and the genesis
 * migration. This reads all three and fails if one of them moves alone.
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');

function read(path: string): string {
  return readFileSync(join(ROOT, path), 'utf8');
}

const TOKEN = read('contracts/src/DescentToken.sol');
const DEPLOY = read('contracts/script/Deploy.s.sol');
const GENESIS = read('services/game-api/migrations/0003_genesis_allocation.sql');

/** A Solidity constant written as `NAME = 1_000 * 10 ** 18`, in base units. */
function solidityAmount(source: string, name: string): bigint {
  const found = new RegExp(`${name} = ([0-9_]+) \\* 10 \\*\\* ([0-9]+);`).exec(source);
  if (found?.[1] === undefined || found[2] === undefined) throw new Error(`no ${name}`);
  return BigInt(found[1].replaceAll('_', '')) * 10n ** BigInt(found[2]);
}

/** An amount in the migration written as `1000 * (10::numeric ^ 18)`, in base units. */
function sqlAmount(whole: string, power: string): bigint {
  return BigInt(whole) * 10n ** BigInt(power);
}

function genesis(): { decimals: number; cap: bigint; treasury: bigint; balance: bigint } {
  const asset = /VALUES \('DESCENT', (\d+), (\d+) \* \(10::numeric \^ (\d+)\)\)/.exec(GENESIS);
  const mint = /(\d+) \* \(10::numeric \^ (\d+)\),[^\n]*\n\s*'mint'/.exec(GENESIS);
  const balance = /SET balance = (\d+) \* \(10::numeric \^ (\d+)\)/.exec(GENESIS);
  if (asset === null || mint === null || balance === null) throw new Error('genesis moved');
  return {
    decimals: Number(asset[1]),
    cap: sqlAmount(asset[2] ?? '', asset[3] ?? ''),
    treasury: sqlAmount(mint[1] ?? '', mint[2] ?? ''),
    balance: sqlAmount(balance[1] ?? '', balance[2] ?? ''),
  };
}

describe('the token and the ledger', () => {
  it('cap the supply at the same billion', () => {
    const cap = solidityAmount(TOKEN, 'CAP');
    expect(cap).toBe(1_000_000_000n * 10n ** 18n);
    expect(genesis().cap).toBe(cap);
  });

  it('put the same treasury in the vault as the genesis mints', () => {
    const treasury = solidityAmount(DEPLOY, 'TREASURY');
    expect(treasury).toBe(100_000_000n * 10n ** 18n);
    expect(genesis().treasury).toBe(treasury);
    expect(genesis().balance).toBe(treasury);
  });

  it('count in eighteen decimals', () => {
    // OpenZeppelin's ERC-20 counts in eighteen unless a token overrides `decimals`, and this one
    // must not: the ledger's base units are the token's.
    expect(TOKEN).not.toMatch(/function decimals\(/);
    expect(genesis().decimals).toBe(18);
  });
});
