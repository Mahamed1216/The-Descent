/**
 * Talking in the dark (decision 0057).
 *
 * - A player blocks another by name from the menu, or an instance server blocks for them in the
 *   dark; a blocked player is in every loadout the instance server is told, so is never heard.
 * - An instance server speaks only of players who met in it.
 * - A report keeps the lines the reporter was shown, fifty at most, and is forgotten after thirty
 *   days.
 * - The words chat filters come from the service: the slurs every instance server hides, and the
 *   milder words it passes on for a player who chooses to hide them as well.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  giveCharacter,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import type { Launcher, LaunchRequest } from '../src/instances/launcher.js';
import type { InstanceSettings } from '../src/config.js';
import { forgetOldReports, REPORT_DAYS } from '../src/chat/chat.js';

class FakeLauncher implements Launcher {
  readonly publicHost = '127.0.0.1';
  readonly launched: LaunchRequest[] = [];
  private readonly used = new Set<number>();

  reserve(): number | null {
    for (let port = 17400; port < 17430; port += 1) {
      if (!this.used.has(port)) {
        this.used.add(port);
        return port;
      }
    }
    return null;
  }

  release(port: number): void {
    this.used.delete(port);
  }

  async launch(request: LaunchRequest): Promise<void> {
    this.launched.push(request);
  }

  onEnded(): void {}

  async close(): Promise<void> {}
}

const settings: InstanceSettings = {
  ticketSecret: 'a ticket secret for the chat suite, long enough to sign with',
  launcher: 'none',
  publicHost: '127.0.0.1',
  ports: { first: 17400, last: 17429 },
  godot: 'unused',
  gamePath: 'unused',
  joinWindowSeconds: 240,
  maxParties: 6,
  apiUrl: 'http://127.0.0.1:8080',
};

let harness: Harness;
const launcher = new FakeLauncher();

beforeAll(async () => {
  harness = await startHarness({ config: { instances: settings }, launcher });
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
  launcher.launched.length = 0;
  for (let port = 17400; port < 17430; port += 1) launcher.release(port);
});

let nextAddress = 0;

async function player(name: string): Promise<RegisteredDevice> {
  nextAddress += 1;
  const device = await registerDevice(
    harness.app,
    `10.40.${Math.floor(nextAddress / 250)}.${nextAddress % 250}`,
  );
  await giveCharacter(harness.db, device.accountId);
  await harness.db.query('UPDATE accounts SET username = $1 WHERE id = $2', [
    name,
    device.accountId,
  ]);
  return device;
}

async function asPlayer(
  device: RegisteredDevice,
  method: 'GET' | 'POST',
  url: string,
  payload?: Record<string, unknown>,
) {
  return harness.app.inject({
    method,
    url,
    headers: asDevice(device),
    ...(payload === undefined ? {} : { payload }),
  });
}

async function seat(device: RegisteredDevice): Promise<string> {
  const response = await asPlayer(device, 'POST', '/v1/play', {});
  expect(response.statusCode, response.body).toBe(200);
  return (response.json() as { instance_id: string }).instance_id;
}

/** Speaks to the service as the instance server [instanceId] does, under its credential. */
async function asInstance(
  instanceId: string,
  method: 'GET' | 'POST',
  path: string,
  payload?: Record<string, unknown>,
  token?: string,
) {
  const launched = launcher.launched.find((each) => each.instanceId === instanceId);
  return harness.app.inject({
    method,
    url: `/v1/instances/${instanceId}${path}`,
    headers: { authorization: `Bearer ${token ?? launched?.token ?? ''}` },
    ...(payload === undefined ? {} : { payload }),
  });
}

describe('blocking', () => {
  it('blocks by name from the menu, once however often, and lets go again', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    for (let time = 0; time < 2; time += 1) {
      const blocked = await asPlayer(ash, 'POST', '/v1/blocks', { username: 'birch' });
      expect(blocked.statusCode, blocked.body).toBe(201);
      expect(blocked.json()).toEqual({ account_id: birch.accountId });
    }
    const list = await asPlayer(ash, 'GET', '/v1/blocks');
    expect(list.json()).toEqual({ blocked: [{ account_id: birch.accountId, username: 'Birch' }] });
    const theirs = await asPlayer(birch, 'GET', '/v1/blocks');
    expect(theirs.json()).toEqual({ blocked: [] });
    const unblocked = await asPlayer(ash, 'POST', `/v1/blocks/${birch.accountId}/unblock`);
    expect(unblocked.statusCode).toBe(204);
    expect((await asPlayer(ash, 'GET', '/v1/blocks')).json()).toEqual({ blocked: [] });
  });

  it('refuses blocking yourself or nobody, and anyone not signed in', async () => {
    const ash = await player('Ash');
    const yourself = await asPlayer(ash, 'POST', '/v1/blocks', { username: 'Ash' });
    expect(yourself.statusCode).toBe(409);
    expect(yourself.json()).toEqual({ error: 'yourself' });
    const nobody = await asPlayer(ash, 'POST', '/v1/blocks', { username: 'Nobody' });
    expect(nobody.statusCode).toBe(404);
    expect(nobody.json()).toEqual({ error: 'no_such_player' });
    const stranger = await harness.app.inject({ method: 'GET', url: '/v1/blocks' });
    expect(stranger.statusCode).toBe(401);
  });

  it('tells the instance server whom a player has blocked, and blocks for them in the dark', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const cedar = await player('Cedar');
    await asPlayer(ash, 'POST', '/v1/blocks', { username: 'Cedar' });
    const instanceId = await seat(ash);
    expect(await seat(birch)).toBe(instanceId);
    const before = await asInstance(instanceId, 'GET', `/players/${ash.accountId}`);
    expect((before.json() as { blocked: string[] }).blocked).toEqual([cedar.accountId]);
    const blocked = await asInstance(instanceId, 'POST', '/blocks', {
      account_id: ash.accountId,
      blocked: birch.accountId,
    });
    expect(blocked.statusCode, blocked.body).toBe(204);
    const after = await asInstance(instanceId, 'GET', `/players/${ash.accountId}`);
    expect((after.json() as { blocked: string[] }).blocked.sort()).toEqual(
      [birch.accountId, cedar.accountId].sort(),
    );
  });

  it('keeps two players either of whom blocked the other from asking each other in', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    await asPlayer(ash, 'POST', '/v1/blocks', { username: 'Birch' });
    for (const [from, to] of [
      [ash, 'Birch'],
      [birch, 'Ash'],
    ] as const) {
      const asked = await asPlayer(from, 'POST', '/v1/party/invites', { username: to });
      expect(asked.statusCode).toBe(409);
      expect(asked.json()).toEqual({ error: 'cannot_invite' });
    }
    await asPlayer(ash, 'POST', `/v1/blocks/${birch.accountId}/unblock`);
    const asked = await asPlayer(ash, 'POST', '/v1/party/invites', { username: 'Birch' });
    expect(asked.statusCode).toBe(201);
  });

  it('refuses an instance server speaking of a player who never met the other in it', async () => {
    const ash = await player('Ash');
    const cedar = await player('Cedar');
    const instanceId = await seat(ash);
    const strangers = await asInstance(instanceId, 'POST', '/blocks', {
      account_id: ash.accountId,
      blocked: cedar.accountId,
    });
    expect(strangers.statusCode).toBe(404);
    expect(strangers.json()).toEqual({ error: 'not_met' });
    const unsigned = await asInstance(
      instanceId,
      'POST',
      '/blocks',
      { account_id: ash.accountId, blocked: cedar.accountId },
      'not the credential',
    );
    expect(unsigned.statusCode).toBe(401);
    const { rows } = await harness.db.query('SELECT 1 FROM account_blocks');
    expect(rows).toHaveLength(0);
  });
});

describe('reporting', () => {
  it('keeps the lines the reporter was shown, from a player they met', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const instanceId = await seat(ash);
    await seat(birch);
    const lines = [
      { text: 'over here', at: 12.5, channel: 'near' },
      { text: 'come closer', at: 14, channel: 'party' },
    ];
    const reported = await asInstance(instanceId, 'POST', '/reports', {
      account_id: ash.accountId,
      reported: birch.accountId,
      lines,
      reason: 'threats',
    });
    expect(reported.statusCode, reported.body).toBe(201);
    const { rows } = await harness.db.query<{
      reporter: string;
      reported: string;
      instance_id: string;
      lines: unknown;
      reason: string;
    }>('SELECT reporter, reported, instance_id, lines, reason FROM chat_reports');
    expect(rows).toEqual([
      {
        reporter: ash.accountId,
        reported: birch.accountId,
        instance_id: instanceId,
        lines,
        reason: 'threats',
      },
    ]);
  });

  it('refuses more than fifty lines, a line over 120 letters, and a player never met', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const cedar = await player('Cedar');
    const instanceId = await seat(ash);
    await seat(birch);
    const line = { text: 'x', at: 1, channel: 'near' };
    const tooMany = await asInstance(instanceId, 'POST', '/reports', {
      account_id: ash.accountId,
      reported: birch.accountId,
      lines: Array.from({ length: 51 }, () => line),
    });
    expect(tooMany.statusCode).toBe(400);
    const tooLong = await asInstance(instanceId, 'POST', '/reports', {
      account_id: ash.accountId,
      reported: birch.accountId,
      lines: [{ ...line, text: 'y'.repeat(121) }],
    });
    expect(tooLong.statusCode).toBe(400);
    const stranger = await asInstance(instanceId, 'POST', '/reports', {
      account_id: ash.accountId,
      reported: cedar.accountId,
      lines: [line],
    });
    expect(stranger.statusCode).toBe(404);
    const yourself = await asInstance(instanceId, 'POST', '/reports', {
      account_id: ash.accountId,
      reported: ash.accountId,
      lines: [line],
    });
    expect(yourself.statusCode).toBe(404);
    const { rows } = await harness.db.query('SELECT 1 FROM chat_reports');
    expect(rows).toHaveLength(0);
  });

  it('forgets a report after thirty days', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    await harness.db.query(
      `INSERT INTO chat_reports (reporter, reported, lines, created_at)
       VALUES ($1, $2, '[]', now() - make_interval(days => $3)),
              ($1, $2, '[]', now() - make_interval(days => $4))`,
      [ash.accountId, birch.accountId, REPORT_DAYS + 1, REPORT_DAYS - 1],
    );
    expect(await forgetOldReports(harness.db)).toBe(1);
    const { rows } = await harness.db.query<{ old: boolean }>(
      `SELECT created_at < now() - make_interval(days => $1) AS old FROM chat_reports`,
      [REPORT_DAYS],
    );
    expect(rows).toEqual([{ old: false }]);
  });
});

describe('the words chat filters', () => {
  it('gives instance servers the slurs to hide, and the milder words a player may', async () => {
    const ash = await player('Ash');
    const instanceId = await seat(ash);
    const filter = await asInstance(instanceId, 'GET', '/chat-filter');
    expect(filter.statusCode).toBe(200);
    const lists = filter.json() as Record<string, string[]>;
    for (const key of ['offensive', 'offensive_whole', 'strong', 'strong_whole']) {
      expect(lists[key]?.length, key).toBeGreaterThan(0);
      expect(
        lists[key]?.every((word) => word === word.toLowerCase()),
        key,
      ).toBe(true);
    }
    // Innocent inside longer words, so hidden only whole: never a word hidden anywhere.
    expect(lists.strong_whole).toContain('hell');
    expect(lists.strong).not.toContain('hell');
    const unsigned = await asInstance(instanceId, 'GET', '/chat-filter', undefined, 'wrong');
    expect(unsigned.statusCode).toBe(401);
  });
});
