/**
 * Arrows (decision 0070): what an instance server tells the service of a bow's arrows, and the
 * rules the service keeps whatever it is told.
 *
 * - A bundle's count is only ever lowered, what it falls by is the run's arrows spent, and a
 *   bundle spent to nothing is consumed.
 * - Arrows fallen whole are laid on the floor, as a bundle of their own or added to one lying
 *   close by, and never more than the run has loosed.
 * - A bundle gathered into one carried goes in whole, or not at all.
 * - A run settles on the count each bundle holds as it ends.
 * - A Ranger is given thirty arrows in two bundles; the quartermaster sells a bundle whole and
 *   buys a part bundle back for its share.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  registerDevice,
  startHarness,
  testCatalogue,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import type { Launcher, LaunchRequest } from '../src/instances/launcher.js';
import type { InstanceSettings } from '../src/config.js';
import type { Catalogue } from '../src/content/catalogue.js';
import { sellPrice } from '../src/economy/gold.js';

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
  ticketSecret: 'a ticket secret for the arrows suite, long enough to be a secret',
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
  for (let port = 17400; port < 17430; port += 1) launcher.release(port);
});

let nextAddress = 0;

/** A player with a Ranger, made as a player makes one. */
async function ranger(name: string): Promise<RegisteredDevice> {
  nextAddress += 1;
  const device = await registerDevice(harness.app, `10.40.0.${nextAddress % 250}`);
  await harness.db.query('UPDATE accounts SET username = $1 WHERE id = $2', [
    name,
    device.accountId,
  ]);
  const made = await harness.app.inject({
    method: 'POST',
    url: '/v1/characters',
    headers: asDevice(device),
    payload: { classId: 'ranger' },
  });
  expect(made.statusCode, made.body).toBe(200);
  return device;
}

interface Bundle {
  id: string;
  charges_remaining: number;
  location: string;
  kit_of: string | null;
  merged_into: string | null;
  dropped_in: string | null;
}

async function bundles(device: RegisteredDevice): Promise<Bundle[]> {
  const { rows } = await harness.db.query<Bundle>(
    `SELECT id, charges_remaining, location, kit_of, merged_into, dropped_in FROM items
      WHERE account_id = $1 AND definition = 'arrows' ORDER BY charges_remaining DESC`,
    [device.accountId],
  );
  return rows;
}

async function bundle(id: string): Promise<Bundle> {
  const { rows } = await harness.db.query<Bundle>(
    `SELECT id, charges_remaining, location, kit_of, merged_into, dropped_in FROM items
      WHERE id = $1`,
    [id],
  );
  return rows[0]!;
}

async function tally(device: RegisteredDevice): Promise<{ spent: number; fallen: number }> {
  const { rows } = await harness.db.query<{ ammo_spent: number; ammo_fallen: number }>(
    'SELECT ammo_spent, ammo_fallen FROM runs WHERE account_id = $1',
    [device.accountId],
  );
  return { spent: rows[0]!.ammo_spent, fallen: rows[0]!.ammo_fallen };
}

/** Goes into an instance carrying every bundle of arrows in the stash; answers the instance. */
async function goDown(device: RegisteredDevice): Promise<string> {
  const carry = (await bundles(device)).map((each) => each.id);
  const response = await harness.app.inject({
    method: 'POST',
    url: '/v1/play',
    headers: asDevice(device),
    payload: { carry },
  });
  expect(response.statusCode, response.body).toBe(200);
  const instanceId = (response.json() as { instance_id: string }).instance_id;
  await asInstance(instanceId, 'POST', '/events', {
    events: [{ kind: 'joined', account_id: device.accountId }],
  });
  return instanceId;
}

async function asInstance(
  instanceId: string,
  method: 'GET' | 'POST',
  path: string,
  payload?: unknown,
) {
  const launched = launcher.launched.find((each) => each.instanceId === instanceId);
  if (launched === undefined) throw new Error('not launched here');
  return harness.app.inject({
    method,
    url: `/v1/instances/${instanceId}${path}`,
    headers: { authorization: `Bearer ${launched.token}` },
    ...(payload === undefined ? {} : { payload: payload as Record<string, unknown> }),
  });
}

async function spend(
  instanceId: string,
  device: RegisteredDevice,
  itemId: string,
  remaining: number,
) {
  return asInstance(instanceId, 'POST', '/ammo', {
    account_id: device.accountId,
    item_id: itemId,
    remaining,
  });
}

async function fall(instanceId: string, device: RegisteredDevice, count: number, into?: string) {
  return asInstance(instanceId, 'POST', '/fallen-arrows', {
    account_id: device.accountId,
    definition: 'arrows',
    count,
    ...(into === undefined ? {} : { into }),
  });
}

describe('a Ranger and the quartermaster', () => {
  it('gives a Ranger a bow, leathers, a torch and thirty arrows in two bundles', async () => {
    const ash = await ranger('Ash');
    const { rows } = await harness.db.query<{ definition: string; kit_of: string | null }>(
      `SELECT definition, kit_of FROM items WHERE account_id = $1 AND location = 'stash'`,
      [ash.accountId],
    );
    expect(rows.map((row) => row.definition).sort()).toEqual(
      ['archer_hood', 'archer_jerkin', 'arrows', 'arrows', 'hunting_bow', 'pitch_torch'].sort(),
    );
    expect(rows.every((row) => row.kit_of !== null)).toBe(true);
    expect((await bundles(ash)).map((each) => each.charges_remaining)).toEqual([20, 10]);
  });

  it('sells a bundle whole, and buys a part bundle back for its share', async () => {
    expect(catalogue.store.some((offer) => offer.definition === 'arrows')).toBe(true);
    const whole = sellPrice(catalogue, 'arrows', 1, 1, 20);
    const last = sellPrice(catalogue, 'arrows', 1, 1, 1);
    const shelf = catalogue.store.find((offer) => offer.definition === 'arrows')!.price;
    expect(whole).toBeLessThan(shelf);
    expect(last).toBeLessThan(whole);
    // Counted whole when no count is given, as the simulation prices the shelf.
    expect(sellPrice(catalogue, 'arrows', 1, 1)).toBe(whole);
  });
});

describe('arrows in an instance', () => {
  it('lowers a bundle, counts what was loosed, never raises it, and consumes an empty one', async () => {
    const ash = await ranger('Ash');
    const instanceId = await goDown(ash);
    const [full, ten] = await bundles(ash);
    expect((await spend(instanceId, ash, full!.id, 17)).statusCode).toBe(200);
    expect((await bundle(full!.id)).charges_remaining).toBe(17);
    // A word that arrives late, or twice, changes nothing.
    expect((await spend(instanceId, ash, full!.id, 19)).statusCode).toBe(200);
    expect((await bundle(full!.id)).charges_remaining).toBe(17);
    const emptied = await spend(instanceId, ash, ten!.id, 0);
    expect(emptied.statusCode).toBe(200);
    expect(emptied.json()).toEqual({ item: null });
    expect((await bundle(ten!.id)).location).toBe('consumed');
    expect(await tally(ash)).toEqual({ spent: 13, fallen: 0 });
  });

  it('refuses what is not a carried bundle of arrows', async () => {
    const ash = await ranger('Ash');
    const instanceId = await goDown(ash);
    const { rows } = await harness.db.query<{ id: string }>(
      `SELECT id FROM items WHERE account_id = $1 AND definition = 'hunting_bow'`,
      [ash.accountId],
    );
    const bow = await spend(instanceId, ash, rows[0]!.id, 0);
    // The bow stayed in the stash: not carried, so nothing to spend.
    expect(bow.statusCode).toBe(409);
    expect(bow.json()).toMatchObject({ error: 'not_carried' });
  });

  it('lays fallen arrows, adds to a bundle lying close by, and never more than were loosed', async () => {
    const ash = await ranger('Ash');
    const instanceId = await goDown(ash);
    const [full] = await bundles(ash);
    const none = await fall(instanceId, ash, 1);
    expect(none.statusCode).toBe(409);
    expect(none.json()).toMatchObject({ error: 'too_many_arrows' });
    await spend(instanceId, ash, full!.id, 17);
    const laid = await fall(instanceId, ash, 1);
    expect(laid.statusCode, laid.body).toBe(200);
    const lying = (laid.json() as { item: { id: string; charges: number } }).item;
    expect(lying.charges).toBe(1);
    expect((await bundle(lying.id)).dropped_in).toBe(instanceId);
    expect((await bundle(lying.id)).kit_of).toBeNull();
    const added = await fall(instanceId, ash, 2, lying.id);
    expect((added.json() as { item: { id: string; charges: number } }).item).toMatchObject({
      id: lying.id,
      charges: 3,
    });
    expect((await fall(instanceId, ash, 1)).statusCode).toBe(409);
    expect(await tally(ash)).toEqual({ spent: 3, fallen: 3 });
  });

  it('gathers a bundle into one carried whole, and refuses one with no room', async () => {
    const ash = await ranger('Ash');
    const instanceId = await goDown(ash);
    const [full, ten] = await bundles(ash);
    await spend(instanceId, ash, full!.id, 15);
    const lying = ((await fall(instanceId, ash, 3)).json() as { item: { id: string } }).item.id;
    // A kit bundle keeps to itself: found arrows never become kit.
    const refused = await asInstance(instanceId, 'POST', '/pickups', {
      account_id: ash.accountId,
      item_id: lying,
      into: full!.id,
    });
    expect(refused.statusCode).toBe(409);
    expect(refused.json()).toMatchObject({ error: 'cannot_merge' });
    expect((await bundle(lying)).location).toBe('floor');
    // Taken as itself, then another fall gathered into it.
    const taken = await asInstance(instanceId, 'POST', '/pickups', {
      account_id: ash.accountId,
      item_id: lying,
    });
    expect(taken.statusCode).toBe(200);
    const more = ((await fall(instanceId, ash, 2)).json() as { item: { id: string } }).item.id;
    const merged = await asInstance(instanceId, 'POST', '/pickups', {
      account_id: ash.accountId,
      item_id: more,
      into: lying,
    });
    expect(merged.statusCode, merged.body).toBe(200);
    expect((merged.json() as { item: { id: string; charges: number } }).item).toMatchObject({
      id: lying,
      charges: 5,
    });
    expect(await bundle(more)).toMatchObject({ location: 'consumed', merged_into: lying });
    expect((await bundle(ten!.id)).charges_remaining).toBe(10);
  });

  it('settles a run on what each bundle holds as it ends', async () => {
    const ash = await ranger('Ash');
    const instanceId = await goDown(ash);
    const [full, ten] = await bundles(ash);
    const settled = await asInstance(instanceId, 'POST', '/settlements', {
      account_id: ash.accountId,
      outcome: 'extracted',
      ammo: { [full!.id]: 12, [ten!.id]: 0 },
    });
    expect(settled.statusCode, settled.body).toBe(200);
    expect(await bundle(full!.id)).toMatchObject({ charges_remaining: 12, location: 'stash' });
    expect((await bundle(ten!.id)).location).toBe('consumed');
  });
});
