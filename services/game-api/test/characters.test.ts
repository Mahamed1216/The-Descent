/**
 * Characters (decision 0069): an account plays one living character at a time, of a class, whose
 * kit is minted into the stash once and is never sold, listed, insured, bound, re-rolled, dyed or
 * raised; and a character dies with its delver, every way a run can end in a death.
 *
 * - Making a character mints its class's kit into the stash, marked with it; the stash answer
 *   names the character and the kit.
 * - A second living character, a class nobody can be, one not yet playable, and a stash without
 *   room for the whole kit are refused, and refused whole.
 * - The kit is refused everywhere it could be turned into something else.
 * - A death or an abandonment ends the character and loses what is left of its kit; the stash,
 *   and the organ in the body, stay. An extraction ends nothing.
 */

import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  declareTypicalFloor,
  registerDevice,
  startHarness,
  testCatalogue,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { linkWallet, recordHolding } from '../src/economy/entry.js';
import { sweepExpiredRuns } from '../src/runs/store.js';
import { CharacterRefused, makeCharacter } from '../src/characters/characters.js';
import type { Catalogue } from '../src/content/catalogue.js';

const ONE = 10n ** 18n;
const BIOME = 'forgotten_catacombs';

let harness: Harness;

beforeAll(async () => {
  harness = await startHarness();
});
afterAll(async () => harness.close());
beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

/** A device that holds enough to be let in. */
async function player(): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  return device;
}

async function post(
  device: RegisteredDevice,
  url: string,
  payload: Record<string, unknown> = {},
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'POST',
    url,
    headers: { ...asDevice(device), 'idempotency-key': randomUUID() },
    payload,
  });
  return { status: response.statusCode, body: response.json() };
}

async function make(device: RegisteredDevice, classId: string) {
  return post(device, '/v1/characters', { classId });
}

interface StashAnswer {
  character: { id: string; classId: string } | null;
  fallen: { id: string; classId: string; diedAt: number }[];
  items: { id: string; definition: string; kitOf?: string }[];
  installed_organ: { id: string } | null;
}

async function stash(device: RegisteredDevice): Promise<StashAnswer> {
  const response = await harness.app.inject({
    method: 'GET',
    url: '/v1/stash',
    headers: asDevice(device),
  });
  expect(response.statusCode).toBe(200);
  return response.json() as StashAnswer;
}

async function kitOf(device: RegisteredDevice): Promise<{ id: string; definition: string }[]> {
  return (await stash(device)).items.filter((item) => item.kitOf !== undefined);
}

async function locationOf(itemId: string): Promise<string> {
  const { rows } = await harness.db.query<{ location: string }>(
    'SELECT location FROM items WHERE id = $1',
    [itemId],
  );
  return rows[0]!.location;
}

async function startRun(device: RegisteredDevice, carry: string[] = []): Promise<string> {
  const response = await harness.app.inject({
    method: 'POST',
    url: '/v1/runs',
    headers: asDevice(device),
    payload: { biome: BIOME, carry },
  });
  expect(response.statusCode, response.body).toBe(201);
  const run = (response.json() as { run: { id: string } }).run;
  await declareTypicalFloor(harness.app, device, run.id, BIOME);
  return run.id;
}

async function end(device: RegisteredDevice, runId: string, how: 'die' | 'abandon' | 'extract') {
  const response = await harness.app.inject({
    method: 'POST',
    url: `/v1/runs/${runId}/${how}`,
    headers: asDevice(device),
  });
  expect(response.statusCode, response.body).toBe(200);
}

describe('making a character', () => {
  it('mints the class kit into the stash, marked with the character', async () => {
    const device = await player();
    const made = await make(device, 'knight');
    expect(made.status, JSON.stringify(made.body)).toBe(200);
    const character = made.body['character'] as { id: string; classId: string };
    expect(character.classId).toBe('knight');

    const answer = await stash(device);
    expect(answer.character?.id).toBe(character.id);
    const kit = answer.items.filter((item) => item.kitOf === character.id);
    expect(kit.map((item) => item.definition).sort()).toEqual(
      ['grave_shield', 'iron_sword', 'knight_cuirass', 'knight_helm', 'pitch_torch'].sort(),
    );
    const { rows } = await harness.db.query<{ rarity: number; condition: number }>(
      'SELECT rarity, condition FROM items WHERE kit_of = $1',
      [character.id],
    );
    for (const row of rows) {
      expect(row.rarity).toBe(0);
      expect(row.condition).toBeCloseTo(0.8);
    }
  });

  it('refuses a second living character, and makes nothing', async () => {
    const device = await player();
    await make(device, 'knight');
    const again = await make(device, 'assassin');
    expect(again.status).toBe(409);
    expect(again.body['error']).toBe('already_living');
    expect(await kitOf(device)).toHaveLength(5);
  });

  it('refuses a class nobody can be, and one not yet playable', async () => {
    const device = await player();
    const unknown = await make(device, 'necromancer');
    expect(unknown.status).toBe(400);
    expect(unknown.body['error']).toBe('unknown_class');
    // Every class shipped is playable now (decision 0071); one listed before it is ready is not.
    const shipped = await testCatalogue();
    const knight = shipped.classes.byId.get('knight')!;
    const byId = new Map(shipped.classes.byId);
    byId.set('oracle', { ...knight, id: 'oracle', playable: false });
    const listed: Catalogue = { ...shipped, classes: { ...shipped.classes, byId } };
    await expect(
      makeCharacter(harness.db, listed, device.accountId, 'oracle'),
    ).rejects.toBeInstanceOf(CharacterRefused);
    await expect(
      makeCharacter(harness.db, listed, device.accountId, 'oracle'),
    ).rejects.toMatchObject({ code: 'not_playable' });
    expect((await stash(device)).character).toBeNull();
  });

  it('gives a Mystic an ash staff, a robe, two mana draughts and a torch', async () => {
    const device = await player();
    const made = await make(device, 'mystic');
    expect(made.status).toBe(200);
    expect((await kitOf(device)).map((item) => item.definition).sort()).toEqual(
      ['ash_staff', 'mana_draught', 'mana_draught', 'novice_robe', 'pitch_torch'].sort(),
    );
  });

  it('refuses whole when the stash has no room for the whole kit', async () => {
    const device = await player();
    // Every cell of the twelve by ten stash taken by something one cell wide.
    const values: string[] = [];
    for (let y = 0; y < 10; y += 1) {
      for (let x = 0; x < 12; x += 1) {
        values.push(
          `('${device.accountId}', 'healing_draught', 1, 0.5, 1, 'stash', ${x}, ${y}, 'test')`,
        );
      }
    }
    await harness.db.query(
      `INSERT INTO items (account_id, definition, rarity, quality, condition, location,
                          stash_x, stash_y, minted_from) VALUES ${values.join(', ')}`,
    );
    const made = await make(device, 'knight');
    expect(made.status).toBe(409);
    expect(made.body['error']).toBe('no_room');
    const { rows } = await harness.db.query<{ n: number }>(
      `SELECT (SELECT count(*) FROM characters)::int
            + (SELECT count(*) FROM items WHERE kit_of IS NOT NULL)::int AS n`,
    );
    expect(rows[0]!.n).toBe(0);
  });
});

describe('the kit is used and repaired, and nothing more', () => {
  it('is never sold to the quartermaster', async () => {
    const device = await player();
    await make(device, 'knight');
    const sword = (await kitOf(device)).find((item) => item.definition === 'iron_sword')!;
    const sold = await post(device, '/v1/store/sell', { itemId: sword.id });
    expect(sold.status).toBe(409);
    expect(sold.body['error']).toBe('kit');
    expect(await locationOf(sword.id)).toBe('stash');
  });

  it('is never listed on the market', async () => {
    const device = await player();
    await make(device, 'knight');
    const sword = (await kitOf(device)).find((item) => item.definition === 'iron_sword')!;
    const listed = await post(device, '/v1/market/listings', {
      item: sword.id,
      format: 'fixed',
      price: 100,
      hours: 24,
    });
    expect(listed.status).toBe(409);
    expect(listed.body['error']).toBe('kit');
  });

  it('is never insured, bound, re-rolled, dyed or raised', async () => {
    const device = await player();
    await make(device, 'knight');
    const kit = await kitOf(device);
    const sword = kit.find((item) => item.definition === 'iron_sword')!;
    const torch = kit.find((item) => item.definition === 'pitch_torch')!;
    for (const [item, act, payload] of [
      [sword, 'insure', {}],
      [sword, 'bind', {}],
      [sword, 'reroll', {}],
      [sword, 'dye', { dye: 'ash_grey' }],
      [torch, 'upgrade-light', {}],
    ] as const) {
      const answer = await post(device, `/v1/items/${item.id}/${act}`, payload);
      expect(answer.status, act).toBe(409);
      expect(answer.body['error'], act).toBe('kit');
    }
  });
});

describe('a character dies with its delver', () => {
  it('dies with a death: its kit is lost, the stash and the fallen kept', async () => {
    const device = await player();
    const made = await make(device, 'knight');
    const character = made.body['character'] as { id: string };
    const kit = await kitOf(device);
    const sword = kit.find((item) => item.definition === 'iron_sword')!;

    const run = await startRun(device, [sword.id]);
    await end(device, run, 'die');

    const answer = await stash(device);
    expect(answer.character).toBeNull();
    expect(answer.fallen.map((each) => each.id)).toEqual([character.id]);
    expect(answer.items.filter((item) => item.kitOf !== undefined)).toHaveLength(0);
    for (const item of kit) expect(await locationOf(item.id)).toBe('lost');

    // And the next is made with a fresh kit.
    const next = await make(device, 'assassin');
    expect(next.status).toBe(200);
    expect(await kitOf(device)).toHaveLength(5);
  });

  it('dies with an abandonment', async () => {
    const device = await player();
    await make(device, 'assassin');
    await end(device, await startRun(device), 'abandon');
    expect((await stash(device)).character).toBeNull();
  });

  it('lives on after an extraction', async () => {
    const device = await player();
    const made = await make(device, 'knight');
    const run = await startRun(device);
    await end(device, run, 'extract');
    const answer = await stash(device);
    expect(answer.character?.id).toBe((made.body['character'] as { id: string }).id);
    expect(await kitOf(device)).toHaveLength(5);
  });

  it('dies when a run left behind expires', async () => {
    const device = await player();
    await make(device, 'knight');
    const run = await startRun(device);
    await harness.db.query(
      `UPDATE runs SET expires_at = now() - interval '1 minute' WHERE id = $1`,
      [run],
    );
    expect(await sweepExpiredRuns(harness.db)).toBe(1);
    expect((await stash(device)).character).toBeNull();
    expect(await kitOf(device)).toHaveLength(0);
  });

  it('takes a kit piece home in the safe box, and it crumbles with the rest', async () => {
    const device = await player();
    await make(device, 'knight');
    const helm = (await kitOf(device)).find((item) => item.definition === 'knight_helm')!;
    const run = await startRun(device, [helm.id]);
    await harness.db.query('UPDATE items SET in_safe_box = true WHERE id = $1', [helm.id]);
    await end(device, run, 'die');
    expect(await locationOf(helm.id)).toBe('lost');
  });

  it('leaves the organ in the body for the next character', async () => {
    const device = await player();
    await make(device, 'knight');
    const { rows } = await harness.db.query<{ id: string }>(
      `INSERT INTO items (account_id, definition, rarity, quality, condition, location, minted_from)
       VALUES ($1, 'eye_of_cthulhu', 4, 0.5, 1, 'body', 'test') RETURNING id`,
      [device.accountId],
    );
    const organ = rows[0]!.id;
    await harness.db.query('UPDATE accounts SET installed_organ_item = $1 WHERE id = $2', [
      organ,
      device.accountId,
    ]);
    await end(device, await startRun(device), 'die');
    const answer = await stash(device);
    expect(answer.character).toBeNull();
    expect(answer.installed_organ?.id).toBe(organ);
  });
});
