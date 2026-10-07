/**
 * The crucible (decision 0039): reagents carried and banked, capped books and pages, and every
 * attempt charged, burnt and recorded, decided on the server.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { randomUUID } from 'node:crypto';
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
import {
  audit,
  balanceOf,
  purseFor,
  record,
  supplyOf as tokenSupply,
  systemPurse,
} from '../src/economy/ledger.js';
import { inTransaction } from '../src/db.js';
import { Rng } from '../src/content/rng.js';
import { craft, feeOf, CraftRefused } from '../src/crafting/craft.js';
import { mintCopy, mintFind } from '../src/crafting/supply.js';
import { settleBurnsOnChain } from '../src/economy/burns.js';
import { rollRecipeOfTier, rollReagents } from '../src/items/roll.js';
import type { Catalogue, RecipeLine } from '../src/content/catalogue.js';

const ONE = 10n ** 18n;
const BIOME = 'forgotten_catacombs';

let harness: Harness;
let catalogue: Catalogue;

beforeAll(async () => {
  catalogue = await testCatalogue();
  harness = await startHarness();
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

/** A player who may play, with `coin` whole tokens in their purse. */
async function player(coin = 10_000n): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  if (coin > 0n) {
    await record(harness.db, {
      from: { purseId: await systemPurse(harness.db, 'treasury') },
      to: { purseId: await purseFor(harness.db, device.accountId) },
      amount: String(coin * ONE),
      reason: 'bounty',
    });
  }
  return device;
}

async function giveReagents(device: RegisteredDevice, reagents: Record<string, number>) {
  for (const [reagent, count] of Object.entries(reagents)) {
    await harness.db.query(
      `INSERT INTO reagent_wallets (account_id, reagent, count) VALUES ($1, $2, $3)
       ON CONFLICT (account_id, reagent) DO UPDATE SET count = EXCLUDED.count`,
      [device.accountId, reagent, count],
    );
  }
}

let placed = 0;

/** Puts one of `definition` in the stash, in the next free column of the bottom rows. */
async function giveItem(device: RegisteredDevice, definition: string): Promise<string> {
  const x = placed % 12;
  const y = 8 + (Math.floor(placed / 12) % 2);
  placed += 1;
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                        charges_remaining, location, stash_x, stash_y, minted_from)
     VALUES ($1, $2, 1, 0.5, 1, '[]'::jsonb, -1, 'stash', $3, $4, 'test') RETURNING id`,
    [device.accountId, definition, x, y],
  );
  return rows[0]?.id ?? '';
}

async function attempt(
  device: RegisteredDevice,
  mixture: RecipeLine[],
  key: string = randomUUID(),
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'POST',
    url: '/v1/crafting/attempt',
    headers: { ...asDevice(device), 'idempotency-key': key },
    payload: { mixture },
  });
  return { status: response.statusCode, body: response.json() };
}

async function reagentCount(device: RegisteredDevice, reagent: string): Promise<number> {
  const { rows } = await harness.db.query<{ count: number }>(
    `SELECT count FROM reagent_wallets WHERE account_id = $1 AND reagent = $2`,
    [device.accountId, reagent],
  );
  return rows[0]?.count ?? 0;
}

async function coinOf(device: RegisteredDevice): Promise<bigint> {
  return BigInt(await balanceOf(harness.db, await purseFor(harness.db, device.accountId)));
}

function recipeLines(id: string): RecipeLine[] {
  const recipe = catalogue.crafting.recipes.get(id);
  if (recipe === undefined) throw new Error(`no recipe ${id}`);
  return recipe.lines.map((line) => ({ ...line }));
}

function asReagents(lines: RecipeLine[]): Record<string, number> {
  return Object.fromEntries(
    lines
      .filter((line) => catalogue.items.get(line.ingredient)?.kind === 'reagent')
      .map((line) => [line.ingredient, line.quantity]),
  );
}

/** What waits in burn_pending for the vault to burn it (decision 0050). */
async function pendingBurn(): Promise<bigint> {
  const { rows } = await harness.db.query<{ balance: string }>(
    `SELECT balance::text FROM purses WHERE kind = 'burn_pending' AND account_id IS NULL`,
  );
  return BigInt(rows[0]?.balance ?? '0');
}

describe('a craft from the book', () => {
  it('takes, burns its fee, uses up what went in, and keeps the book', async () => {
    const device = await player();
    const lines = recipeLines('blacksteel');
    await giveReagents(device, asReagents(lines));
    const book = await giveItem(device, 'book_blacksteel');
    const burnedBefore = BigInt((await tokenSupply(harness.db)).burned);
    const coinBefore = await coinOf(device);

    const made = await attempt(device, lines);
    expect(made.status).toBe(201);
    expect(made.body['result']).toBe('crafted');
    const items = made.body['items'] as {
      definition: string;
      rarity: number;
      craftedFrom: string;
    }[];
    expect(items).toHaveLength(1);
    expect(items[0]).toMatchObject({
      definition: 'blacksteel_longsword',
      craftedFrom: 'blacksteel',
    });
    expect(items[0]?.rarity).toBeGreaterThanOrEqual(3);

    const fee = BigInt(feeOf(catalogue, lines)) * ONE;
    expect(await coinOf(device)).toBe(coinBefore - fee);
    expect(BigInt((await tokenSupply(harness.db)).burned)).toBe(burnedBefore + fee);
    expect(await audit(harness.db)).toBe(true);
    for (const line of lines) expect(await reagentCount(device, line.ingredient)).toBe(0);
    const { rows } = await harness.db.query(`SELECT location FROM items WHERE id = $1`, [book]);
    expect(rows[0]).toEqual({ location: 'stash' });
  });

  it('holds its fee in burn_pending, with a vault, until the vault burns it', async () => {
    settleBurnsOnChain(true);
    try {
      const device = await player();
      const lines = recipeLines('blacksteel');
      await giveReagents(device, asReagents(lines));
      await giveItem(device, 'book_blacksteel');
      const burnedBefore = BigInt((await tokenSupply(harness.db)).burned);

      const made = await attempt(device, lines);
      expect(made.status).toBe(201);
      const fee = BigInt(feeOf(catalogue, lines)) * ONE;
      expect(await pendingBurn()).toBe(fee);
      expect(BigInt((await tokenSupply(harness.db)).burned)).toBe(burnedBefore);
      expect(await audit(harness.db)).toBe(true);
    } finally {
      settleBurnsOnChain(false);
    }
  });

  it('uses up trophies from the stash as well as reagents', async () => {
    const device = await player();
    const lines = recipeLines('ossuary_buckler');
    await giveReagents(device, asReagents(lines));
    await giveItem(device, 'book_ossuary_buckler');
    for (const line of lines) {
      if (catalogue.items.get(line.ingredient)?.kind === 'trophy') {
        for (let n = 0; n < line.quantity; n += 1) await giveItem(device, line.ingredient);
      }
    }
    const made = await attempt(device, lines);
    expect(made.body['result']).toBe('crafted');
    const { rows } = await harness.db.query<{ n: string }>(
      `SELECT count(*)::text AS n FROM items
        WHERE account_id = $1 AND location = 'consumed'`,
      [device.accountId],
    );
    expect(Number(rows[0]?.n)).toBe(4);
  });
});

describe('an attempt that is no recipe', () => {
  it('says nothing stirs, and still burns the fee and uses up what went in', async () => {
    const device = await player();
    await giveReagents(device, { grave_dust: 2, glowmoss: 1 });
    const coinBefore = await coinOf(device);
    const lines = [
      { ingredient: 'grave_dust', quantity: 2 },
      { ingredient: 'glowmoss', quantity: 1 },
    ];
    const made = await attempt(device, lines);
    expect(made.body).toMatchObject({ result: 'nothing_stirs', items: [] });
    expect(await coinOf(device)).toBe(coinBefore - BigInt(feeOf(catalogue, lines)) * ONE);
    expect(await reagentCount(device, 'grave_dust')).toBe(0);
  });

  it('says when it was the right things in the wrong measure', async () => {
    const device = await player();
    const lines = recipeLines('bitter_remedy').map((line) =>
      line.ingredient === 'sewer_fungus' ? { ...line, quantity: 1 } : line,
    );
    await giveReagents(device, asReagents(lines));
    expect((await attempt(device, lines)).body['result']).toBe('wrong_measure');
  });
});

describe('knowing less than the book', () => {
  it('takes an exact mixture only as often as its pages allow, and records the chance', async () => {
    const device = await player();
    const lines = recipeLines('bitter_remedy');
    await giveItem(device, 'page_bitter_remedy_1');
    await giveItem(device, 'page_bitter_remedy_2');
    // A stream that is known to fail at 65% and one known to take.
    let failing = 1;
    while (new Rng(failing).derive('takes').float() < 0.65) failing += 1;
    let taking = 1;
    while (new Rng(taking).derive('takes').float() >= 0.65) taking += 1;

    await giveReagents(device, asReagents(lines));
    const failed = await craft(
      harness.db,
      catalogue,
      18,
      device.accountId,
      lines,
      randomUUID(),
      () => new Rng(failing),
    );
    expect(failed.result).toBe('method_failed');
    await giveReagents(device, asReagents(lines));
    const took = await craft(
      harness.db,
      catalogue,
      18,
      device.accountId,
      lines,
      randomUUID(),
      () => new Rng(taking),
    );
    expect(took.result).toBe('crafted');
    const { rows } = await harness.db.query<{ knowledge: string; chance: number }>(
      `SELECT knowledge, chance FROM crafts WHERE id = $1`,
      [took.id],
    );
    expect(rows[0]?.knowledge).toBe('pages');
    expect(rows[0]?.chance).toBeCloseTo(0.65, 5);
  });
});

describe('a refused attempt', () => {
  it('costs nothing when there is not enough of something', async () => {
    const device = await player();
    await giveReagents(device, { grave_dust: 1 });
    const coinBefore = await coinOf(device);
    const refused = await attempt(device, [{ ingredient: 'grave_dust', quantity: 2 }]);
    expect(refused).toMatchObject({ status: 409, body: { error: 'not_enough' } });
    expect(await coinOf(device)).toBe(coinBefore);
    expect(await reagentCount(device, 'grave_dust')).toBe(1);
  });

  it('uses up nothing when the fee cannot be paid', async () => {
    const device = await player(0n);
    await giveReagents(device, { grave_dust: 2 });
    const refused = await attempt(device, [{ ingredient: 'grave_dust', quantity: 2 }]);
    expect(refused).toMatchObject({ status: 402, body: { error: 'too_poor' } });
    expect(await reagentCount(device, 'grave_dust')).toBe(2);
  });

  it('will not put in something the crucible does not take', async () => {
    const device = await player();
    const refused = await attempt(device, [{ ingredient: 'iron_sword', quantity: 1 }]);
    expect(refused).toMatchObject({ status: 400, body: { error: 'invalid_mixture' } });
  });

  it('asks for room in the stash before any attempt', async () => {
    const device = await player();
    await giveReagents(device, { grave_dust: 2 });
    // Fill the stash with knucklebones, one to a cell.
    for (let n = 0; n < 120; n += 1) {
      await harness.db.query(
        `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                            charges_remaining, location, stash_x, stash_y, minted_from)
         VALUES ($1, 'knucklebones', 1, 0.5, 1, '[]'::jsonb, -1, 'stash', $2, $3, 'test')`,
        [device.accountId, n % 12, Math.floor(n / 12)],
      );
    }
    const refused = await attempt(device, [{ ingredient: 'grave_dust', quantity: 2 }]);
    expect(refused).toMatchObject({ status: 409, body: { error: 'no_room' } });
  });
});

describe('a retried attempt', () => {
  it('answers with the first attempt and charges once', async () => {
    const device = await player();
    const lines = recipeLines('field_dressing');
    await giveReagents(device, asReagents(lines));
    await giveItem(device, 'book_field_dressing');
    const coinBefore = await coinOf(device);
    const key = randomUUID();
    const first = await attempt(device, lines, key);
    const again = await attempt(device, lines, key);
    expect(first.status).toBe(201);
    expect(again.status).toBe(200);
    expect(again.body['duplicate']).toBe(true);
    expect(again.body['items']).toEqual(first.body['items']);
    expect(await coinOf(device)).toBe(coinBefore - BigInt(feeOf(catalogue, lines)) * ONE);
    expect((first.body['items'] as unknown[]).length).toBe(3);
  });
});

describe('what exists in a fixed number', () => {
  it('mints copies of a capped book, numbered, and no more than its cap', async () => {
    const serials = await inTransaction(harness.db, async (tx) => [
      await mintCopy(tx, 'book:test', 3),
      await mintCopy(tx, 'book:test', 3),
      await mintCopy(tx, 'book:test', 3),
      await mintCopy(tx, 'book:test', 3),
    ]);
    expect(serials).toEqual([1, 2, 3, null]);
  });

  it('gives an exhausted book way to one of its pages, and an exhausted page way to nothing', async () => {
    const recipe = catalogue.crafting.recipes.get('the_last_vow');
    if (recipe === undefined) throw new Error('no recipe');
    const found = await inTransaction(harness.db, async (tx) => [
      await mintFind(tx, recipe, { item: recipe.book, isBook: true }, 2),
      await mintFind(tx, recipe, { item: recipe.book, isBook: true }, 2),
      await mintFind(tx, recipe, { item: recipe.book, isBook: true }, 2),
      await mintFind(tx, recipe, { item: recipe.book, isBook: true }, 2),
      await mintFind(tx, recipe, { item: recipe.book, isBook: true }, 2),
    ]);
    expect(found[0]).toEqual({ item: recipe.book, serial: 1 });
    expect(found[1]).toEqual({ item: recipe.pages[1], serial: 1 });
    expect(found[3]).toEqual({ item: recipe.pages[1], serial: 3 });
    expect(found[4]).toBeNull();
  });

  it('makes the one of a kind once, and refuses the second attempt before charging', async () => {
    const device = await player(20_000n);
    const lines = recipeLines('the_last_vow');
    await giveItem(device, 'book_the_last_vow');
    const stock = async () => {
      await giveReagents(device, asReagents(lines));
      for (const line of lines) {
        if (catalogue.items.get(line.ingredient)?.kind === 'trophy') {
          for (let n = 0; n < line.quantity; n += 1) await giveItem(device, line.ingredient);
        }
      }
    };
    await stock();
    const first = await attempt(device, lines);
    expect(first.body['result']).toBe('crafted');
    const items = first.body['items'] as { definition: string; rarity: number; serial: number }[];
    expect(items[0]).toMatchObject({ definition: 'oathbreaker', rarity: 9, serial: 1 });

    await stock();
    const coinBefore = await coinOf(device);
    const second = await attempt(device, lines);
    expect(second).toMatchObject({ status: 409, body: { error: 'made_out' } });
    expect(await coinOf(device)).toBe(coinBefore);
  });
});

describe('reagents on a run', () => {
  it('turn up only from their own tables and floors', () => {
    const seen = new Set<string>();
    for (let seed = 1; seed <= 300; seed += 1) {
      for (const [id] of rollReagents(catalogue, 'urn_loot', 2, new Rng(seed))) {
        const reagent = catalogue.items.get(id)?.reagent;
        expect(reagent?.foundIn).toContain('urn_loot');
        expect(reagent?.minDepth).toBeLessThanOrEqual(2);
        seen.add(id);
      }
    }
    expect(seen.has('grave_dust')).toBe(true);
    expect(seen.has('glowmoss')).toBe(false);
  });

  it('a book or page of a tier is only ever a recipe of that tier found at that depth', () => {
    for (const [tier, depth] of [
      [1, 2],
      [3, 8],
      [5, 17],
    ] as const) {
      for (let seed = 1; seed <= 100; seed += 1) {
        const found = rollRecipeOfTier(catalogue, tier, depth, new Rng(seed));
        if (found === null) throw new Error(`no tier ${tier} recipe on floor ${depth}`);
        expect(found.recipe.tier).toBe(tier);
        expect(found.recipe.minDepth).toBeLessThanOrEqual(depth);
        expect(found.recipe.maxDepth === 0 || found.recipe.maxDepth >= depth).toBe(true);
        expect(found.isBook ? found.recipe.book : found.recipe.pages).toContain(found.item);
      }
    }
    // No tier 9 recipe is found on the first floor, so nothing is.
    expect(rollRecipeOfTier(catalogue, 9, 1, new Rng(1))).toBeNull();
  });

  it('ride with the run, bank at the gate, and are lost with a death', async () => {
    const device = await player();
    const carried = await playUntilReagents(device, 'extract');
    expect(Object.keys(carried).length).toBeGreaterThan(0);
    for (const [reagent, count] of Object.entries(carried)) {
      expect(await reagentCount(device, reagent)).toBe(count);
    }
    const stash = await harness.app.inject({
      method: 'GET',
      url: '/v1/stash',
      headers: asDevice(device),
    });
    expect((stash.json() as { reagents: Record<string, number> }).reagents).toEqual(carried);

    const before = await harness.db.query(`SELECT * FROM reagent_wallets WHERE account_id = $1`, [
      device.accountId,
    ]);
    await playUntilReagents(device, 'die');
    const after = await harness.db.query(`SELECT * FROM reagent_wallets WHERE account_id = $1`, [
      device.accountId,
    ]);
    expect(after.rows.map((row) => [row['reagent'], row['count']])).toEqual(
      before.rows.map((row) => [row['reagent'], row['count']]),
    );
  });
});

/**
 * Plays runs until one gives up reagents, then ends it `how`; a run to die on is played once. The
 * reagents found, by id. A floor can hold none since loot was thinned (decision 0042), so one run
 * alone left the test to chance.
 */
async function playUntilReagents(
  device: RegisteredDevice,
  how: 'extract' | 'die',
): Promise<Record<string, number>> {
  for (let attempt = 0; attempt < 8; attempt += 1) {
    const found = await playOnce(device, how);
    if (how === 'die' || Object.keys(found).length > 0) return found;
  }
  return {};
}

/** Plays one run, searching every source, then ends it `how`. The reagents found, by id; a
 *  repeated claim must answer with the same. */
async function playOnce(
  device: RegisteredDevice,
  how: 'extract' | 'die',
): Promise<Record<string, number>> {
  const started = await harness.app.inject({
    method: 'POST',
    url: '/v1/runs',
    headers: asDevice(device),
    payload: { biome: BIOME },
  });
  const runId = (started.json() as { run: { id: string } }).run.id;
  const sources = await declareTypicalFloor(harness.app, device, runId, BIOME);
  const found: Record<string, number> = {};
  for (let index = 0; index < sources; index += 1) {
    const claim = await harness.app.inject({
      method: 'POST',
      url: `/v1/runs/${runId}/claims`,
      headers: asDevice(device),
      payload: { index },
    });
    const reagents = (claim.json() as { reagents: Record<string, number> }).reagents;
    for (const [id, count] of Object.entries(reagents)) found[id] = (found[id] ?? 0) + count;
    if (Object.keys(reagents).length > 0) {
      const again = await harness.app.inject({
        method: 'POST',
        url: `/v1/runs/${runId}/claims`,
        headers: asDevice(device),
        payload: { index },
      });
      expect((again.json() as { reagents: Record<string, number> }).reagents).toEqual(reagents);
    }
  }
  await harness.app.inject({
    method: 'POST',
    url: `/v1/runs/${runId}/${how}`,
    headers: asDevice(device),
  });
  return found;
}

// CraftRefused is part of the module's surface; referenced so a rename breaks this file.
void CraftRefused;
