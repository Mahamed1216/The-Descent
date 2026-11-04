/**
 * The economy simulation (decision 0041): its loot model held to the server's own rolls, and
 * the simulation itself deterministic, conserving every coin and gold piece it moves, and
 * keeping to the caps the server keeps to. Needs no database.
 */

import { beforeAll, describe, expect, it } from 'vitest';
import { testCatalogue } from './helpers.js';
import { biomeForDepth, type Catalogue } from '../src/content/catalogue.js';
import { loadContractBook, type ContractBook } from '../src/contracts/book.js';
import { Rng } from '../src/content/rng.js';
import { rollGold, rollGoldPile, rollLoot, rollReagents, rollTreasure } from '../src/items/roll.js';
import { LootModel, RARITIES, SLOTS } from '../src/sim/loot_model.js';
import { FastRng } from '../src/sim/prng.js';
import { BASELINE, PLANNED_TREASURY, type Scenario } from '../src/sim/scenario.js';
import { simulate, type Summary } from '../src/sim/simulate.js';
import { World, type Purse } from '../src/sim/world.js';

let catalogue: Catalogue;
let book: ContractBook;
let model: LootModel;

beforeAll(async () => {
  catalogue = await testCatalogue();
  book = await loadContractBook(catalogue);
  model = new LootModel(catalogue, 30);
});

/** A small scenario that runs in a moment. */
function small(changes: Partial<Scenario> = {}): Scenario {
  return { ...BASELINE, players: 300, days: 45, ...changes };
}

function sum(record: Readonly<Record<string, number>>): number {
  return Object.values(record).reduce((total, value) => total + value, 0);
}

function slice(vector: Float64Array, start: number, length: number): number {
  let total = 0;
  for (let index = start; index < start + length; index += 1) total += vector[index] ?? 0;
  return total;
}

describe('the loot model', () => {
  // Tables chosen to cover guaranteed rows, rolls that grow with depth, the deep tables, and
  // every kind of thing a source gives up.
  const cases: [string, number][] = [
    ['urn_loot', 1],
    ['tomb_loot', 3],
    ['hulk_loot', 2],
    ['potion_shelf_loot', 5],
    ['weapon_rack_loot', 8],
    ['drake_loot', 14],
    ['sentinel_loot', 20],
  ];
  const ROLLS = 3000;

  it.each(cases)('agrees with the server rolling %s on floor %i', (table, depth) => {
    const expected = model.source(table, depth);
    const at = model.at;
    const byRarity = new Float64Array(RARITIES);
    let gold = 0;
    let reagents = 0;
    for (let roll = 0; roll < ROLLS; roll += 1) {
      const rng = new Rng(BigInt(roll + 1) * 7919n + BigInt(depth)).derive(table);
      for (const item of rollLoot(catalogue, table, depth, rng)) {
        byRarity[item.rarity] = (byRarity[item.rarity] ?? 0) + 1;
      }
      gold += rollGold(catalogue, table, depth, rng.derive('gold'));
      for (const count of rollReagents(catalogue, table, depth, rng.derive('reagent')).values()) {
        reagents += count;
      }
    }

    // Four standard errors, plus a hair for rounding: a model that is right passes every time,
    // and one that has drifted from the rolls by more than noise fails.
    const close = (seen: number, mean: number, variance: number): void => {
      const error = 4 * Math.sqrt(Math.max(variance, mean, 1e-6) / ROLLS) + 0.002 * mean + 1e-3;
      expect(Math.abs(seen / ROLLS - mean)).toBeLessThanOrEqual(error);
    };
    const items = slice(expected, at.finds, RARITIES);
    close(
      byRarity.reduce((a, b) => a + b, 0),
      items,
      items * 4,
    );
    for (let rarity = 0; rarity < RARITIES; rarity += 1) {
      const mean = expected[at.finds + rarity] ?? 0;
      close(byRarity[rarity] ?? 0, mean, mean * 4);
    }
    close(gold, expected[at.gold] ?? 0, expected[at.goldVariance] ?? 0);
    const reagentMean = slice(expected, at.reagents, model.reagents.length);
    close(reagents, reagentMean, reagentMean * 6);
    // Nothing a source rolls itself is treasure: no Rare or better gear, no book.
    for (let slot = 0; slot < SLOTS; slot += 1) {
      expect(slice(expected, at.gear + slot * RARITIES + 3, RARITIES - 3)).toBe(0);
    }
    expect(slice(expected, at.library, model.library.length)).toBe(0);
  });

  it('agrees with the server about a loose pile of gold', () => {
    for (const depth of [1, 7, 19]) {
      const found = biomeForDepth(catalogue, depth);
      if (found === null) throw new Error(`no biome at ${depth}`);
      const [, biome] = found;
      let gold = 0;
      for (let roll = 0; roll < ROLLS; roll += 1) {
        gold += rollGoldPile(biome, depth, new Rng(BigInt(roll + 1) * 104729n + BigInt(depth)));
      }
      const [upTo] = model.pileGold(depth, 1);
      const [before] = model.pileGold(depth - 1, 1);
      const perPile = (upTo - before) / biome.goldPileCount;
      expect(Math.abs(gold / ROLLS - perPile)).toBeLessThan(perPile * 0.03);
    }
  });

  // A floor's treasure is the only way to Rare and better gear, an organ, a relic or a book, so
  // the model's floor counts of those are its treasure, held here to the server's own roll over
  // floors built like the biome's average floor.
  it.each([
    [2, 'forgotten_catacombs'],
    [13, 'dragon_crypt'],
    [17, 'the_void'],
    [21, 'ancient_city'],
  ])('agrees with the server about the treasure of floor %i', (depth) => {
    const found = biomeForDepth(catalogue, depth);
    if (found === null) throw new Error(`no biome at ${depth}`);
    const [, biome] = found;
    const tables: string[] = [];
    for (const [table, mean] of biome.containerMeans) {
      for (let one = 0; one < Math.round(mean); one += 1) tables.push(table);
    }
    const weight = biome.creatures.reduce((sum, creature) => sum + creature.weight, 0);
    for (const creature of biome.creatures) {
      const bodies = Math.round((biome.enemyCount * creature.weight * creature.packSize) / weight);
      for (let one = 0; one < bodies; one += 1) tables.push(creature.lootTable);
    }

    const FLOORS = 4000;
    const byRarity = new Float64Array(RARITIES);
    let organs = 0;
    let relics = 0;
    let books = 0;
    for (let floor = 0; floor < FLOORS; floor += 1) {
      const rng = new Rng(BigInt(floor + 1) * 6151n + BigInt(depth)).derive('treasure');
      for (const finds of rollTreasure(catalogue, depth, tables, rng).values()) {
        for (const find of finds) {
          if (find.kind === 'library') books += 1;
          else {
            const kind = catalogue.items.get(find.item.definition)?.kind;
            if (kind === 'organ') organs += 1;
            else if (kind === 'relic') relics += 1;
            else byRarity[find.item.rarity] = (byRarity[find.item.rarity] ?? 0) + 1;
          }
        }
      }
    }

    const upTo = model.runTo(depth, 1, 1, 0, new Float64Array(model.size));
    const before = model.runTo(depth - 1, 1, 1, 0, new Float64Array(model.size));
    const floorOf = (index: number): number => (upTo[index] ?? 0) - (before[index] ?? 0);
    const close = (seen: number, mean: number): void => {
      const error = 4 * Math.sqrt(Math.max(mean, 1e-4) / FLOORS) + 0.02 * mean + 2e-4;
      expect(Math.abs(seen / FLOORS - mean)).toBeLessThanOrEqual(error);
    };
    for (let rarity = 3; rarity < RARITIES; rarity += 1) {
      let gear = 0;
      for (let slot = 0; slot < SLOTS; slot += 1)
        gear += floorOf(model.at.gear + slot * RARITIES + rarity);
      close(byRarity[rarity] ?? 0, gear);
    }
    close(organs, floorOf(model.at.organs));
    close(relics, floorOf(model.at.relics));
    let library = 0;
    for (let index = 0; index < model.library.length; index += 1)
      library += floorOf(model.at.library + index);
    close(books, library);
  });

  it('adds a run up floor by floor', () => {
    const three = model.runTo(3, 1, 1, 1, new Float64Array(model.size));
    const two = model.runTo(2, 1, 1, 1, new Float64Array(model.size));
    const halved = model.runTo(3, 0.5, 0.5, 0.5, new Float64Array(model.size));
    expect(three[model.at.gold] ?? 0).toBeGreaterThan(two[model.at.gold] ?? 0);
    expect(halved[model.at.gold] ?? 0).toBeCloseTo((three[model.at.gold] ?? 0) / 2, 6);
  });
});

describe('the simulation', () => {
  let funded: Summary;

  beforeAll(() => {
    funded = simulate(
      small({ contractTotalCap: 40_000, treasuryStart: PLANNED_TREASURY }),
      catalogue,
      book,
      model,
    );
  });

  it('gives the same answer for the same seed', () => {
    const first = simulate(small(), catalogue, book, model);
    const second = simulate(small(), catalogue, book, model);
    expect({ ...second, wallMs: 0 }).toEqual({ ...first, wallMs: 0 });
    const other = simulate(small({ seed: 7 }), catalogue, book, model);
    expect(other.totals.runs).not.toBe(first.totals.runs);
  });

  it('loses no coin and makes none', () => {
    const totals = funded.totals;
    const into = totals.deposited + totals.contractPaid;
    const out = sum(totals.burnt) + sum(totals.toTreasury) + totals.coinHeld;
    expect(out).toBeCloseTo(into, 3);
    expect(totals.treasury).toBeCloseTo(
      funded.scenario.treasuryStart + sum(totals.toTreasury) - totals.contractPaid,
      3,
    );
    expect(totals.contractPaid).toBeGreaterThan(0);
  });

  it('loses no gold and makes none it does not count', () => {
    const totals = funded.totals;
    expect(sum(totals.goldIn) - sum(totals.goldOut)).toBe(totals.goldHeld);
  });

  it('never mints past a cap', () => {
    // A library thousands of times as generous, so the caps are reached within the run.
    const generous = simulate(small({ libraryScale: 5000, days: 60 }), catalogue, book, model);
    let capped = 0;
    for (const row of generous.supply) {
      if (row.bookCap > 0) expect(row.books).toBeLessThanOrEqual(row.bookCap);
      if (row.pageCap > 0) expect(row.pages).toBeLessThanOrEqual(row.pageCap);
      if (row.outcomeCap > 0) expect(row.made).toBeLessThanOrEqual(row.outcomeCap);
      if (row.bookCap > 0 && row.books === row.bookCap) capped += 1;
    }
    expect(capped).toBeGreaterThan(0);
    expect(generous.totals.findsRefused.some((count) => count > 0)).toBe(true);
  });

  it('pays no contract token while contracts are unfunded', () => {
    const unfunded = simulate(
      small({ contractTotalCap: null, treasuryStart: 0 }),
      catalogue,
      book,
      model,
    );
    expect(unfunded.totals.contractPaid).toBe(0);
    expect(unfunded.totals.refused.unfunded).toBe(unfunded.totals.contractEarned);
    expect(unfunded.totals.contractEarned).toBeGreaterThan(0);
  });

  it('counts every run once, as a death, an extraction or a climb out', () => {
    const totals = funded.totals;
    expect(totals.deaths + totals.extractions + totals.ropeSaves).toBe(totals.runs);
  });

  it('plays every run as a character of a class, and makes another after each death', () => {
    // Decision 0073: each run is some class's, and every death makes the next character.
    const classes = Object.values(funded.classes);
    expect(classes.reduce((all, one) => all + one.runs, 0)).toBe(funded.totals.runs);
    expect(classes.reduce((all, one) => all + one.deaths, 0)).toBe(funded.totals.deaths);
    const made = classes.reduce((all, one) => all + one.characters, 0);
    expect(made).toBeGreaterThan(funded.totals.deaths);
    for (const one of classes) expect(one.characters).toBeGreaterThan(0);
  });

  it('buys arrows only for Rangers and mana draughts only for Mystics, at the shelf price', () => {
    const { knight, ranger, mystic, assassin } = funded.classes;
    const price = (id: string): number =>
      catalogue.store.find((offer) => offer.definition === id)?.price ?? 0;
    const stack = catalogue.items.get('arrows')?.stack ?? 20;
    for (const other of [knight, assassin]) expect(other.supplyGold).toBe(0);
    expect(ranger.manaDraughtsBought).toBe(0);
    expect(mystic.arrowsBought).toBe(0);
    expect(ranger.arrowsBought).toBeGreaterThan(0);
    expect(ranger.supplyGold).toBe((ranger.arrowsBought / stack) * price('arrows'));
    expect(mystic.supplyGold).toBe(mystic.manaDraughtsBought * price('mana_draught'));
  });

  it('gives no kit and buys no class supplies in the game before classes', () => {
    const before = simulate(small({ classes: false }), catalogue, book, model);
    for (const one of Object.values(before.classes)) {
      expect(one.characters).toBe(0);
      expect(one.supplyGold).toBe(0);
    }
    expect(sum(before.totals.goldIn) - sum(before.totals.goldOut)).toBe(before.totals.goldHeld);
  });
});

describe('the world', () => {
  function purse(coin = 0): Purse {
    return { coin, gold: 0, goldEarned: 0, tokensToday: 0, tokensDay: -1 };
  }

  it('burns a sink’s share and sends the rest to the treasury', () => {
    const world = new World(
      small({ sinkBurnShare: 0.5, craftBurnShare: 1, treasuryStart: 0 }),
      catalogue,
      model,
      book,
    );
    const player = purse(1_000);
    expect(world.charge(player, 100, 'insure')).toBe(true);
    expect(world.charge(player, 100, 'craft')).toBe(true);
    expect(world.charge(player, 10_000, 'dye')).toBe(false);
    expect(player.coin).toBe(800);
    expect(world.treasury).toBe(50);
    expect(world.metrics.burnt.insure[0]).toBe(50);
    expect(world.metrics.burnt.craft[0]).toBe(100);
  });

  it('holds contract payouts to the account cap, the total cap and the treasury', () => {
    const world = new World(
      small({ contractTotalCap: 1_000, contractAccountCap: 600, treasuryStart: 700 }),
      catalogue,
      model,
      book,
    );
    world.startDay(0);
    const first = purse();
    const second = purse();
    expect(world.payToken(first, 400)).toBeNull();
    expect(world.payToken(first, 400)).toBe('account_cap');
    expect(world.payToken(second, 400)).toBe('treasury_empty');
    expect(world.payToken(second, 300)).toBeNull();
    expect(world.payToken(second, 400)).toBe('treasury_cap');
    world.startDay(1);
    world.treasury = 10_000;
    expect(world.payToken(first, 600)).toBeNull();
    expect(first.coin).toBe(1_000);
  });

  it('turns a book past its cap into a page, and a page past its cap into nothing', () => {
    const world = new World(small(), catalogue, model, book);
    const recipe = model.recipes.findIndex((entry) => entry.bookCap > 0);
    const definition = model.recipes[recipe];
    if (definition === undefined) throw new Error('no capped recipe');
    for (let copy = 0; copy < definition.bookCap; copy += 1) {
      expect(world.mint(recipe, 0, 1)).toEqual({ recipe, page: 0 });
    }
    expect(world.mint(recipe, 0, 2)).toEqual({ recipe, page: 2 });
    for (let copy = 1; copy < definition.pageCap; copy += 1) world.mint(recipe, 2, 1);
    expect(world.mint(recipe, 2, 1)).toBeNull();
    expect(world.mint(recipe, 0, 2)).toBeNull();
  });
});

describe('the generator', () => {
  it('draws Poisson counts with the right mean', () => {
    const rng = new FastRng(9);
    for (const mean of [0.05, 3, 80]) {
      let total = 0;
      for (let draw = 0; draw < 20_000; draw += 1) total += rng.poisson(mean);
      expect(total / 20_000).toBeCloseTo(mean, mean < 1 ? 2 : 0);
    }
  });
});
