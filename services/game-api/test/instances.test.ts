/**
 * Matchmaking (decision 0054): rolling instances. A player is seated at once, in the fullest
 * instance still taking parties or a new one; an instance takes parties only in its window and up
 * to six; a player still in an instance gets it back; two asking at once start one instance; and
 * only an instance server's own credential can say what happened to its players.
 */

import { createHmac } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  giveCharacter,
  registerDevice,
  startHarness,
  truncateAll,
  type Harness,
} from './helpers.js';
import type { Launcher, LaunchRequest } from '../src/instances/launcher.js';
import type { InstanceSettings } from '../src/config.js';

const SECRET = 'a ticket secret for the suite, long enough to sign';

class FakeLauncher implements Launcher {
  readonly publicHost = '127.0.0.1';
  readonly launched: LaunchRequest[] = [];
  delayMs = 0;
  failNext = false;
  private readonly used = new Set<number>();
  private readonly ended: ((instanceId: string) => void)[] = [];

  reserve(): number | null {
    for (let port = 17100; port < 17110; port += 1) {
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
    if (this.delayMs > 0) await new Promise((resolve) => setTimeout(resolve, this.delayMs));
    if (this.failNext) {
      this.failNext = false;
      throw new Error('would not start');
    }
  }

  onEnded(handler: (instanceId: string) => void): void {
    this.ended.push(handler);
  }

  async close(): Promise<void> {}

  end(instanceId: string): void {
    for (const handler of this.ended) handler(instanceId);
  }
}

const settings: InstanceSettings = {
  ticketSecret: SECRET,
  launcher: 'none',
  publicHost: '127.0.0.1',
  ports: { first: 17100, last: 17109 },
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
  launcher.delayMs = 0;
  launcher.failNext = false;
  for (let port = 17100; port < 17110; port += 1) launcher.release(port);
});

/** Each player comes from an address of their own: the service lets five devices an hour in from
 *  one, and a suite filling an instance needs more. */
let nextAddress = 0;

async function player(name: string | null = null) {
  nextAddress += 1;
  const device = await registerDevice(
    harness.app,
    `10.20.${Math.floor(nextAddress / 250)}.${nextAddress % 250}`,
  );
  await giveCharacter(harness.db, device.accountId);
  if (name !== null) {
    await harness.db.query('UPDATE accounts SET username = $1 WHERE id = $2', [
      name,
      device.accountId,
    ]);
  }
  return device;
}

async function play(device: Awaited<ReturnType<typeof player>>) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/play',
    headers: asDevice(device),
    payload: {},
  });
}

function seatOf(response: Awaited<ReturnType<typeof play>>) {
  expect(response.statusCode).toBe(200);
  return response.json() as {
    instance_id: string;
    host: string;
    port: number;
    ticket: string;
    rejoining: boolean;
  };
}

/** The ticket's payload, once its signature is proven to be the secret's. */
function readTicket(ticket: string): Record<string, unknown> {
  const [body, signature] = ticket.split('.');
  const expected = createHmac('sha256', SECRET)
    .update(body ?? '')
    .digest('base64url');
  expect(signature).toBe(expected);
  return JSON.parse(Buffer.from(body ?? '', 'base64url').toString()) as Record<string, unknown>;
}

async function report(instanceId: string, token: string, events: unknown[]) {
  return harness.app.inject({
    method: 'POST',
    url: `/v1/instances/${instanceId}/events`,
    headers: { authorization: `Bearer ${token}` },
    payload: { events },
  });
}

describe('PLAY', () => {
  it('answers that it is unavailable on a server that runs no instances', async () => {
    const plain = await startHarness();
    try {
      const device = await registerDevice(plain.app, '10.9.9.9');
      const response = await plain.app.inject({
        method: 'POST',
        url: '/v1/play',
        headers: asDevice(device),
        payload: {},
      });
      expect(response.statusCode).toBe(503);
      expect(response.json()).toEqual({ error: 'unavailable' });
    } finally {
      await plain.close();
    }
  });

  it('asks for a name before anything else, since others see it', async () => {
    const nameless = await player();
    const response = await play(nameless);
    expect(response.statusCode).toBe(409);
    expect(response.json()).toEqual({ error: 'needs_name' });
    expect(launcher.launched).toHaveLength(0);
  });

  it('seats the first player in a new instance and the next in the same one', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const first = seatOf(await play(ash));
    const second = seatOf(await play(birch));
    expect(launcher.launched).toHaveLength(1);
    expect(second.instance_id).toBe(first.instance_id);
    expect(second.port).toBe(first.port);
    expect(first.rejoining).toBe(false);
    const ticket = readTicket(first.ticket);
    expect(ticket['acct']).toBe(ash.accountId);
    expect(ticket['name']).toBe('Ash');
    expect(ticket['inst']).toBe(first.instance_id);
    expect(Number(ticket['exp']) - Number(ticket['iat'])).toBe(120);
    // Nobody is told how many are inside.
    expect(Object.keys(second)).toEqual(['instance_id', 'host', 'port', 'ticket', 'rejoining']);
    // The seed stays with the instance server.
    expect(JSON.stringify(first)).not.toContain(String(launcher.launched[0]?.seed));
  });

  it('takes no new party into an instance past its window or past six parties', async () => {
    const first = seatOf(await play(await player('Ash')));
    await harness.db.query(
      `UPDATE instances SET open_until = now() - interval '1 second' WHERE id = $1`,
      [first.instance_id],
    );
    const late = seatOf(await play(await player('Birch')));
    expect(late.instance_id).not.toBe(first.instance_id);

    const names = ['Cedar', 'Dusk', 'Elm', 'Fern', 'Gale'];
    const seats = [];
    for (const name of names) seats.push(seatOf(await play(await player(name))));
    // Birch's instance holds Birch and the first five of these: six parties.
    expect(seats.slice(0, 5).every((seat) => seat.instance_id === late.instance_id)).toBe(true);
    const seventh = seatOf(await play(await player('Hazel')));
    expect(seventh.instance_id).not.toBe(late.instance_id);
    expect(seventh.instance_id).not.toBe(first.instance_id);
  });

  it('fills the fullest instance still taking parties first', async () => {
    const lone = seatOf(await play(await player('Ash')));
    const busy = seatOf(await play(await player('Birch')));
    expect(busy.instance_id).toBe(lone.instance_id);
    // A second instance, made emptier: the next player still goes to the fuller one.
    await harness.db.query(
      `INSERT INTO instances (floor, seed, host, port, token_hash, open_until, status, parties,
                              loot_seed)
       VALUES (1, 7, '127.0.0.1', 17150, '\\x00', now() + interval '1 minute', 'running', 1, 11)`,
    );
    const next = seatOf(await play(await player('Cedar')));
    expect(next.instance_id).toBe(lone.instance_id);
  });

  it('gives a player still in an instance that instance back, with a fresh ticket', async () => {
    const ash = await player('Ash');
    const first = seatOf(await play(ash));
    const token = launcher.launched[0]?.token ?? '';
    expect(
      (await report(first.instance_id, token, [{ kind: 'joined', account_id: ash.accountId }]))
        .statusCode,
    ).toBe(204);
    expect(
      (await report(first.instance_id, token, [{ kind: 'dropped', account_id: ash.accountId }]))
        .statusCode,
    ).toBe(204);
    const back = seatOf(await play(ash));
    expect(back.instance_id).toBe(first.instance_id);
    expect(back.rejoining).toBe(true);
    expect(back.ticket).not.toBe('');

    // Gone for good, they are seated afresh: here again only because it still takes parties.
    await report(first.instance_id, token, [{ kind: 'gone', account_id: ash.accountId }]);
    const again = seatOf(await play(ash));
    expect(again.rejoining).toBe(false);
  });

  it('lets a seat go that was given out and never taken', async () => {
    const ash = await player('Ash');
    const first = seatOf(await play(ash));
    await harness.db.query(
      `UPDATE instance_seats SET assigned_at = now() - interval '10 minutes' WHERE account_id = $1`,
      [ash.accountId],
    );
    await harness.db.query(`UPDATE instances SET open_until = now() - interval '1 second'`);
    const fresh = seatOf(await play(ash));
    expect(fresh.rejoining).toBe(false);
    expect(fresh.instance_id).not.toBe(first.instance_id);
  });

  it('starts one instance for two players asking at once', async () => {
    launcher.delayMs = 300;
    const [ash, birch] = await Promise.all([player('Ash'), player('Birch')]);
    const answers = await Promise.all([play(ash), play(birch)]);
    const seats = answers.map(seatOf);
    expect(seats[0]?.instance_id).toBe(seats[1]?.instance_id);
    expect(launcher.launched).toHaveLength(1);
  });

  it('ends an instance that will not start, and says the way in is closed', async () => {
    launcher.failNext = true;
    const ash = await player('Ash');
    const refused = await play(ash);
    expect(refused.statusCode).toBe(503);
    const { rows } = await harness.db.query<{ status: string }>('SELECT status FROM instances');
    expect(rows.map((row) => row.status)).toEqual(['ended']);
    // The next try starts another, and the player is not held in the one that failed.
    const next = seatOf(await play(ash));
    expect(next.rejoining).toBe(false);
    expect(launcher.launched).toHaveLength(2);
  });

  it('refuses an account the entry rule does not allow', async () => {
    const strict = await startHarness({
      config: { instances: settings, allowAccountsWithoutWallet: false },
      launcher: new FakeLauncher(),
    });
    try {
      const device = await registerDevice(strict.app, '10.8.8.8');
      await strict.db.query(`UPDATE accounts SET username = 'Ash' WHERE id = $1`, [
        device.accountId,
      ]);
      const response = await strict.app.inject({
        method: 'POST',
        url: '/v1/play',
        headers: asDevice(device),
        payload: {},
      });
      expect(response.statusCode).toBe(403);
      expect((response.json() as { error: string }).error).toBe('not_entitled');
    } finally {
      await strict.close();
    }
  });
});

describe('what an instance server reports', () => {
  it('is taken only under the instance server own credential', async () => {
    const ash = await player('Ash');
    const seat = seatOf(await play(ash));
    const token = launcher.launched[0]?.token ?? '';
    const forged = await report(seat.instance_id, 'f'.repeat(64), [{ kind: 'ended' }]);
    expect(forged.statusCode).toBe(401);
    const missing = await harness.app.inject({
      method: 'POST',
      url: `/v1/instances/${seat.instance_id}/events`,
      payload: { events: [{ kind: 'ended' }] },
    });
    expect(missing.statusCode).toBe(401);

    expect(
      (await report(seat.instance_id, token, [{ kind: 'joined', account_id: ash.accountId }]))
        .statusCode,
    ).toBe(204);
    const { rows } = await harness.db.query<{ state: string }>(
      'SELECT state FROM instance_seats WHERE account_id = $1',
      [ash.accountId],
    );
    expect(rows[0]?.state).toBe('in');
  });

  it('ends an instance, with every seat in it, when its server says so or stops', async () => {
    const ash = await player('Ash');
    const seat = seatOf(await play(ash));
    const token = launcher.launched[0]?.token ?? '';
    await report(seat.instance_id, token, [{ kind: 'ended' }]);
    const { rows } = await harness.db.query<{ status: string }>(
      'SELECT status FROM instances WHERE id = $1',
      [seat.instance_id],
    );
    expect(rows[0]?.status).toBe('ended');
    const fresh = seatOf(await play(ash));
    expect(fresh.instance_id).not.toBe(seat.instance_id);

    // A launcher that sees its server stop says so too.
    launcher.end(fresh.instance_id);
    await new Promise((resolve) => setTimeout(resolve, 100));
    const after = await harness.db.query<{ status: string }>(
      'SELECT status FROM instances WHERE id = $1',
      [fresh.instance_id],
    );
    expect(after.rows[0]?.status).toBe('ended');
  });
});
