/**
 * Wallet sign-in against a real chain (decision 0047): what the main suite cannot show without one.
 *
 * - A smart-contract wallet (ERC-1271), as a wallet built on ERC-4337 is, signs in through the
 *   same page and the same endpoints as any other, approved only when its owner signed.
 * - A wallet's holding is read at the `safe` block, so a balance a reorganisation could take back
 *   does not count, and is recorded at sign-in for the entry rule to judge.
 *
 * Needs Anvil with one-slot epochs and the contracts built; see vitest.chain.config.ts.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { generatePrivateKey, privateKeyToAccount, type PrivateKeyAccount } from 'viem/accounts';
import type { Address } from 'viem';
import { connectChain, holdingOf, signedBy } from '../../src/chain/client.js';
import { LOCAL_CHAIN_ID } from '../../src/config.js';
import { startHarness, truncateAll, type Harness } from '../helpers.js';
import { deploy, mine, payer, requireAnvil, RPC, send } from './anvil.js';

const TOKENS = 10n ** 18n;

let token: Address;
let harness: Harness;

beforeAll(async () => {
  await requireAnvil();
  token = await deploy('DescentToken', ['Descent Test Token', 'tDESCENT', await payer()]);
  harness = await startHarness({
    config: {
      chainRpcUrl: RPC,
      chainId: LOCAL_CHAIN_ID,
      tokenAddress: token.toLowerCase(),
      allowAccountsWithoutWallet: false,
    },
  });
});

afterAll(async () => {
  await harness?.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

function newKey(): PrivateKeyAccount {
  return privateKeyToAccount(generatePrivateKey());
}

const chain = () =>
  connectChain({ chainId: LOCAL_CHAIN_ID, chainRpcUrl: RPC, tokenAddress: token });

async function post(url: string, payload: object) {
  return harness.app.inject({ method: 'POST', url, payload });
}

/** The page's part and the game's, for `address`, signed by `signer`'s key. */
async function signIn(address: Address, signer: PrivateKeyAccount) {
  const started = (await post('/v1/auth/wallet/start', {})).json() as {
    device_code: string;
    user_code: string;
  };
  const challenge = await post('/v1/auth/wallet/challenge', {
    user_code: started.user_code,
    address,
  });
  const { message } = challenge.json() as { message: string };
  const verified = await post('/v1/auth/wallet/verify', {
    user_code: started.user_code,
    message,
    signature: await signer.signMessage({ message }),
  });
  const finished = await post('/v1/auth/wallet/finish', { device_code: started.device_code });
  return { verified, finished };
}

async function mint(to: Address, tokens: bigint): Promise<void> {
  await send(token, 'DescentToken', 'mint', [to, tokens * TOKENS]);
}

describe('checking signatures on a chain', () => {
  it("accepts an ordinary wallet's signature", async () => {
    const key = newKey();
    const message = 'Sign in to The Descent.';
    const signature = await key.signMessage({ message });
    expect(await signedBy(chain(), key.address, message, signature)).toBe(true);
    expect(await signedBy(chain(), newKey().address, message, signature)).toBe(false);
  });

  it("accepts a smart-contract wallet's signature when its owner made it, and no one else's", async () => {
    const owner = newKey();
    const wallet = await deploy('OwnedSmartWallet', [owner.address]);
    const message = 'Sign in to The Descent.';
    expect(await signedBy(chain(), wallet, message, await owner.signMessage({ message }))).toBe(
      true,
    );
    expect(await signedBy(chain(), wallet, message, await newKey().signMessage({ message }))).toBe(
      false,
    );
  });

  it('refuses a smart-contract wallet when there is no chain to ask', async () => {
    const owner = newKey();
    const wallet = await deploy('OwnedSmartWallet', [owner.address]);
    const message = 'Sign in to The Descent.';
    expect(await signedBy(null, wallet, message, await owner.signMessage({ message }))).toBe(false);
  });
});

describe('signing in with a smart-contract wallet', () => {
  it('signs it in through the page and the game like any wallet, when its owner signs', async () => {
    const owner = newKey();
    const wallet = await deploy('OwnedSmartWallet', [owner.address]);
    const { verified, finished } = await signIn(wallet, owner);
    expect(verified.statusCode).toBe(200);
    expect(finished.statusCode).toBe(200);
    expect((finished.json() as { wallet_address: string }).wallet_address).toBe(
      wallet.toLowerCase(),
    );
  });

  it('refuses it when anyone else signs', async () => {
    const wallet = await deploy('OwnedSmartWallet', [newKey().address]);
    const { verified, finished } = await signIn(wallet, newKey());
    expect(verified.json()).toEqual({ error: 'bad_signature' });
    expect(finished.json()).toEqual({ error: 'not_approved' });
  });
});

describe('reading holdings', () => {
  it('reads a holding only once its block is safe', async () => {
    const holder = newKey().address;
    await mint(holder, 60_000n);
    // Mined into the newest block, which is not safe yet.
    expect(await holdingOf(chain(), holder)).toBe(0n);
    await mine(1);
    expect(await holdingOf(chain(), holder)).toBe(60_000n * TOKENS);
  });

  it('records a holding when a wallet signs in, and the entry rule judges it', async () => {
    const rich = newKey();
    const poor = newKey();
    await mint(rich.address, 60_000n);
    await mint(poor.address, 10_000n);
    await mine(1);

    const richSignIn = (await signIn(rich.address, rich)).finished.json() as {
      access_token: string;
    };
    const poorSignIn = (await signIn(poor.address, poor)).finished.json() as {
      access_token: string;
    };
    const { rows } = await harness.db.query<{ balance: string; source: string }>(
      'SELECT balance::text, source FROM wallet_holdings WHERE wallet_address = $1',
      [rich.address.toLowerCase()],
    );
    expect(rows[0]).toEqual({ balance: String(60_000n * TOKENS), source: 'chain' });

    const startRun = (accessToken: string) =>
      harness.app.inject({
        method: 'POST',
        url: '/v1/runs',
        headers: { authorization: `Bearer ${accessToken}` },
        payload: { biome: 'forgotten_catacombs' },
      });
    expect((await startRun(richSignIn.access_token)).statusCode).toBe(201);
    const refused = await startRun(poorSignIn.access_token);
    expect(refused.json()).toEqual({ error: 'not_entitled', reason: 'holding_too_small' });
  });

  it('reads a stale holding again before a run starts', async () => {
    const player = newKey();
    await mint(player.address, 10_000n);
    await mine(1);
    const signedIn = (await signIn(player.address, player)).finished.json() as {
      access_token: string;
    };
    // The player buys more after signing in, and the reading they signed in with goes stale.
    await mint(player.address, 50_000n);
    await mine(1);
    await harness.db.query(
      `UPDATE wallet_holdings SET observed_at = now() - interval '20 minutes'`,
    );
    const started = await harness.app.inject({
      method: 'POST',
      url: '/v1/runs',
      headers: { authorization: `Bearer ${signedIn.access_token}` },
      payload: { biome: 'forgotten_catacombs' },
    });
    expect(started.statusCode).toBe(201);
  });
});
