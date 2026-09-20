/**
 * Runs, items and claims.
 *
 * "The client cannot manufacture loot" comes down to this: an item exists only
 * as a row, rows are written only here, and they are written only in answer to
 * a claim against a run the server issued, bounded by a budget the server set.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, truncateAll, type Harness } from './helpers.js';
import { loadCatalogue, type Biome, type Catalogue } from '../src/content/catalogue.js';
import { lootAt, manifestSize, mintRunSeed, sourceAt } from '../src/runs/manifest.js';
import {
  RunConflict,
  activeRun,
  claimLoot,
  descend,
  endRun,
  runFor,
  runItems,
  startRun,
  sweepExpiredRuns,
  type Run,
} from '../src/runs/store.js';

let harness: Harness;
let catalogue: Catalogue;
let biome: Biome;
const BIOME = 'forgotten_catacombs';

beforeAll(async () => {
  harness = await startHarness();
  catalogue = await loadCatalogue();
  const found = catalogue.biomes.get(BIOME);
  if (found === undefined) throw new Error('the catacombs are missing from floors.json');
  biome = found;
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

async function player(): Promise<string> {
  return (await registerDevice(harness.app)).accountId;
}

async function runFor_(accountId: string): Promise<Run> {
  return startRun(harness.db, accountId, BIOME, biome);
}

describe('starting a run', () => {
  it('issues the seed, the id, the depth and the budget', async () => {
    const run = await runFor_(await player());

    expect(run.id).toMatch(/^[0-9a-f-]{36}$/);
    expect(run.seed).toBeGreaterThan(0n);
    expect(run.depth).toBe(1);
    expect(run.state).toBe('active');
    expect(run.manifestSize).toBe(manifestSize(biome));
  });

  it('gives two runs different seeds', async () => {
    // Every one of these was a client value before. A wall-clock seed made
    // shopping for a floor-one Legendary trivial.
    const first = await runFor_(await player());
    const second = await runFor_(await player());
    expect(second.seed).not.toEqual(first.seed);
  });

  it('refuses a second run while one is open', async () => {
    // Without this a client starts twenty runs and claims from all of them,
    // multiplying the floor's loot budget by twenty.
    const accountId = await player();
    await runFor_(accountId);
    await expect(runFor_(accountId)).rejects.toBeInstanceOf(RunConflict);
  });

  it('lets a new run start once the last one ended', async () => {
    const accountId = await player();
    const first = await runFor_(accountId);
    await endRun(harness.db, accountId, first.id, 'extracted');
    await expect(runFor_(accountId)).resolves.toMatchObject({ state: 'active' });
  });

  it('keeps two players out of one another runs', async () => {
    const mine = await player();
    const theirs = await player();
    const run = await runFor_(theirs);

    // Not "forbidden": not found, so asking cannot confirm the run exists.
    await expect(runFor(harness.db, mine, run.id)).resolves.toBeNull();
    await expect(descend(harness.db, mine, run.id)).resolves.toBeNull();
    await expect(endRun(harness.db, mine, run.id, 'extracted')).resolves.toBeNull();

    const untouched = await runFor(harness.db, theirs, run.id);
    expect(untouched?.state).toBe('active');
    expect(untouched?.depth).toBe(1);
  });
});

describe('depth', () => {
  it('only moves through the server', async () => {
    // The highest-value integer for a client to inflate: it raises loot quality
    // and it used to raise the extraction reward too.
    const accountId = await player();
    const run = await runFor_(accountId);

    const deeper = await descend(harness.db, accountId, run.id);
    expect(deeper?.depth).toBe(2);
  });

  it('does not move on a run that has ended', async () => {
    const accountId = await player();
    const run = await runFor_(accountId);
    await endRun(harness.db, accountId, run.id, 'died');
    await expect(descend(harness.db, accountId, run.id)).resolves.toBeNull();
  });
});

describe('claiming loot', () => {
  it('mints items the client never described', async () => {
    const accountId = await player();
    const run = await runFor_(accountId);

    // Claimed until something drops: a container can hold nothing, which is
    // the point of nothing_weight.
    let minted = 0;
    for (let index = 0; index < 20 && minted === 0; index += 1) {
      const claim = await claimLoot(harness.db, catalogue, run, biome, index);
      minted += claim.items.length;
      for (const item of claim.items) {
        expect(catalogue.items.has(item.definition)).toBe(true);
        expect(item.location).toBe('run');
        expect(item.rerollCount).toBe(0);
      }
    }
    expect(minted).toBeGreaterThan(0);
  });

  it('settles once when the same source is claimed twice', async () => {
    // A retry after a dropped connection is otherwise a duplicated Legendary.
    const accountId = await player();
    const run = await runFor_(accountId);

    let index = 0;
    let first = await claimLoot(harness.db, catalogue, run, biome, index);
    while (first.items.length === 0 && index < 20) {
      index += 1;
      first = await claimLoot(harness.db, catalogue, run, biome, index);
    }
    expect(first.items.length).toBeGreaterThan(0);

    const again = await claimLoot(harness.db, catalogue, run, biome, index);
    expect(again.wasDuplicate).toBe(true);
    expect(again.items.map((item) => item.id)).toEqual(first.items.map((item) => item.id));
    expect(await runItems(harness.db, run.id)).toHaveLength(first.items.length);
  });

  it('refuses a claim past the floor budget', async () => {
    // What makes claiming fast worth only time. A client can open every source
    // the instant the run starts and still cannot open more than the floor had.
    const accountId = await player();
    const run = await runFor_(accountId);

    await expect(claimLoot(harness.db, catalogue, run, biome, run.manifestSize)).rejects.toThrow(
      /past this run/,
    );
    await expect(claimLoot(harness.db, catalogue, run, biome, 10_000)).rejects.toThrow();
  });

  it('refuses a claim against a run that has ended', async () => {
    const accountId = await player();
    const run = await runFor_(accountId);
    await endRun(harness.db, accountId, run.id, 'extracted');

    await expect(claimLoot(harness.db, catalogue, run, biome, 0)).rejects.toThrow(/not active/);
  });

  it('cannot exceed the budget however many times it is asked', async () => {
    const accountId = await player();
    const run = await runFor_(accountId);

    for (let index = 0; index < run.manifestSize; index += 1) {
      await claimLoot(harness.db, catalogue, run, biome, index);
    }
    // Every source, twice over. The second pass mints nothing.
    const after = (await runItems(harness.db, run.id)).length;
    for (let index = 0; index < run.manifestSize; index += 1) {
      await claimLoot(harness.db, catalogue, run, biome, index);
    }
    expect(await runItems(harness.db, run.id)).toHaveLength(after);
  });
});

describe('the manifest, which is derived rather than stored', () => {
  it('gives the same index the same items every time', async () => {
    const seed = mintRunSeed();
    const first = lootAt(catalogue, biome, seed, 3, 7);
    const second = lootAt(catalogue, biome, seed, 3, 7);
    expect(second).toEqual(first);
  });

  it('gives different indices different sources', () => {
    const seed = 123_456n;
    const container = sourceAt(biome, seed, 0);
    const creature = sourceAt(biome, seed, biome.containerCount);

    expect(container.kind).toBe('container');
    expect(creature.kind).toBe('creature');
  });

  it('decides which creature it was, rather than the client', () => {
    // Otherwise "I killed a hulk" is a sentence a client says about every urn.
    const tables = new Set<string>();
    for (let index = biome.containerCount; index < manifestSize(biome); index += 1) {
      tables.add(sourceAt(biome, 99n, index).table);
    }
    expect(tables.size).toBeGreaterThan(1);
  });

  it('refuses an index outside the floor', () => {
    expect(() => sourceAt(biome, 1n, -1)).toThrow(RangeError);
    expect(() => sourceAt(biome, 1n, manifestSize(biome))).toThrow(RangeError);
  });

  it('does not let one source change another', () => {
    // The same discipline the game's named streams keep: looting one corpse
    // must not shift what the next one holds.
    const seed = 555n;
    const before = lootAt(catalogue, biome, seed, 1, 4);
    lootAt(catalogue, biome, seed, 1, 3);
    expect(lootAt(catalogue, biome, seed, 1, 4)).toEqual(before);
  });
});

describe('a run nobody finished', () => {
  it('is closed by the sweeper and loses what it carried', async () => {
    // The game has no "I quit" and never had one, so quitting mid-run settled
    // nothing at all.
    const accountId = await player();
    const run = await runFor_(accountId);
    for (let index = 0; index < 12; index += 1) {
      await claimLoot(harness.db, catalogue, run, biome, index);
    }
    expect((await runItems(harness.db, run.id)).length).toBeGreaterThan(0);

    await harness.db.query(`UPDATE runs SET expires_at = now() - interval '1 minute'`);
    expect(await sweepExpiredRuns(harness.db)).toBe(1);

    expect(await runItems(harness.db, run.id)).toHaveLength(0);
    expect((await runFor(harness.db, accountId, run.id))?.state).toBe('abandoned');
  });

  it('stops blocking the next one', async () => {
    // The single-active-run rule would otherwise lock somebody out of the game
    // because their connection dropped once.
    const accountId = await player();
    await runFor_(accountId);
    await harness.db.query(`UPDATE runs SET expires_at = now() - interval '1 minute'`);

    await sweepExpiredRuns(harness.db);
    await expect(runFor_(accountId)).resolves.toMatchObject({ state: 'active' });
  });

  it('is not returned as the active run once it has expired', async () => {
    const accountId = await player();
    await runFor_(accountId);
    await harness.db.query(`UPDATE runs SET expires_at = now() - interval '1 minute'`);
    expect(await activeRun(harness.db, accountId)).toBeNull();
  });
});

describe('what the tables will not hold', () => {
  it('refuses an item with no place to be', async () => {
    const accountId = await player();
    await expect(
      harness.db.query(
        `INSERT INTO items (account_id, definition, rarity, quality, condition,
                            location, minted_from)
         VALUES ($1, 'iron_sword', 3, 0.5, 1.0, 'stash', 'test')`,
        [accountId],
      ),
    ).rejects.toThrow(/items_in_the_stash_have_a_place/);
  });

  it('refuses a third re-roll', async () => {
    // Decision 0014, held at the database as well as in the service. The cap is
    // the anti pay-to-win rule, and one guard is not enough for that.
    const accountId = await player();
    await expect(
      harness.db.query(
        `INSERT INTO items (account_id, definition, rarity, quality, condition,
                            location, stash_x, stash_y, reroll_count, minted_from)
         VALUES ($1, 'iron_sword', 3, 0.5, 1.0, 'stash', 0, 0, 3, 'test')`,
        [accountId],
      ),
    ).rejects.toThrow(/reroll_count/);
  });

  it('refuses two items in the same corner of a stash', async () => {
    const accountId = await player();
    const insert = `INSERT INTO items (account_id, definition, rarity, quality, condition,
                                       location, stash_x, stash_y, minted_from)
                    VALUES ($1, 'iron_sword', 3, 0.5, 1.0, 'stash', 2, 2, 'test')`;
    await harness.db.query(insert, [accountId]);
    await expect(harness.db.query(insert, [accountId])).rejects.toThrow(
      /items_one_per_stash_corner/,
    );
  });

  it('refuses a rarity no band covers', async () => {
    const accountId = await player();
    await expect(
      harness.db.query(
        `INSERT INTO items (account_id, definition, rarity, quality, condition,
                            location, stash_x, stash_y, minted_from)
         VALUES ($1, 'iron_sword', 99, 0.5, 1.0, 'stash', 5, 5, 'test')`,
        [accountId],
      ),
    ).rejects.toThrow(/rarity/);
  });
});
