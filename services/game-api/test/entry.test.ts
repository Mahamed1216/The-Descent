/**
 * The entry requirement: connect a wallet, hold at least 5,000.
 *
 * The holding is a condition, never a payment. Nothing in here moves currency,
 * and a test that found it had would be reporting a serious bug.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, truncateAll, type Harness } from './helpers.js';
import {
  DEFAULT_POLICY,
  ENTRY_MINIMUM_TOKENS,
  linkWallet,
  mayPlay,
  minimumInBaseUnits,
  recordHolding,
} from '../src/economy/entry.js';
import { supplyOf } from '../src/economy/ledger.js';

let harness: Harness;
const ONE = 10n ** 18n;
const WALLET = '0x1234567890abcdef1234567890abcdef12345678';

beforeAll(async () => {
  harness = await startHarness();
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

/** An account with a wallet holding `tokens`. */
async function holder(tokens: bigint, wallet = WALLET): Promise<string> {
  const device = await registerDevice(harness.app);
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(tokens * ONE), 'chain');
  return device.accountId;
}

describe('the minimum', () => {
  it('is fifty thousand', () => {
    expect(ENTRY_MINIMUM_TOKENS).toEqual(50_000n);
    expect(minimumInBaseUnits(ENTRY_MINIMUM_TOKENS, 18)).toEqual(String(50_000n * ONE));
  });

  it('lets in a wallet holding exactly the minimum', async () => {
    const account = await holder(50_000n);
    await expect(mayPlay(harness.db, account)).resolves.toMatchObject({ allowed: true });
  });

  it('turns away a wallet one token short', async () => {
    const account = await holder(49_999n);
    const entitlement = await mayPlay(harness.db, account);

    expect(entitlement.allowed).toBe(false);
    expect(entitlement.reason).toEqual('holding_too_small');
    // The answer says what is held and what is needed, so the client can tell
    // somebody how far off they are rather than only that they were refused.
    expect(entitlement.held).toEqual(String(49_999n * ONE));
    expect(entitlement.required).toEqual(String(50_000n * ONE));
  });

  it('turns away a wallet short by a single base unit', async () => {
    // Base units, not whole tokens. A rule enforced at the wrong precision is
    // a rule somebody finds the edge of.
    const device = await registerDevice(harness.app);
    await linkWallet(harness.db, device.accountId, WALLET);
    await recordHolding(harness.db, WALLET, String(50_000n * ONE - 1n), 'chain');

    await expect(mayPlay(harness.db, device.accountId)).resolves.toMatchObject({
      allowed: false,
      reason: 'holding_too_small',
    });
  });

  it('turns away a connected wallet nobody has ever looked at', async () => {
    const device = await registerDevice(harness.app);
    await linkWallet(harness.db, device.accountId, WALLET);

    await expect(mayPlay(harness.db, device.accountId)).resolves.toMatchObject({
      allowed: false,
      reason: 'holding_too_small',
      held: '0',
    });
  });
});

describe('how fresh an observation has to be', () => {
  it('refuses a holding that has gone stale', async () => {
    // With login-only checking this is the only thing between the rule and a
    // balance that was true last week.
    const account = await holder(100_000n);
    await harness.db.query(`UPDATE wallet_holdings SET observed_at = now() - interval '2 hours'`);

    await expect(mayPlay(harness.db, account)).resolves.toMatchObject({
      allowed: false,
      reason: 'holding_stale',
    });
  });

  it('accepts one observed just now', async () => {
    const account = await holder(100_000n);
    await expect(mayPlay(harness.db, account)).resolves.toMatchObject({ allowed: true });
  });
});

describe('accounts with no wallet', () => {
  it('are let in while development accounts still exist', async () => {
    const device = await registerDevice(harness.app);
    await expect(mayPlay(harness.db, device.accountId)).resolves.toMatchObject({ allowed: true });
  });

  it('are turned away once a wallet is the only way in', async () => {
    // What Phase 10 switches on. The rule is already here so the change is a
    // configuration flip rather than new code on the path that guards entry.
    const device = await registerDevice(harness.app);
    const entitlement = await mayPlay(harness.db, device.accountId, {
      ...DEFAULT_POLICY,
      allowAccountsWithoutWallet: false,
    });

    expect(entitlement.allowed).toBe(false);
    expect(entitlement.reason).toEqual('no_wallet');
  });
});

describe('what a wallet address may be', () => {
  it('is stored lower case however it arrives', async () => {
    // One address stored in mixed case is one address that fails to match
    // itself, and the failure is a player who cannot get in for no visible
    // reason.
    const device = await registerDevice(harness.app);
    await linkWallet(harness.db, device.accountId, WALLET.toUpperCase().replace('0X', '0x'));
    await recordHolding(
      harness.db,
      WALLET.toUpperCase().replace('0X', '0x'),
      String(90_000n * ONE),
      'chain',
    );

    await expect(mayPlay(harness.db, device.accountId)).resolves.toMatchObject({ allowed: true });
  });

  it('refuses something that is not an address', async () => {
    const device = await registerDevice(harness.app);
    for (const nonsense of [
      '0x123',
      'not-an-address',
      '1234567890abcdef1234567890abcdef12345678',
    ]) {
      await expect(
        linkWallet(harness.db, device.accountId, nonsense),
        `address ${JSON.stringify(nonsense)}`,
      ).rejects.toThrow(/accounts_wallet_is_an_address/);
    }
  });

  it('will not let two accounts claim the same wallet', async () => {
    const first = await registerDevice(harness.app);
    const second = await registerDevice(harness.app);
    await linkWallet(harness.db, first.accountId, WALLET);

    await expect(linkWallet(harness.db, second.accountId, WALLET)).rejects.toThrow(
      /accounts_wallet_address_key/,
    );
  });
});

describe('what the entry requirement is not', () => {
  it('never moves any currency', async () => {
    // The holding is a condition, not a payment. If checking entry ever
    // debited a wallet or minted anything, this is where it would show.
    const before = await supplyOf(harness.db);
    const account = await holder(50_000n);
    await mayPlay(harness.db, account);
    const after = await supplyOf(harness.db);

    expect(after).toEqual(before);
  });

  it('does not give the player anything to spend', async () => {
    // Entry is measured on the wallet; spending comes from a deposit. Holding
    // the minimum buys admission and nothing else.
    const account = await holder(50_000n);
    const { rows } = await harness.db.query<{ count: string }>(
      'SELECT count(*)::text AS count FROM purses WHERE account_id = $1',
      [account],
    );
    expect(rows[0]?.count).toEqual('0');
  });
});
