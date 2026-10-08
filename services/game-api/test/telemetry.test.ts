/**
 * Telemetry and crash reports (decision 0063): kept only as listed, under an id that is nobody's,
 * for ninety days, and forgotten at once when the game that sent them asks.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, asDevice, truncateAll, type Harness } from './helpers.js';
import { forgetOldTelemetry } from '../src/telemetry/telemetry.js';

let harness: Harness;

const INSTALL = '0123456789abcdef0123456789abcdef';
const OTHER = 'fedcba9876543210fedcba9876543210';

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

function now(): string {
  return new Date().toISOString();
}

function send(payload: unknown, headers: Record<string, string> = {}) {
  return harness.app.inject({ method: 'POST', url: '/v1/telemetry', payload, headers });
}

function crash(payload: Record<string, unknown>) {
  return harness.app.inject({ method: 'POST', url: '/v1/telemetry/crash', payload });
}

const SESSION = {
  kind: 'session',
  at: now(),
  data: { os: 'windows', graphics: 'discrete', quality: 'high', view: '3d', screen: '1920x1080' },
};
const RUN = {
  kind: 'run',
  at: now(),
  data: { outcome: 'died', depth: 2, biome: 'forgotten_catacombs', seconds: 412, online: true },
};

async function count(table: string): Promise<number> {
  const { rows } = await harness.db.query<{ n: string }>(`SELECT count(*) AS n FROM ${table}`);
  return Number(rows[0]?.n ?? 0);
}

describe('a batch of events', () => {
  it('is kept as listed, with nothing to say whose game sent it', async () => {
    const response = await send({ install: INSTALL, build: '0.1.0', events: [SESSION, RUN] });
    expect(response.statusCode).toBe(204);
    const { rows } = await harness.db.query<{ install: string; kind: string; data: unknown }>(
      'SELECT install, kind, data FROM telemetry_events ORDER BY id',
    );
    expect(rows.map((row) => row.kind)).toEqual(['session', 'run']);
    expect(rows[1]?.data).toEqual(RUN.data);
    // No account, no install mark, no address: the columns are these and no more.
    const columns = await harness.db.query<{ column_name: string }>(
      `SELECT column_name FROM information_schema.columns WHERE table_name = 'telemetry_events'`,
    );
    expect(columns.rows.map((row) => row.column_name).sort()).toEqual(
      ['build', 'data', 'happened_at', 'id', 'install', 'kind', 'received_at'].sort(),
    );
  });

  it('needs no session, and takes none', async () => {
    const device = await registerDevice(harness.app);
    const response = await send(
      { install: INSTALL, build: '0.1.0', events: [RUN] },
      asDevice(device),
    );
    expect(response.statusCode).toBe(204);
    const { rows } = await harness.db.query<{ data: string }>(
      'SELECT data::text AS data FROM telemetry_events',
    );
    expect(rows[0]?.data).not.toContain(device.accountId);
  });

  it('is refused whole when any event carries what is not listed for its kind', async () => {
    const sneaky = { ...RUN, data: { ...RUN.data, account: 'somebody' } };
    const response = await send({ install: INSTALL, build: '0.1.0', events: [SESSION, sneaky] });
    expect(response.statusCode).toBe(400);
    expect(await count('telemetry_events')).toBe(0);
  });

  it('is refused for values out of their limits', async () => {
    const cases = [
      { ...RUN, data: { ...RUN.data, depth: 0 } },
      { ...RUN, data: { ...RUN.data, depth: 2.5 } },
      { ...RUN, data: { ...RUN.data, outcome: 'won' } },
      { ...RUN, data: { ...RUN.data, online: 'yes' } },
      { ...RUN, data: { ...RUN.data, biome: 'x'.repeat(41) } },
      { kind: 'error', at: now(), data: { message: 'line\nbreak', where: 'a.gd:1', count: 1 } },
      { ...RUN, at: '2001-01-01T00:00:00Z' },
      { ...RUN, at: 'yesterday' },
    ];
    for (const event of cases) {
      const response = await send({ install: INSTALL, build: '0.1.0', events: [event] });
      expect(response.statusCode, JSON.stringify(event)).toBe(400);
    }
    expect(await count('telemetry_events')).toBe(0);
  });

  it('is refused with an id that is not one, an unknown kind, or too many events', async () => {
    expect((await send({ install: 'ABC', build: '0.1.0', events: [RUN] })).statusCode).toBe(400);
    expect(
      (await send({ install: INSTALL, build: '0.1.0', events: [{ ...RUN, kind: 'wallet' }] }))
        .statusCode,
    ).toBe(400);
    const many = Array.from({ length: 51 }, () => RUN);
    expect((await send({ install: INSTALL, build: '0.1.0', events: many })).statusCode).toBe(400);
  });

  it('is refused when the build it names is not the build that sent it', async () => {
    const response = await send(
      { install: INSTALL, build: '0.1.0', events: [RUN] },
      { 'x-descent-build': '0.2.0' },
    );
    expect(response.statusCode).toBe(400);
  });
});

describe('a crash report', () => {
  it('is kept, within its limits', async () => {
    const response = await crash({
      install: INSTALL,
      build: '0.1.0',
      platform: 'windows',
      at: now(),
      summary: 'The game did not close cleanly.',
      log_tail: 'ERROR: something at ~/game/floor.gd:12',
    });
    expect(response.statusCode).toBe(204);
    expect(await count('crash_reports')).toBe(1);
    const tooLong = await crash({
      install: INSTALL,
      build: '0.1.0',
      platform: 'windows',
      at: now(),
      summary: 'x',
      log_tail: 'y'.repeat(20001),
    });
    expect(tooLong.statusCode).toBe(400);
  });
});

describe('forgetting', () => {
  it('forgets everything one game sent when it asks, and nothing of anyone else', async () => {
    await send({ install: INSTALL, build: '0.1.0', events: [SESSION, RUN] });
    await send({ install: OTHER, build: '0.1.0', events: [RUN] });
    await crash({
      install: INSTALL,
      build: '0.1.0',
      platform: 'linux',
      at: now(),
      summary: 'x',
      log_tail: 'y',
    });
    const response = await harness.app.inject({
      method: 'DELETE',
      url: `/v1/telemetry/${INSTALL}`,
    });
    expect(response.statusCode).toBe(204);
    const { rows } = await harness.db.query<{ install: string }>(
      'SELECT install FROM telemetry_events UNION ALL SELECT install FROM crash_reports',
    );
    expect(rows).toEqual([{ install: OTHER }]);
  });

  it('forgets what is older than ninety days, by itself', async () => {
    await send({ install: INSTALL, build: '0.1.0', events: [SESSION, RUN] });
    await harness.db.query(
      `UPDATE telemetry_events SET received_at = now() - interval '91 days' WHERE kind = 'session'`,
    );
    expect(await forgetOldTelemetry(harness.db, 90)).toBe(1);
    const { rows } = await harness.db.query<{ kind: string }>('SELECT kind FROM telemetry_events');
    expect(rows).toEqual([{ kind: 'run' }]);
  });
});
