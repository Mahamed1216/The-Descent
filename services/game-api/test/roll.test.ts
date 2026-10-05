/**
 * Minting, which is the half of the acceptance criterion about loot.
 *
 * "The client cannot manufacture loot" holds because loot is made here, from
 * content the server read off disk, with a seed the server issued. These tests
 * check that what comes out is legal, reproducible, and shaped by depth rather
 * than by anything a request could carry.
 */

import { beforeAll, describe, expect, it } from 'vitest';
import { loadCatalogue, type Catalogue } from '../src/content/catalogue.js';
import { Rng } from '../src/content/rng.js';
import {
  AFFIX_STAT,
  RARITY_COMMON,
  isValidCombination,
  rollItem,
  rollLoot,
  rollRarity,
} from '../src/items/roll.js';

let catalogue: Catalogue;

beforeAll(async () => {
  catalogue = await loadCatalogue();
});

/** Every affix an item ended up with, resolved. */
function affixesOf(ids: readonly string[]) {
  return ids.map((id) => {
    const affix = catalogue.affixes.get(id);
    if (affix === undefined) throw new Error(`rolled unknown affix ${id}`);
    return affix;
  });
}

describe('reading the content', () => {
  it('loads every schema the exporter wrote', () => {
    expect(catalogue.items.size).toBeGreaterThan(0);
    expect(catalogue.affixes.size).toBeGreaterThan(0);
    expect(catalogue.bands.length).toBeGreaterThan(0);
    expect(catalogue.loot.size).toBeGreaterThan(0);
    expect(catalogue.biomes.size).toBeGreaterThan(0);
  });

  it('knows the sword the game ships with', () => {
    const sword = catalogue.items.get('iron_sword');
    expect(sword).toBeDefined();
    expect(sword?.displayName).toBeTruthy();
    expect(sword?.gridSize[0]).toBeGreaterThan(0);
  });

  it('knows what bounds a floor, which is what bounds a manifest', () => {
    const catacombs = catalogue.biomes.get('forgotten_catacombs');
    expect(catacombs).toBeDefined();
    expect(catacombs?.containerCount).toBeGreaterThan(0);
    expect(catacombs?.enemyCount).toBeGreaterThan(0);
  });
});

describe('the same seed mints the same item', () => {
  it('twice over', () => {
    // Not so the client can check it - the client is told the answer - but so a
    // run's loot can be worked out again from its seed when somebody asks what
    // they actually got.
    for (let seed = 1; seed <= 20; seed += 1) {
      const first = rollItem(catalogue, 'iron_sword', 3, ['keen'], new Rng(seed));
      const second = rollItem(catalogue, 'iron_sword', 3, ['keen'], new Rng(seed));
      expect(second, `seed ${seed}`).toEqual(first);
    }
  });

  it('and different seeds do not all agree', () => {
    const rolls = new Set<string>();
    for (let seed = 1; seed <= 50; seed += 1) {
      rolls.add(JSON.stringify(rollItem(catalogue, 'iron_sword', 5, ['keen'], new Rng(seed))));
    }
    expect(rolls.size).toBeGreaterThan(1);
  });

  it('with streams that do not bleed into each other', () => {
    // The discipline the game keeps: rolling one corpse must not change what
    // the next one holds.
    const run = new Rng(4242);
    const a = rollItem(catalogue, 'iron_sword', 2, [], run.derive('corpse:0'));
    const b = rollItem(catalogue, 'iron_sword', 2, [], run.derive('corpse:1'));
    const aAgain = rollItem(catalogue, 'iron_sword', 2, [], new Rng(4242).derive('corpse:0'));

    expect(aAgain).toEqual(a);
    expect(b).not.toEqual(a);
  });
});

describe('what a rolled item may be', () => {
  it('is always plain, and as rare as it says, when it is never worn', () => {
    // A trophy or a draught has no stats for an affix to change. Its rarity is how hard it is
    // to come by, fixed by its definition, or Common when it does not say (decision 0039). The
    // game mints them the same way, so the two agree about what a skull is.
    const expected: Record<string, number> = {
      rattler_skull: RARITY_COMMON,
      hulk_jawbone: 2,
      healing_draught: RARITY_COMMON,
      star_glass: 5,
    };
    for (const [id, rarity] of Object.entries(expected)) {
      expect(catalogue.items.get(id)?.wearable, id).toBe(false);
      for (let seed = 1; seed <= 40; seed += 1) {
        const item = rollItem(catalogue, id, 6, [...catalogue.affixes.keys()], new Rng(seed));
        expect(item.rarity, `${id} seed ${seed}`).toBe(rarity);
        expect(item.affixes, `${id} seed ${seed}`).toEqual([]);
      }
    }
    expect(catalogue.items.get('iron_sword')?.wearable).toBe(true);
  });

  it('stays inside its band and its base', () => {
    const sword = catalogue.items.get('iron_sword');
    expect(sword).toBeDefined();

    for (let seed = 1; seed <= 200; seed += 1) {
      const item = rollItem(
        catalogue,
        'iron_sword',
        4,
        [...catalogue.affixes.keys()],
        new Rng(seed),
      );
      const band = catalogue.bands.find((entry) => entry.rarity === item.rarity);
      expect(band, `rarity ${item.rarity} has no band`).toBeDefined();

      expect(item.quality).toBeGreaterThanOrEqual(band?.qualityMin ?? 0);
      expect(item.quality).toBeLessThanOrEqual(band?.qualityMax ?? 1);
      expect(item.condition).toBeGreaterThanOrEqual(sword?.conditionRange[0] ?? 0);
      expect(item.condition).toBeLessThanOrEqual(sword?.conditionRange[1] ?? 1);
    }
  });

  it('never rolls an illegal combination of affixes', () => {
    // The rule a hand-edited save would most like to break, held at the place
    // that makes items rather than the place that reads them.
    for (let seed = 1; seed <= 300; seed += 1) {
      const item = rollItem(
        catalogue,
        'iron_sword',
        6,
        [...catalogue.affixes.keys()],
        new Rng(seed),
      );
      expect(isValidCombination(affixesOf(item.affixes)), `seed ${seed}`).toBe(true);
    }
  });

  it('never rolls more affixes than the band allows', () => {
    for (let seed = 1; seed <= 300; seed += 1) {
      const item = rollItem(
        catalogue,
        'iron_sword',
        6,
        [...catalogue.affixes.keys()],
        new Rng(seed),
      );
      const band = catalogue.bands.find((entry) => entry.rarity === item.rarity);
      expect(item.affixes.length).toBeLessThanOrEqual(band?.affixMax ?? 0);

      const stats = affixesOf(item.affixes).filter((affix) => affix.kind === AFFIX_STAT);
      expect(stats.length).toBeLessThanOrEqual(band?.statAffixCap ?? 0);
    }
  });

  it('never rolls an affix the item is not allowed to have', () => {
    for (let seed = 1; seed <= 200; seed += 1) {
      const item = rollItem(
        catalogue,
        'iron_sword',
        6,
        [...catalogue.affixes.keys()],
        new Rng(seed),
      );
      const sword = catalogue.items.get('iron_sword');
      for (const affix of affixesOf(item.affixes)) {
        if (affix.allowedFamilies.length > 0) {
          expect(affix.allowedFamilies).toContain(sword?.family);
        }
        expect(item.rarity).toBeGreaterThanOrEqual(affix.minRarity);
      }
    }
  });

  it('refuses to mint something the catalogue has never heard of', () => {
    expect(() => rollItem(catalogue, 'excalibur', 1, [], new Rng(1))).toThrow(/no such item/);
  });
});

describe('depth, which the server issues and the client does not', () => {
  it('makes better loot more likely the deeper it goes', () => {
    // Depth is the highest-value integer for a client to inflate, which is why
    // it comes off the run row. This is what inflating it would have bought.
    const averageRarity = (depth: number): number => {
      let total = 0;
      const samples = 2_000;
      for (let seed = 1; seed <= samples; seed += 1) {
        total += rollRarity(catalogue, depth, new Rng(seed * 7919));
      }
      return total / samples;
    };

    expect(averageRarity(10)).toBeGreaterThan(averageRarity(1));
  });

  it('never rolls a rarity that has no band', () => {
    const known = new Set(catalogue.bands.map((band) => band.rarity));
    for (let depth = 1; depth <= 20; depth += 1) {
      for (let seed = 1; seed <= 50; seed += 1) {
        expect(known.has(rollRarity(catalogue, depth, new Rng(seed + depth * 1000)))).toBe(true);
      }
    }
  });
});

describe('what a loot source yields', () => {
  it('is reproducible from the run seed', () => {
    const first = rollLoot(catalogue, 'urn_loot', 3, new Rng(77));
    const second = rollLoot(catalogue, 'urn_loot', 3, new Rng(77));
    expect(second).toEqual(first);
  });

  it('can be nothing at all', () => {
    // nothing_weight earning its keep: a container that always pays is a
    // container nobody has to decide whether to open.
    let empty = 0;
    for (let seed = 1; seed <= 200; seed += 1) {
      if (rollLoot(catalogue, 'urn_loot', 1, new Rng(seed)).length === 0) empty += 1;
    }
    expect(empty).toBeGreaterThan(0);
  });

  it('only ever yields items the catalogue has', () => {
    for (const table of catalogue.loot.keys()) {
      for (let seed = 1; seed <= 40; seed += 1) {
        for (const item of rollLoot(catalogue, table, 4, new Rng(seed))) {
          expect(catalogue.items.has(item.definition), `${table} dropped ${item.definition}`).toBe(
            true,
          );
        }
      }
    }
  });

  it('refuses a table nobody exported', () => {
    expect(() => rollLoot(catalogue, 'dragon_hoard', 1, new Rng(1))).toThrow(/no such loot table/);
  });

  it('never yields a row above the floor it starts on', () => {
    // Plate is only on armour stands from the third floor down.
    const deepOnly = new Set(
      (catalogue.loot.get('armour_stand_loot')?.entries ?? [])
        .filter((entry) => entry.minDepth > 1)
        .map((entry) => entry.definition),
    );
    expect(deepOnly.size).toBeGreaterThan(0);
    let deepFound = 0;
    for (let seed = 1; seed <= 400; seed += 1) {
      for (const item of rollLoot(catalogue, 'armour_stand_loot', 1, new Rng(seed))) {
        expect(deepOnly.has(item.definition)).toBe(false);
      }
      for (const item of rollLoot(catalogue, 'armour_stand_loot', 4, new Rng(seed))) {
        if (deepOnly.has(item.definition)) deepFound += 1;
      }
    }
    expect(deepFound).toBeGreaterThan(0);
  });
});
