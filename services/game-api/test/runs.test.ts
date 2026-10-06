/**
 * Runs, items and claims.
 *
 * "The client cannot manufacture loot" comes down to this: an item exists only
 * as a row, rows are written only here, and they are written only in answer to
 * a claim against a run the server issued, bounded by a budget the server set.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  startHarness,
  registerDevice,
  truncateAll,
  typicalFloor,
  type Harness,
} from './helpers.js';
import { loadCatalogue, type Biome, type Catalogue } from '../src/content/catalogue.js';
import { checkFloor, claimSource, declareFloor, FloorRefused } from '../src/runs/floors.js';
import { manifestSize } from '../src/runs/manifest.js';
import { Rng } from '../src/content/rng.js';
import { rollTreasure, type TreasureFind } from '../src/items/roll.js';
import {
  RunConflict,
  activeRun,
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

/** A new player's account, registered from `address` when given: the service registers at most
 *  five devices an hour from one address. */
async function player(address?: string): Promise<string> {
  return (await registerDevice(harness.app, address)).accountId;
}

/** A run with a typical floor declared, as the game declares one on arriving. */
async function runFor_(accountId: string): Promise<Run> {
  const run = await startRun(harness.db, accountId, BIOME, biome);
  await declareFloor(harness.db, catalogue, run, typicalFloor(catalogue, BIOME));
  return run;
}

/** How many sources the typical floor declares. */
function sources(): number {
  return typicalFloor(catalogue, BIOME).length;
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
    // the point of nothing_weight. The first bone hulk always holds its jawbone.
    let minted = 0;
    for (let index = 0; index < sources() && minted === 0; index += 1) {
      const claim = await claimSource(harness.db, catalogue, run, index);
      minted += claim.items.length;
      for (const item of claim.items) {
        expect(catalogue.items.has(item.definition)).toBe(true);
        expect(item.location).toBe('run');
        expect(item.rerollCount).toBe(0);
      }
    }
    expect(minted).toBeGreaterThan(0);
  });

  it("gives up the floor's treasure from the source the run's seed hid it in", async () => {
    // A floor holds treasure about half the time, so runs are started until one does, each by a
    // player from an address of their own.
    let found: { run: Run; hidden: Map<number, TreasureFind[]> } | null = null;
    for (let attempt = 0; attempt < 40 && found === null; attempt += 1) {
      const run = await runFor_(await player(`192.0.2.${attempt + 1}`));
      const { rows } = await harness.db.query<{ loot_table: string | null }>(
        `SELECT loot_table FROM run_floor_sources WHERE run_id = $1 AND depth = $2
          ORDER BY source_index`,
        [run.id, run.depth],
      );
      const hidden = rollTreasure(
        catalogue,
        run.depth,
        rows.map((row) => row.loot_table),
        new Rng(run.seed).derive(`treasure:${run.depth}`),
      );
      if (hidden.size > 0) found = { run, hidden };
    }
    if (found === null) throw new Error('no floor in forty held any treasure');
    for (const [index, finds] of found.hidden) {
      const claim = await claimSource(harness.db, catalogue, found.run, index);
      for (const find of finds) {
        const wanted = find.kind === 'item' ? find.item.definition : find.item;
        const match = claim.items.find(
          (item) =>
            item.definition === wanted &&
            (find.kind !== 'item' || item.rarity === find.item.rarity),
        );
        expect(match).toBeDefined();
      }
    }
  });

  it('settles once when the same source is claimed twice', async () => {
    // A retry after a dropped connection is otherwise a duplicated Legendary.
    const accountId = await player();
    const run = await runFor_(accountId);

    let index = 0;
    let first = await claimSource(harness.db, catalogue, run, index);
    while (first.items.length === 0 && index < sources() - 1) {
      index += 1;
      first = await claimSource(harness.db, catalogue, run, index);
    }
    expect(first.items.length).toBeGreaterThan(0);

    const again = await claimSource(harness.db, catalogue, run, index);
    expect(again.wasDuplicate).toBe(true);
    expect(again.items.map((item) => item.id)).toEqual(first.items.map((item) => item.id));
    expect(await runItems(harness.db, run.id)).toHaveLength(first.items.length);
  });

  it('refuses a claim past the floor budget', async () => {
    // What makes claiming fast worth only time. A client can open every source
    // the instant the run starts and still cannot open more than the floor had.
    const accountId = await player();
    const run = await runFor_(accountId);

    await expect(claimSource(harness.db, catalogue, run, sources())).rejects.toThrow(
      /no_such_source/,
    );
    await expect(claimSource(harness.db, catalogue, run, 10_000)).rejects.toThrow();
  });

  it('refuses a claim against a run that has ended', async () => {
    const accountId = await player();
    const run = await runFor_(accountId);
    await endRun(harness.db, accountId, run.id, 'extracted');

    await expect(claimSource(harness.db, catalogue, run, 0)).rejects.toThrow(/run_is_over/);
  });

  it('refuses a claim that races the run being settled, and mints nothing', async () => {
    // The claim read the run as open before its settlement committed, and minted into a run
    // already settled: loot neither carried home nor lost, gone. A claim now waits for the run
    // and asks again.
    const accountId = await player();
    const run = await runFor_(accountId);
    const settling = await harness.db.connect();
    try {
      await settling.query('BEGIN');
      await settling.query('SELECT 1 FROM runs WHERE id = $1 FOR UPDATE', [run.id]);
      const claim = claimSource(harness.db, catalogue, run, 0);
      // Give the claim time to reach the run and wait on it.
      await new Promise((resolve) => setTimeout(resolve, 200));
      await settling.query(`UPDATE runs SET state = 'extracted', ended_at = now() WHERE id = $1`, [
        run.id,
      ]);
      await settling.query('COMMIT');
      await expect(claim).rejects.toThrow(/run_is_over/);
    } finally {
      settling.release();
    }
    expect(await runItems(harness.db, run.id)).toHaveLength(0);
    const claims = await harness.db.query('SELECT 1 FROM run_loot_claims WHERE run_id = $1', [
      run.id,
    ]);
    expect(claims.rowCount).toBe(0);
  });

  it('cannot exceed the budget however many times it is asked', async () => {
    const accountId = await player();
    const run = await runFor_(accountId);

    for (let index = 0; index < sources(); index += 1) {
      await claimSource(harness.db, catalogue, run, index);
    }
    // Every source, twice over. The second pass mints nothing.
    const after = (await runItems(harness.db, run.id)).length;
    for (let index = 0; index < sources(); index += 1) {
      await claimSource(harness.db, catalogue, run, index);
    }
    expect(await runItems(harness.db, run.id)).toHaveLength(after);
  });
});

describe('a declared floor', () => {
  it('is kept once, whatever a second declaration says', async () => {
    const run = await runFor_(await player());
    const again = await declareFloor(harness.db, catalogue, run, [{ kind: 'gold' }]);
    expect(again).toHaveLength(sources());
  });

  it('refuses more of a container than a floor of the biome holds', () => {
    const cap = biome.containerCaps.get('tomb_loot') ?? 0;
    const tombs = Array.from({ length: cap + 1 }, () => ({
      kind: 'container' as const,
      table: 'tomb_loot',
    }));
    expect(checkFloor(biome, tombs)).toBe('too_many_of_a_container');
  });

  it('refuses every container at its most at once', () => {
    const all = [...biome.containerCaps].flatMap(([table, cap]) =>
      Array.from({ length: cap }, () => ({ kind: 'container' as const, table })),
    );
    expect(checkFloor(biome, all)).toBe('too_many_containers');
  });

  it('refuses a container or a creature the biome has none of', () => {
    expect(checkFloor(biome, [{ kind: 'container', table: 'drake_loot' }])).toBe(
      'unknown_container',
    );
    expect(checkFloor(biome, [{ kind: 'creature', creature: 'crypt_drake' }])).toBe(
      'unknown_creature',
    );
  });

  it('refuses more bodies or gold than the biome holds', () => {
    const creature = biome.creatures[0]!.id;
    const bodies = Array.from({ length: biome.bodyCap + 1 }, () => ({
      kind: 'creature' as const,
      creature,
    }));
    expect(checkFloor(biome, bodies)).toBe('too_many_bodies');
    const piles = Array.from({ length: biome.goldPileCap + 1 }, () => ({ kind: 'gold' as const }));
    expect(checkFloor(biome, piles)).toBe('too_much_gold');
  });

  it('refuses a floor over the wire as a conflict, and keeps nothing of it', async () => {
    const accountId = await player();
    const run = await startRun(harness.db, accountId, BIOME, biome);
    await expect(
      declareFloor(harness.db, catalogue, run, [{ kind: 'creature', creature: 'crypt_drake' }]),
    ).rejects.toThrow(FloorRefused);
    await expect(claimSource(harness.db, catalogue, run, 0)).rejects.toThrow(/floor_not_declared/);
  });

  it('claims the second floor apart from the first', async () => {
    // Claims used to be keyed by source alone, so the second floor's first source answered
    // with the first floor's items as a duplicate.
    const accountId = await player();
    const run = await runFor_(accountId);
    const first = await claimSource(harness.db, catalogue, run, 0);
    const deeper = (await descend(harness.db, accountId, run.id))!;
    await declareFloor(harness.db, catalogue, deeper, typicalFloor(catalogue, BIOME));
    const second = await claimSource(harness.db, catalogue, deeper, 0);
    expect(second.wasDuplicate).toBe(false);
    // Nothing the second floor yielded is an item the first floor already made.
    const firstIds = new Set(first.items.map((item) => item.id));
    expect(second.items.some((item) => firstIds.has(item.id))).toBe(false);
  });

  it('puts the gold a pile yields in the purse of the run, once', async () => {
    const accountId = await player();
    const run = await runFor_(accountId);
    const pile = sources() - 1;
    const claim = await claimSource(harness.db, catalogue, run, pile);
    expect(claim.kind).toBe('gold');
    expect(claim.gold).toBeGreaterThan(0);
    const again = await claimSource(harness.db, catalogue, run, pile);
    expect(again.gold).toBe(claim.gold);
    expect((await runFor(harness.db, accountId, run.id))?.gold).toBe(claim.gold);
  });
});

describe('a run nobody finished', () => {
  it('is closed by the sweeper and loses what it carried', async () => {
    // The game has no "I quit" and never had one, so quitting mid-run settled
    // nothing at all.
    const accountId = await player();
    const run = await runFor_(accountId);
    // Claimed until something drops, as a run's seed can leave a dozen sources empty; the
    // first bone hulk always holds its jawbone.
    let minted = 0;
    for (let index = 0; index < sources() && minted === 0; index += 1) {
      minted += (await claimSource(harness.db, catalogue, run, index)).items.length;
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
