/**
 * What a server strangers can reach refuses to start without (decision 0062): the beta is held to
 * every rule that guards players on testnet, with no chain behind it yet.
 */

import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { isPublic, loadConfig, TESTNET_CHAIN_ID } from '../src/config.js';

const KEPT = { ...process.env };

/** A beta server's settings with nothing missing. */
function betaEnvironment(): Record<string, string> {
  return {
    DESCENT_ENV: 'beta',
    DATABASE_URL: 'postgres://descent:secret@postgres:5432/descent',
    REDIS_URL: 'redis://redis:6379',
    ACCOUNT_MARK_KEY: 'k'.repeat(64),
    PUBLIC_ORIGIN: 'https://beta.example.com',
    INSTANCE_TICKET_SECRET: 's'.repeat(64),
    INSTANCE_GAME_PATH: 'none',
    INSTANCE_GODOT: '/opt/descent/game/TheDescent.x86_64',
    MIN_CLIENT_BUILD: '0.1.0',
  };
}

function useEnvironment(values: Record<string, string>): void {
  for (const name of Object.keys(process.env)) delete process.env[name];
  Object.assign(process.env, values);
}

beforeEach(() => useEnvironment(betaEnvironment()));
afterEach(() => useEnvironment(KEPT as Record<string, string>));

describe('a beta server', () => {
  it('starts with what it needs, and no chain', () => {
    const config = loadConfig();
    expect(config.environment).toBe('beta');
    expect(isPublic(config.environment)).toBe(true);
    expect(config.chainRpcUrl).toBeNull();
    // Its wallets, once there are any, are on the testnet.
    expect(config.chainId).toBe(TESTNET_CHAIN_ID);
    expect(config.minClientBuild).toBe('0.1.0');
    // An exported build of the game, with no project folder (decision 0062).
    expect(config.instances?.gamePath).toBeNull();
    expect(config.instances?.godot).toBe('/opt/descent/game/TheDescent.x86_64');
  });

  it('refuses to start without a mark key of its own', () => {
    delete process.env['ACCOUNT_MARK_KEY'];
    expect(() => loadConfig()).toThrow(/ACCOUNT_MARK_KEY/);
  });

  it('refuses to start without naming where players reach it, over https', () => {
    delete process.env['PUBLIC_ORIGIN'];
    expect(() => loadConfig()).toThrow(/PUBLIC_ORIGIN/);
    process.env['PUBLIC_ORIGIN'] = 'http://beta.example.com';
    expect(() => loadConfig()).toThrow(/https/);
  });

  it('refuses test hooks, and players declaring their own floors', () => {
    process.env['INSTANCE_TEST_HOOKS'] = '1';
    expect(() => loadConfig()).toThrow(/INSTANCE_TEST_HOOKS/);
    delete process.env['INSTANCE_TEST_HOOKS'];
    process.env['ALLOW_CLIENT_RUNS'] = '1';
    expect(() => loadConfig()).toThrow(/ALLOW_CLIENT_RUNS/);
  });

  it('refuses mainnet, and any chain but the testnet', () => {
    process.env['CHAIN_ID'] = '4663';
    expect(() => loadConfig()).toThrow(/mainnet/);
    process.env['CHAIN_ID'] = '31337';
    expect(() => loadConfig()).toThrow(/46630/);
  });

  it('refuses a download address that is not https', () => {
    process.env['CLIENT_DOWNLOAD_URL'] = 'http://beta.example.com/download';
    expect(() => loadConfig()).toThrow(/CLIENT_DOWNLOAD_URL/);
  });

  it('refuses a minimum build that is not a build number', () => {
    process.env['MIN_CLIENT_BUILD'] = 'latest';
    expect(() => loadConfig()).toThrow(/MIN_CLIENT_BUILD/);
  });

  it('lets in the accounts it invites without a wallet, which testnet never does', () => {
    expect(loadConfig().allowAccountsWithoutWallet).toBe(true);
    process.env['DESCENT_ENV'] = 'testnet';
    process.env['CHAIN_RPC_URL'] = 'https://rpc.testnet.chain.robinhood.com';
    expect(loadConfig().allowAccountsWithoutWallet).toBe(false);
  });
});

describe('the environment itself', () => {
  it('refuses mainnet and anything it does not know', () => {
    for (const named of ['mainnet', 'production', 'Beta']) {
      process.env['DESCENT_ENV'] = named;
      expect(() => loadConfig(), named).toThrow(/DESCENT_ENV/);
    }
  });

  it('keeps local and test servers private', () => {
    expect(isPublic('local')).toBe(false);
    expect(isPublic('test')).toBe(false);
    expect(isPublic('testnet')).toBe(true);
  });
});
