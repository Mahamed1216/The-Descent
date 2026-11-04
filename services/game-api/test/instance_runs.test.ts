/**
 * Runs in instances (decision 0055): what an instance server tells the service, under its own
 * credential, and nothing a player's machine can say.
 *
 * - PLAY opens a run carrying what was packed, with the seat, or refuses and writes nothing.
 * - The floor is kept as the instance server built it, once, and checked against its biome.
 * - A source is opened once, by the first to reach it; what it held lies on the floor.
 * - Whoever picks something up owns it; a bound thing never changes hands.
 * - A death leaves what it forfeited lying on the floor and is recorded with its killer.
 * - When the instance ends, an insured item nobody took goes home, and the rest is lost; a run
 *   whose player never came in is cancelled and its gear goes home.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  giveCharacter,
  registerDevice,
  startHarness,
  testCatalogue,
  truncateAll,
  typicalFloor,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import type { Launcher, LaunchRequest } from '../src/instances/launcher.js';
import type { InstanceSettings } from '../src/config.js';
import type { Catalogue } from '../src/content/catalogue.js';

class FakeLauncher implements Launcher {
  readonly publicHost = '127.0.0.1';
  readonly launched: LaunchRequest[] = [];
  failNext = false;
  private readonly used = new Set<number>();

  reserve(): number | null {
    for (let port = 17200; port < 17230; port += 1) {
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
    if (this.failNext) {
      this.failNext = false;
      throw new Error('would not start');
    }
  }

  onEnded(): void {}

  async close(): Promise<void> {}
}

const settings: InstanceSettings = {
  ticketSecret: 'a ticket secret for the instance runs suite, long enough',
  launcher: 'none',
  publicHost: '127.0.0.1',
  ports: { first: 17200, last: 17229 },
  godot: 'unused',
  gamePath: 'unused',
  joinWindowSeconds: 240,
  maxParties: 6,
  apiUrl: 'http://127.0.0.1:8080',
};

let harness: Harness;
let catalogue: Catalogue;
const launcher = new FakeLauncher();

beforeAll(async () => {
  harness = await startHarness({ config: { instances: settings }, launcher });
  catalogue = await testCatalogue();
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
  launcher.launched.length = 0;
  launcher.failNext = false;
  for (let port = 17200; port < 17230; port += 1) launcher.release(port);
});

let nextAddress = 0;

async function player(name: string): Promise<RegisteredDevice> {
  nextAddress += 1;
  const device = await registerDevice(
    harness.app,
    `10.30.${Math.floor(nextAddress / 250)}.${nextAddress % 250}`,
  );
  await giveCharacter(harness.db, device.accountId);
  await harness.db.query('UPDATE accounts SET username = $1 WHERE id = $2', [
    name,
    device.accountId,
  ]);
  return device;
}

/** A definition of the game's that takes [width] by [height] cells. */
function definitionOfSize(width: number, height: number): string {
  for (const [id, definition] of catalogue.items) {
    const [w, h] = definition.gridSize;
    if (w === width && h === height && definition.charges === undefined) return id;
  }
  throw new Error(`no item of ${width}x${height}`);
}

/** Puts an item in [owner]'s stash at [x], [y], and answers its id. */
async function stashItem(owner: RegisteredDevice, x: number, y: number, size = [1, 1]) {
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO items (account_id, definition, rarity, quality, condition,
                        location, stash_x, stash_y, minted_from)
     VALUES ($1, $2, 1, 0.5, 1.0, 'stash', $3, $4, 'test')
     RETURNING id`,
    [owner.accountId, definitionOfSize(size[0] ?? 1, size[1] ?? 1), x, y],
  );
  return rows[0]!.id;
}

async function play(device: RegisteredDevice, payload: Record<string, unknown> = {}) {
  return harness.app.inject({
    method: 'POST',
    url: '/v1/play',
    headers: asDevice(device),
    payload,
  });
}

interface Seat {
  instance_id: string;
}

function seatOf(response: Awaited<ReturnType<typeof play>>): Seat {
  expect(response.statusCode, response.body).toBe(200);
  return response.json() as Seat;
}

function tokenOf(instanceId: string): string {
  const launched = launcher.launched.find((each) => each.instanceId === instanceId);
  if (launched === undefined) throw new Error('not launched here');
  return launched.token;
}

/** Speaks to the service as an instance server does, under its credential. */
async function asInstance(
  instanceId: string,
  method: 'GET' | 'POST',
  path: string,
  payload?: unknown,
  token: string = tokenOf(instanceId),
) {
  return harness.app.inject({
    method,
    url: `/v1/instances/${instanceId}${path}`,
    headers: { authorization: `Bearer ${token}` },
    ...(payload === undefined ? {} : { payload: payload as Record<string, unknown> }),
  });
}

async function joined(instanceId: string, ...devices: RegisteredDevice[]) {
  const response = await asInstance(instanceId, 'POST', '/events', {
    events: devices.map((device) => ({ kind: 'joined', account_id: device.accountId })),
  });
  expect(response.statusCode).toBe(204);
}

async function declare(instanceId: string, depth = 1) {
  const sources = typicalFloor(catalogue, 'forgotten_catacombs');
  const response = await asInstance(instanceId, 'POST', '/floors', { depth, sources });
  expect(response.statusCode, response.body).toBe(200);
  return sources;
}

async function locationOf(itemId: string) {
  const { rows } = await harness.db.query<{
    location: string;
    account_id: string;
    dropped_in: string | null;
    in_safe_box: boolean;
  }>('SELECT location, account_id, dropped_in, in_safe_box FROM items WHERE id = $1', [itemId]);
  return rows[0]!;
}

describe('PLAY opens a run in the instance', () => {
  it('carries what was packed, and what of it is in the safe box', async () => {
    const ash = await player('Ash');
    const sword = await stashItem(ash, 0, 0);
    const ring = await stashItem(ash, 1, 0);
    const seat = seatOf(await play(ash, { carry: [sword, ring], safe_box: [ring] }));
    const loadout = await asInstance(seat.instance_id, 'GET', `/players/${ash.accountId}`);
    expect(loadout.statusCode).toBe(200);
    const body = loadout.json() as {
      run: { id: string; depth: number };
      items: { id: string; safe_box?: boolean }[];
      username: string;
    };
    expect(body.username).toBe('Ash');
    expect(body.run.depth).toBe(1);
    expect(body.items.map((item) => item.id).sort()).toEqual([sword, ring].sort());
    expect(body.items.find((item) => item.id === ring)?.safe_box).toBe(true);
    expect(body.items.find((item) => item.id === sword)?.safe_box).toBeUndefined();
    const { rows } = await harness.db.query<{ instance_id: string }>(
      'SELECT instance_id FROM runs WHERE id = $1',
      [body.run.id],
    );
    expect(rows[0]?.instance_id).toBe(seat.instance_id);
  });

  it('refuses gear that is not in the player stash, and writes nothing at all', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const theirs = await stashItem(birch, 0, 0);
    const refused = await play(ash, { carry: [theirs] });
    expect(refused.statusCode).toBe(409);
    expect(refused.json()).toEqual({ error: 'cannot_carry', items: [theirs] });
    const runs = await harness.db.query('SELECT 1 FROM runs');
    const seats = await harness.db.query('SELECT 1 FROM instance_seats');
    expect(runs.rowCount).toBe(0);
    expect(seats.rowCount).toBe(0);
    expect((await locationOf(theirs)).location).toBe('stash');
  });

  it('refuses a safe box of more than four cells', async () => {
    const ash = await player('Ash');
    const big = await stashItem(ash, 0, 0, [2, 3]);
    const refused = await play(ash, { carry: [big], safe_box: [big] });
    expect(refused.statusCode).toBe(409);
    expect((refused.json() as { error: string }).error).toBe('safe_box_too_full');
    expect((await locationOf(big)).location).toBe('stash');
  });

  it('gives a player still in an instance the same run back, carrying nothing new', async () => {
    const ash = await player('Ash');
    const sword = await stashItem(ash, 0, 0);
    const later = await stashItem(ash, 1, 0);
    const seat = seatOf(await play(ash, { carry: [sword] }));
    await joined(seat.instance_id, ash);
    const back = seatOf(await play(ash, { carry: [later] }));
    expect(back.instance_id).toBe(seat.instance_id);
    expect((await locationOf(later)).location).toBe('stash');
    const runs = await harness.db.query("SELECT 1 FROM runs WHERE state = 'active'");
    expect(runs.rowCount).toBe(1);
  });

  it('sends everything home when the instance never starts', async () => {
    launcher.failNext = true;
    const ash = await player('Ash');
    const sword = await stashItem(ash, 0, 0);
    const refused = await play(ash, { carry: [sword] });
    expect(refused.statusCode).toBe(503);
    expect((await locationOf(sword)).location).toBe('stash');
    const { rows } = await harness.db.query<{ state: string }>('SELECT state FROM runs');
    expect(rows.map((row) => row.state)).toEqual(['cancelled']);
  });

  it('sends everything home for a player whose ticket ran out before they came in', async () => {
    const ash = await player('Ash');
    const sword = await stashItem(ash, 0, 0);
    const first = seatOf(await play(ash, { carry: [sword] }));
    await harness.db.query(
      `UPDATE instance_seats SET assigned_at = now() - interval '10 minutes' WHERE account_id = $1`,
      [ash.accountId],
    );
    await harness.db.query(`UPDATE instances SET open_until = now() - interval '1 second'`);
    const again = seatOf(await play(ash, { carry: [] }));
    expect(again.instance_id).not.toBe(first.instance_id);
    expect((await locationOf(sword)).location).toBe('stash');
    const { rows } = await harness.db.query<{ state: string }>(
      'SELECT state FROM runs ORDER BY started_at',
    );
    expect(rows.map((row) => row.state)).toEqual(['cancelled', 'active']);
  });
});

describe('the instance credential', () => {
  it('is the only way in: neither a forged token nor a player session opens anything', async () => {
    const ash = await player('Ash');
    const seat = seatOf(await play(ash));
    const forged = await asInstance(
      seat.instance_id,
      'GET',
      `/players/${ash.accountId}`,
      undefined,
      'f'.repeat(64),
    );
    expect(forged.statusCode).toBe(401);
    const session = await harness.app.inject({
      method: 'POST',
      url: `/v1/instances/${seat.instance_id}/floors`,
      headers: asDevice(ash),
      payload: { depth: 1, sources: typicalFloor(catalogue, 'forgotten_catacombs') },
    });
    expect(session.statusCode).toBe(401);
    const floors = await harness.db.query('SELECT 1 FROM instance_floors');
    expect(floors.rowCount).toBe(0);
  });

  it('opens nothing once the instance is over', async () => {
    const ash = await player('Ash');
    const seat = seatOf(await play(ash));
    await joined(seat.instance_id, ash);
    await asInstance(seat.instance_id, 'POST', '/events', { events: [{ kind: 'ended' }] });
    const late = await asInstance(seat.instance_id, 'POST', '/floors', {
      depth: 1,
      sources: [],
    });
    expect(late.statusCode).toBe(409);
    expect(late.json()).toEqual({ error: 'instance_over' });
  });
});

describe('the floor and its sources', () => {
  it('is kept once as the instance server built it, and checked against its biome', async () => {
    const ash = await player('Ash');
    const seat = seatOf(await play(ash));
    const tooRich = Array.from({ length: 400 }, () => ({ kind: 'container', table: 'urn_loot' }));
    const refused = await asInstance(seat.instance_id, 'POST', '/floors', {
      depth: 1,
      sources: tooRich,
    });
    expect(refused.statusCode).toBe(409);
    expect((refused.json() as { error: string }).error).toBe('floor_refused');
    const sources = await declare(seat.instance_id);
    const again = await asInstance(seat.instance_id, 'POST', '/floors', {
      depth: 1,
      sources: [{ kind: 'gold' }],
    });
    expect((again.json() as { sources: unknown[] }).sources).toHaveLength(sources.length);
  });

  it('is opened by the first to reach each source, and its loot lies on the floor', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const seat = seatOf(await play(ash));
    seatOf(await play(birch));
    await joined(seat.instance_id, ash, birch);
    const sources = await declare(seat.instance_id);
    // A source that gives something up: the first that does, opened by Ash.
    let opened = -1;
    let items: { id: string }[] = [];
    for (let index = 0; index < sources.length && opened === -1; index += 1) {
      if (sources[index]?.kind === 'gold') continue;
      const claim = await asInstance(seat.instance_id, 'POST', '/claims', {
        account_id: ash.accountId,
        depth: 1,
        index,
      });
      expect(claim.statusCode).toBe(201);
      items = (claim.json() as { items: { id: string }[] }).items;
      if (items.length > 0) opened = index;
    }
    expect(opened).toBeGreaterThanOrEqual(0);
    for (const item of items) {
      const lying = await locationOf(item.id);
      expect(lying.location).toBe('floor');
      expect(lying.dropped_in).toBe(seat.instance_id);
    }
    // Birch comes second: refused. Ash asking again is answered as before, making nothing.
    const second = await asInstance(seat.instance_id, 'POST', '/claims', {
      account_id: birch.accountId,
      depth: 1,
      index: opened,
    });
    expect(second.statusCode).toBe(409);
    expect(second.json()).toEqual({ error: 'already_claimed' });
    const repeat = await asInstance(seat.instance_id, 'POST', '/claims', {
      account_id: ash.accountId,
      depth: 1,
      index: opened,
    });
    expect(repeat.statusCode).toBe(200);
    const again = repeat.json() as { items: { id: string }[]; duplicate: boolean };
    expect(again.duplicate).toBe(true);
    expect(again.items.map((item) => item.id).sort()).toEqual(items.map((item) => item.id).sort());

    // Birch picks one up: theirs now, in their run; nobody can pick it up twice.
    const taken = items[0]!.id;
    const pickup = await asInstance(seat.instance_id, 'POST', '/pickups', {
      account_id: birch.accountId,
      item_id: taken,
    });
    expect(pickup.statusCode).toBe(200);
    const carried = await locationOf(taken);
    expect(carried.location).toBe('run');
    expect(carried.account_id).toBe(birch.accountId);
    const twice = await asInstance(seat.instance_id, 'POST', '/pickups', {
      account_id: ash.accountId,
      item_id: taken,
    });
    expect(twice.statusCode).toBe(404);
  });

  it('puts a pile of gold in the opener purse, and tipped gold in whoever picks it up', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const seat = seatOf(await play(ash));
    seatOf(await play(birch));
    await joined(seat.instance_id, ash, birch);
    const sources = await declare(seat.instance_id);
    const pileIndex = sources.findIndex((source) => source.kind === 'gold');
    const pile = await asInstance(seat.instance_id, 'POST', '/claims', {
      account_id: ash.accountId,
      depth: 1,
      index: pileIndex,
    });
    const found = (pile.json() as { gold: number; pile: string | null }).gold;
    expect(found).toBeGreaterThan(0);
    expect((pile.json() as { pile: string | null }).pile).toBeNull();

    // A container that tipped gold out: Birch takes it, once.
    let tipped: string | null = null;
    let amount = 0;
    for (let index = 0; index < sources.length && tipped === null; index += 1) {
      if (sources[index]?.kind !== 'container') continue;
      const claim = await asInstance(seat.instance_id, 'POST', '/claims', {
        account_id: ash.accountId,
        depth: 1,
        index,
      });
      const body = claim.json() as { gold: number; pile: string | null };
      tipped = body.pile;
      amount = body.gold;
    }
    expect(tipped).not.toBeNull();
    const picked = await asInstance(seat.instance_id, 'POST', '/gold', {
      account_id: birch.accountId,
      pile: tipped,
    });
    expect(picked.json()).toEqual({ gold: amount });
    const twice = await asInstance(seat.instance_id, 'POST', '/gold', {
      account_id: ash.accountId,
      pile: tipped,
    });
    expect(twice.statusCode).toBe(409);
    const purses = await harness.db.query<{ account_id: string; gold: number }>(
      `SELECT account_id, gold FROM runs WHERE state = 'active'`,
    );
    const purse = new Map(purses.rows.map((row) => [row.account_id, row.gold]));
    expect(purse.get(ash.accountId)).toBe(found);
    expect(purse.get(birch.accountId)).toBe(amount);
  });
});

describe('what a player puts down', () => {
  it('lies on the floor for anybody, but a bound thing cannot be put down', async () => {
    const ash = await player('Ash');
    const sword = await stashItem(ash, 0, 0);
    const keepsake = await stashItem(ash, 1, 0);
    await harness.db.query('UPDATE items SET bound = true WHERE id = $1', [keepsake]);
    const seat = seatOf(await play(ash, { carry: [sword, keepsake] }));
    await joined(seat.instance_id, ash);
    const bound = await asInstance(seat.instance_id, 'POST', '/drops', {
      account_id: ash.accountId,
      item_ids: [keepsake],
    });
    expect(bound.statusCode).toBe(409);
    expect(bound.json()).toEqual({ error: 'bound' });
    const dropped = await asInstance(seat.instance_id, 'POST', '/drops', {
      account_id: ash.accountId,
      item_ids: [sword],
    });
    expect(dropped.statusCode).toBe(200);
    expect((await locationOf(sword)).location).toBe('floor');
  });
});

describe('how a run in an instance ends', () => {
  it('brings everything carried home through the gate, picked up or packed', async () => {
    const ash = await player('Ash');
    const sword = await stashItem(ash, 0, 0);
    const seat = seatOf(await play(ash, { carry: [sword] }));
    await joined(seat.instance_id, ash);
    const settled = await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: ash.accountId,
      outcome: 'extracted',
    });
    expect(settled.statusCode).toBe(200);
    expect((settled.json() as { to_stash: string[] }).to_stash).toEqual([sword]);
    expect((await locationOf(sword)).location).toBe('stash');
    const again = await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: ash.accountId,
      outcome: 'died',
    });
    expect((again.json() as { already: boolean }).already).toBe(true);
    expect((await locationOf(sword)).location).toBe('stash');
  });

  it('leaves what a death forfeits on the floor, the safe box going home, the killer named', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const sword = await stashItem(ash, 0, 0);
    const ring = await stashItem(ash, 1, 0);
    const seat = seatOf(await play(ash, { carry: [sword, ring] }));
    seatOf(await play(birch));
    await joined(seat.instance_id, ash, birch);
    const settled = await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: ash.accountId,
      outcome: 'died',
      safe_box: [ring],
      killer: birch.accountId,
      unprovoked: true,
    });
    expect(settled.statusCode).toBe(200);
    const body = settled.json() as { dropped: { id: string }[]; to_stash: string[] };
    expect(body.dropped.map((item) => item.id)).toEqual([sword]);
    expect(body.to_stash).toEqual([ring]);
    expect((await locationOf(sword)).location).toBe('floor');
    expect((await locationOf(ring)).location).toBe('stash');
    const { rows } = await harness.db.query<{
      killer: string;
      cause: string;
      unprovoked: boolean;
      outcome: string;
    }>('SELECT killer, cause, unprovoked, outcome FROM instance_kills WHERE victim = $1', [
      ash.accountId,
    ]);
    expect(rows).toEqual([
      { killer: birch.accountId, cause: 'player', unprovoked: true, outcome: 'died' },
    ]);
    // What fell is anybody's: Birch takes the sword.
    const pickup = await asInstance(seat.instance_id, 'POST', '/pickups', {
      account_id: birch.accountId,
      item_id: sword,
    });
    expect(pickup.statusCode).toBe(200);
    expect((await locationOf(sword)).account_id).toBe(birch.accountId);
  });

  it('records a creature, and walking away, as what ended a run', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const seat = seatOf(await play(ash));
    seatOf(await play(birch));
    await joined(seat.instance_id, ash, birch);
    await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: ash.accountId,
      outcome: 'died',
      creature: 'skeleton_warrior',
    });
    await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: birch.accountId,
      outcome: 'abandoned',
    });
    const { rows } = await harness.db.query<{ cause: string; creature: string | null }>(
      'SELECT cause, creature FROM instance_kills ORDER BY id',
    );
    expect(rows).toEqual([
      { cause: 'creature', creature: 'skeleton_warrior' },
      { cause: 'abandoned', creature: null },
    ]);
  });
});

describe('when the instance ends', () => {
  it('sends an insured item nobody took home, and leaves one somebody took with them', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const kept = await stashItem(ash, 0, 0);
    const taken = await stashItem(ash, 1, 0);
    const bare = await stashItem(ash, 2, 0);
    for (const item of [kept, taken]) {
      await harness.db.query(
        `INSERT INTO insurance_policies (account_id, item_id, premium) VALUES ($1, $2, 0)`,
        [ash.accountId, item],
      );
    }
    const seat = seatOf(await play(ash, { carry: [kept, taken, bare] }));
    seatOf(await play(birch));
    await joined(seat.instance_id, ash, birch);
    await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: ash.accountId,
      outcome: 'died',
      killer: birch.accountId,
    });
    for (const item of [kept, taken, bare]) expect((await locationOf(item)).location).toBe('floor');
    await asInstance(seat.instance_id, 'POST', '/pickups', {
      account_id: birch.accountId,
      item_id: taken,
    });
    await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: birch.accountId,
      outcome: 'extracted',
    });
    await asInstance(seat.instance_id, 'POST', '/events', { events: [{ kind: 'ended' }] });

    const home = await locationOf(kept);
    expect(home.location).toBe('stash');
    expect(home.account_id).toBe(ash.accountId);
    const looted = await locationOf(taken);
    expect(looted.location).toBe('stash');
    expect(looted.account_id).toBe(birch.accountId);
    expect((await locationOf(bare)).location).toBe('lost');
    const { rows } = await harness.db.query<{ item_id: string; looted_by_another: boolean }>(
      'SELECT item_id, looted_by_another FROM insurance_policies ORDER BY item_id',
    );
    const looter = new Map(rows.map((row) => [row.item_id, row.looted_by_another]));
    expect(looter.get(kept)).toBe(false);
    expect(looter.get(taken)).toBe(true);
  });

  it('abandons a run left open in it, and cancels one whose player never came in', async () => {
    const ash = await player('Ash');
    const birch = await player('Birch');
    const sword = await stashItem(ash, 0, 0);
    const axe = await stashItem(birch, 0, 0);
    const seat = seatOf(await play(ash, { carry: [sword] }));
    seatOf(await play(birch, { carry: [axe] }));
    await joined(seat.instance_id, ash);
    await asInstance(seat.instance_id, 'POST', '/events', { events: [{ kind: 'ended' }] });
    // Ash came in and never left by the gate: a death, and what he carried is lost.
    expect((await locationOf(sword)).location).toBe('lost');
    // Birch never came in: as if nothing had been packed.
    expect((await locationOf(axe)).location).toBe('stash');
    const { rows } = await harness.db.query<{ account_id: string; state: string }>(
      'SELECT account_id, state FROM runs',
    );
    const states = new Map(rows.map((row) => [row.account_id, row.state]));
    expect(states.get(ash.accountId)).toBe('abandoned');
    expect(states.get(birch.accountId)).toBe('cancelled');
  });
});

describe('a character in an instance (decision 0069)', () => {
  /** A named player with a Knight made the way the camp makes one, kit and all. */
  async function knight(name: string): Promise<RegisteredDevice> {
    nextAddress += 1;
    const device = await registerDevice(
      harness.app,
      `10.31.${Math.floor(nextAddress / 250)}.${nextAddress % 250}`,
    );
    await harness.db.query('UPDATE accounts SET username = $1 WHERE id = $2', [
      name,
      device.accountId,
    ]);
    const made = await harness.app.inject({
      method: 'POST',
      url: '/v1/characters',
      headers: asDevice(device),
      payload: { classId: 'knight' },
    });
    expect(made.statusCode, made.body).toBe(200);
    return device;
  }

  async function kitIds(device: RegisteredDevice): Promise<Map<string, string>> {
    const { rows } = await harness.db.query<{ id: string; definition: string }>(
      `SELECT id, definition FROM items WHERE account_id = $1 AND kit_of IS NOT NULL`,
      [device.accountId],
    );
    return new Map(rows.map((row) => [row.definition, row.id]));
  }

  it('is needed to go down: PLAY without one is refused, and writes nothing', async () => {
    nextAddress += 1;
    const device = await registerDevice(harness.app, `10.32.0.${nextAddress % 250}`);
    await harness.db.query('UPDATE accounts SET username = $1 WHERE id = $2', [
      'Nobody',
      device.accountId,
    ]);
    const refused = await play(device);
    expect(refused.statusCode).toBe(409);
    expect(refused.json()).toEqual({ error: 'needs_character' });
    expect(launcher.launched).toHaveLength(0);
  });

  it('tells the instance server its class and its look with the loadout', async () => {
    const ash = await knight('Ash');
    // Decision 0072: others see the class's body in the colours it was made in.
    const look = { cloth: 1, leather: 0, metal: 4, skin: 2 };
    await harness.db.query('UPDATE characters SET look = $2 WHERE account_id = $1', [
      ash.accountId,
      JSON.stringify(look),
    ]);
    const seat = seatOf(await play(ash));
    const loadout = await asInstance(seat.instance_id, 'GET', `/players/${ash.accountId}`);
    expect(loadout.statusCode).toBe(200);
    const character = (loadout.json() as { character: { classId: string; look: unknown } })
      .character;
    expect(character.classId).toBe('knight');
    expect(character.look).toEqual(look);
  });

  it('cannot put its kit down for someone else', async () => {
    const ash = await knight('Ash');
    const sword = (await kitIds(ash)).get('iron_sword')!;
    const seat = seatOf(await play(ash, { carry: [sword] }));
    await joined(seat.instance_id, ash);
    const refused = await asInstance(seat.instance_id, 'POST', '/drops', {
      account_id: ash.accountId,
      item_ids: [sword],
    });
    expect(refused.statusCode).toBe(409);
    expect(refused.json()).toEqual({ error: 'kit' });
  });

  it('dies with a death there, and its kit is lost rather than left on the floor', async () => {
    const ash = await knight('Ash');
    const kit = await kitIds(ash);
    const sword = kit.get('iron_sword')!;
    const found = await stashItem(ash, 11, 9);
    const seat = seatOf(await play(ash, { carry: [sword, found] }));
    await joined(seat.instance_id, ash);
    const settled = await asInstance(seat.instance_id, 'POST', '/settlements', {
      account_id: ash.accountId,
      outcome: 'died',
    });
    expect(settled.statusCode).toBe(200);
    const body = settled.json() as { dropped: { id: string }[] };
    expect(body.dropped.map((item) => item.id)).toEqual([found]);
    expect((await locationOf(found)).location).toBe('floor');
    for (const id of kit.values()) expect((await locationOf(id)).location).toBe('lost');
    const { rows } = await harness.db.query<{ died: boolean }>(
      `SELECT died_at IS NOT NULL AS died FROM characters WHERE account_id = $1`,
      [ash.accountId],
    );
    expect(rows).toEqual([{ died: true }]);
  });
});

describe('runs a player machine drives itself', () => {
  it('are refused wherever runs are played in instances, as a deployed server plays them', async () => {
    const deployed = await startHarness({ config: { clientRuns: false } });
    try {
      const device = await registerDevice(deployed.app, '10.31.0.1');
      const start = await deployed.app.inject({
        method: 'POST',
        url: '/v1/runs',
        headers: asDevice(device),
        payload: { biome: 'forgotten_catacombs' },
      });
      expect(start.statusCode).toBe(410);
      expect(start.json()).toEqual({ error: 'played_in_instances' });
      const runId = '00000000-0000-4000-8000-000000000000';
      for (const path of ['floor', 'claims', 'extract', 'die', 'abandon', 'descend']) {
        const answer = await deployed.app.inject({
          method: 'POST',
          url: `/v1/runs/${runId}/${path}`,
          headers: asDevice(device),
          payload: path === 'floor' ? { sources: [] } : path === 'claims' ? { index: 0 } : {},
        });
        expect(answer.statusCode, path).toBe(410);
      }
      // The stash and the run now open are still the player's to see.
      const stash = await deployed.app.inject({
        method: 'GET',
        url: '/v1/stash',
        headers: asDevice(device),
      });
      expect(stash.statusCode).toBe(200);
    } finally {
      await deployed.close();
    }
  });
});
