/**
 * Starting instance servers from an exported build of the game, as the beta host does (decision
 * 0062), and saying why one never started rather than failing silently, or taking the service
 * down with it.
 */

import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { describe, expect, it } from 'vitest';
import {
  instanceArguments,
  LocalLauncher,
  type LaunchRequest,
  type LocalLauncherSettings,
} from '../src/instances/launcher.js';

const REQUEST: LaunchRequest = {
  instanceId: 'b5a7d1c2-0000-4000-8000-000000000000',
  seed: 42,
  floor: 1,
  port: 17150,
  token: 'an-instance-credential',
  windowSeconds: 240,
};

function settings(overrides: Partial<LocalLauncherSettings> = {}): LocalLauncherSettings {
  return {
    godot: '/opt/descent/game/TheDescent.x86_64',
    gamePath: null,
    publicHost: '127.0.0.1',
    ports: { first: 17150, last: 17151 },
    ticketSecret: 's'.repeat(64),
    apiUrl: 'http://127.0.0.1:8080',
    ...overrides,
  };
}

describe('what an instance server is started with', () => {
  it('names no project and no scene to an exported build', () => {
    const args = instanceArguments(settings(), REQUEST);
    expect(args).not.toContain('--path');
    expect(args.some((arg) => arg.startsWith('res://'))).toBe(false);
    expect(args.slice(0, 2)).toEqual(['--headless', '--']);
    expect(args).toContain(`--instance=${REQUEST.instanceId}`);
    expect(args).toContain('--port=17150');
  });

  it('points the engine at the project and its scene in a checkout', () => {
    const args = instanceArguments(settings({ gamePath: '/repo/game' }), REQUEST);
    expect(args.slice(0, 4)).toEqual([
      '--headless',
      '--path',
      '/repo/game',
      'res://src/scenes/net/instance_server.tscn',
    ]);
  });

  it('never carries the secret or the credential on the command line', () => {
    const args = instanceArguments(settings({ testHooks: true }), REQUEST).join(' ');
    expect(args).not.toContain('s'.repeat(64));
    expect(args).not.toContain(REQUEST.token);
    expect(args).toContain('--test-hooks');
  });
});

describe('an instance server that never starts', () => {
  it('is reported with why, its port is given back, and the service lives on', async () => {
    const failures: { instanceId: string; reason: string }[] = [];
    const ended: string[] = [];
    const launcher = new LocalLauncher(
      settings({
        godot: join(tmpdir(), 'no-such-game-binary-anywhere'),
        startMs: 5_000,
        onFailure: (instanceId, reason) => failures.push({ instanceId, reason }),
      }),
    );
    launcher.onEnded((instanceId) => ended.push(instanceId));
    const port = launcher.reserve();
    expect(port).toBe(17150);
    await expect(launcher.launch({ ...REQUEST, port: 17150 })).rejects.toThrow(
      /could not be started/,
    );
    expect(failures).toEqual([
      { instanceId: REQUEST.instanceId, reason: expect.stringMatching(/could not be started/) },
    ]);
    expect(ended).toEqual([REQUEST.instanceId]);
    // The port is free again for the next instance.
    expect(launcher.reserve()).toBe(17150);
    await launcher.close();
  });
});
