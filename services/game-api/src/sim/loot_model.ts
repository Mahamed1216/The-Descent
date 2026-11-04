/**
 * What a floor gives up, worked out from the loot rules rather than rolled. Decision 0041.
 *
 * The simulation's players open hundreds of millions of containers between them, and rolling
 * each one through the server's BigInt generator would take hours. Every rule a claim follows
 * is a sum of expectations, so this works out, for each loot table at each depth, how many of
 * each thing one search gives up on average: wearable items by slot and rarity, things to sell
 * by how much gold they fetch per cell of the bag, gold, trophies, supplies, reagents, and the
 * library's books and pages. A floor is a weighted sum of its sources, and a run to floor `t`
 * the sum of its floors, so what a run could have found is three lookups. The simulation then
 * draws what this particular run did find from those averages.
 *
 * It follows `rollLoot`, `rollGold`, `rollGoldPile`, `rollReagents` and `rollTreasure` rule
 * for rule, and `test/sim.test.ts` holds it to them against thousands of real rolls, so a
 * change to the rolls this misses fails there rather than quietly skewing the economy. A
 * floor's treasure (decision 0042) is counted where it lies, in its containers or its bodies,
 * so a run that searches half of them finds half of it.
 */

import {
  biomeForDepth,
  treasureRate,
  type Biome,
  type Catalogue,
  type ItemDefinition,
  type Recipe,
  type TreasureKind,
} from '../content/catalogue.js';
import { sellPrice } from '../economy/gold.js';
import {
  hostWeight,
  isTreasureOnly,
  RARITY_COMMON,
  RARITY_NAMED_UNIQUE,
  treasureEntries,
} from '../items/roll.js';

/** Gear slots, weapon to lantern. The game's `ItemDefinition.Slot`. */
export const SLOTS = 10;
/** Rarity rungs, Worn to Named Unique. */
export const RARITIES = 10;
/** The slot a lantern hangs in: it lights the way rather than deciding a fight. */
export const LIGHT_SLOT = 9;
/** The rung `rareScale` scales from. */
const RARE = 3;
/** Buckets of gold per cell of the bag: under 1, then 1, 2, 4 and so on to 1024 and over. */
export const SALE_BUCKETS = 12;

const SUPPLY_KINDS: ReadonlySet<string> = new Set([
  'draught',
  'skeleton_key',
  'rope',
  // A Ranger's arrows and a Mystic's mana draughts (decisions 0070 and 0071).
  'ammo',
  'mana_draught',
]);

/** Where each kind of number sits in a flat vector of rates. */
export interface Offsets {
  /** Gold, and its variance, so a run's gold can be drawn rather than assumed. */
  readonly gold: number;
  readonly goldVariance: number;
  readonly organs: number;
  readonly relics: number;
  /** SLOTS × RARITIES: wearable items by slot and rarity. */
  readonly gear: number;
  /** The same cells, summing each item's tier, for the tier an upgrade is likely to be. */
  readonly gearTier: number;
  /** SALE_BUCKETS each: how many things to sell, what they fetch and how much room they take. */
  readonly saleCount: number;
  readonly saleValue: number;
  readonly saleCells: number;
  /** RARITIES: every item found at exactly this rarity, for the contracts that count finds. */
  readonly finds: number;
  readonly trophies: number;
  readonly supplies: number;
  readonly reagents: number;
  readonly library: number;
}

/** One thing the library can turn up: a recipe's book, or one of its pages. */
export interface LibraryEntry {
  /** The recipe's place in `LootModel.recipes`. */
  readonly recipe: number;
  /** Which page, from 1; nought for the whole book. */
  readonly page: number;
}

/** A floor's sources, each searched in full. */
interface Floor {
  readonly containers: Float64Array;
  readonly bodies: Float64Array;
  readonly piles: Float64Array;
}

/** Adds `amount` to one cell of a vector. */
export function addTo(vector: Float64Array, index: number, amount: number): void {
  vector[index] = (vector[index] ?? 0) + amount;
}

/** The mean of the server's `Rng.int(low, high)`, which answers `low` when the range is empty. */
function meanInt(low: number, high: number): number {
  return high <= low ? low : (low + high) / 2;
}

/**
 * The mean and variance of `max(1, round(base × scale))` for `base` drawn evenly from
 * `low..high`: the shape of every gold roll. Worked out exactly, value by value, because the
 * ranges are small and the rounding is the server's.
 */
function goldMoments(low: number, high: number, scale: number): [number, number] {
  let sum = 0;
  let squares = 0;
  const top = high <= low ? low : high;
  const count = top - low + 1;
  for (let base = low; base <= top; base += 1) {
    const amount = Math.max(1, Math.round(base * scale));
    sum += amount;
    squares += amount * amount;
  }
  const mean = sum / count;
  return [mean, squares / count - mean * mean];
}

export class LootModel {
  readonly trophies: readonly string[];
  readonly supplies: readonly string[];
  readonly reagents: readonly string[];
  readonly recipes: readonly Recipe[];
  readonly library: readonly LibraryEntry[];
  readonly creatures: readonly string[];
  readonly at: Offsets;
  readonly size: number;
  /** Which biome each floor belongs to, from 1. */
  readonly biomeAt: readonly string[];
  /** Per floor, from 1: bodies of each creature a floor holds. */
  readonly bodiesAt: readonly Float64Array[];

  private readonly indexOf = new Map<string, number>();
  private readonly bookIndex: number[] = [];
  private readonly pageIndex: number[][] = [];
  private readonly reagentDefinitions: readonly ItemDefinition[];
  private readonly sources = new Map<string, Float64Array>();
  private readonly floors: Floor[] = [];
  /** Running sums of `floors` from floor 1. */
  private readonly upTo: Floor[] = [];
  private readonly containerCounts: number[] = [0];
  private readonly containerTotals: number[] = [0];
  private readonly bodyCounts: number[] = [0];
  private readonly bodyTotals: number[] = [0];

  constructor(
    private readonly catalogue: Catalogue,
    /** The deepest floor worked out. A deeper floor is taken to give up what this one does. */
    readonly deepest: number,
    /** Rare and rarer gear's loot weights, against today's: for trying a retune. */
    readonly rareScale = 1,
  ) {
    const ofKind = (test: (item: ItemDefinition) => boolean): string[] =>
      [...catalogue.items.values()]
        .filter(test)
        .map((item) => item.id)
        .sort();
    this.trophies = ofKind((item) => item.kind === 'trophy');
    this.supplies = ofKind((item) => SUPPLY_KINDS.has(item.kind));
    this.reagents = ofKind((item) => item.kind === 'reagent');
    this.reagentDefinitions = this.reagents.map((id) => catalogue.items.get(id) as ItemDefinition);
    for (const list of [this.trophies, this.supplies, this.reagents]) {
      list.forEach((id, index) => this.indexOf.set(id, index));
    }
    this.recipes = [...catalogue.crafting.recipes.values()];
    const library: LibraryEntry[] = [];
    this.recipes.forEach((recipe, index) => {
      this.bookIndex.push(library.length);
      library.push({ recipe: index, page: 0 });
      const pages: number[] = [];
      recipe.pages.forEach((_page, page) => {
        pages.push(library.length);
        library.push({ recipe: index, page: page + 1 });
      });
      this.pageIndex.push(pages);
    });
    this.library = library;
    const creatures = new Set<string>();
    for (const biome of catalogue.biomes.values()) {
      for (const creature of biome.creatures) creatures.add(creature.id);
    }
    this.creatures = [...creatures].sort();

    let next = 0;
    const take = (count: number): number => {
      const start = next;
      next += count;
      return start;
    };
    this.at = {
      gold: take(1),
      goldVariance: take(1),
      organs: take(1),
      relics: take(1),
      gear: take(SLOTS * RARITIES),
      gearTier: take(SLOTS * RARITIES),
      saleCount: take(SALE_BUCKETS),
      saleValue: take(SALE_BUCKETS),
      saleCells: take(SALE_BUCKETS),
      finds: take(RARITIES),
      trophies: take(this.trophies.length),
      supplies: take(this.supplies.length),
      reagents: take(this.reagents.length),
      library: take(this.library.length),
    };
    this.size = next;

    const biomes: string[] = [''];
    const bodies: Float64Array[] = [new Float64Array(this.creatures.length)];
    const empty: Floor = this.emptyFloor();
    this.floors.push(empty);
    this.upTo.push(empty);
    for (let depth = 1; depth <= deepest; depth += 1) {
      const [name, floor, counts] = this.floorAt(depth);
      biomes.push(name);
      const biome = this.catalogue.biomes.get(name);
      this.containerCounts.push(
        biome === undefined ? 0 : [...biome.containerMeans.values()].reduce((a, b) => a + b, 0),
      );
      bodies.push(counts);
      this.bodyCounts.push(counts.reduce((sum, count) => sum + count, 0));
      this.bodyTotals.push((this.bodyTotals[depth - 1] ?? 0) + (this.bodyCounts[depth] ?? 0));
      this.containerTotals.push(
        (this.containerTotals[depth - 1] ?? 0) + (this.containerCounts[depth] ?? 0),
      );
      this.floors.push(floor);
      const before = this.upTo[depth - 1] as Floor;
      this.upTo.push({
        containers: LootModel.sum(before.containers, floor.containers),
        bodies: LootModel.sum(before.bodies, floor.bodies),
        piles: LootModel.sum(before.piles, floor.piles),
      });
    }
    this.biomeAt = biomes;
    this.bodiesAt = bodies;
  }

  /** The place of a trophy, supply or reagent id in its block of the vector, or -1. */
  index(id: string): number {
    return this.indexOf.get(id) ?? -1;
  }

  /** Where a recipe's book sits in the library block. */
  bookOf(recipe: number): number {
    return this.bookIndex[recipe] ?? -1;
  }

  /** Where a recipe's page (from 1) sits in the library block. */
  pageOf(recipe: number, page: number): number {
    return this.pageIndex[recipe]?.[page - 1] ?? -1;
  }

  /**
   * What a run that reached floor `depth` could have found, searching this share of the
   * containers, bodies and gold piles of every floor on the way, written into `into`.
   */
  runTo(
    depth: number,
    containers: number,
    bodies: number,
    piles: number,
    into: Float64Array,
  ): Float64Array {
    const sums = this.upTo[Math.min(Math.max(depth, 0), this.deepest)] as Floor;
    // Floors past the deepest worked out are taken to give up what the deepest does.
    const beyond = Math.max(0, depth - this.deepest);
    const last = this.floors[this.deepest] as Floor;
    for (let index = 0; index < this.size; index += 1) {
      into[index] =
        containers * ((sums.containers[index] ?? 0) + beyond * (last.containers[index] ?? 0)) +
        bodies * ((sums.bodies[index] ?? 0) + beyond * (last.bodies[index] ?? 0)) +
        piles * ((sums.piles[index] ?? 0) + beyond * (last.piles[index] ?? 0));
    }
    return into;
  }

  /** The mean and variance of the gold in a run's loose piles, searching this share of them. */
  pileGold(depth: number, share: number): [number, number] {
    const sums = this.upTo[Math.min(Math.max(depth, 0), this.deepest)] as Floor;
    const last = this.floors[this.deepest] as Floor;
    const beyond = Math.max(0, depth - this.deepest);
    const mean = (sums.piles[this.at.gold] ?? 0) + beyond * (last.piles[this.at.gold] ?? 0);
    const variance =
      (sums.piles[this.at.goldVariance] ?? 0) + beyond * (last.piles[this.at.goldVariance] ?? 0);
    return [mean * share, variance * share];
  }

  /** How many containers a floor holds, all told. */
  containersOn(depth: number): number {
    return this.containerCounts[Math.min(Math.max(depth, 0), this.deepest)] ?? 0;
  }

  /** How many containers the floors from 1 to `depth` hold between them. */
  containersTo(depth: number): number {
    return this.runningTotal(this.containerTotals, this.containerCounts, depth);
  }

  /** How many bodies the floors from 1 to `depth` hold between them. */
  bodiesTo(depth: number): number {
    return this.runningTotal(this.bodyTotals, this.bodyCounts, depth);
  }

  private runningTotal(
    totals: readonly number[],
    counts: readonly number[],
    depth: number,
  ): number {
    const within = Math.min(Math.max(depth, 0), this.deepest);
    const beyond = Math.max(0, depth - this.deepest);
    return (totals[within] ?? 0) + beyond * (counts[this.deepest] ?? 0);
  }

  /** What one search of a source drawing on `table` at `depth` gives up on average. */
  source(table: string, depth: number): Float64Array {
    const key = `${table}@${depth}`;
    const known = this.sources.get(key);
    if (known !== undefined) return known;
    const made = this.rates(table, depth);
    this.sources.set(key, made);
    return made;
  }

  /** The chance of each rarity for a piece of gear rolled at `depth`. `rollRarity`. */
  rarityAt(depth: number): Float64Array {
    const chances = new Float64Array(RARITIES);
    const weights = this.catalogue.bands.map(
      (band) =>
        Math.max(0, band.lootWeight + band.lootWeightPerDepth * Math.max(0, depth - 1)) *
        (band.rarity >= RARE ? this.rareScale : 1),
    );
    const total = weights.reduce((sum, weight) => sum + weight, 0);
    if (total <= 0) {
      addTo(chances, this.catalogue.bands[0]?.rarity ?? 0, 1);
      return chances;
    }
    this.catalogue.bands.forEach((band, index) => {
      addTo(chances, band.rarity, (weights[index] ?? 0) / total);
    });
    return chances;
  }

  private rates(tableName: string, depth: number): Float64Array {
    const out = new Float64Array(this.size);
    const table = this.catalogue.loot.get(tableName);
    if (table === undefined) throw new Error(`no such loot table ${tableName}`);

    // Items: guaranteed rows, then the weighted picks, a nothing among them. `rollLoot`.
    const expected = new Map<string, number>();
    const add = (id: string, count: number): void => {
      expected.set(id, (expected.get(id) ?? 0) + count);
    };
    const ordinary = table.entries.filter(
      (entry) => !isTreasureOnly(this.catalogue.items.get(entry.definition)),
    );
    for (const entry of ordinary) {
      if (entry.guaranteed && entry.minDepth <= depth) {
        add(entry.definition, meanInt(entry.countMin, entry.countMax));
      }
    }
    const optional = ordinary.filter((entry) => !entry.guaranteed && entry.minDepth <= depth);
    const weight =
      optional.reduce((sum, entry) => sum + Math.max(0, entry.weight), 0) +
      Math.max(0, table.nothingWeight);
    const rolls = Math.max(
      0,
      meanInt(table.rollsMin, table.rollsMax) +
        Math.floor(table.rollsPerDepth * Math.max(0, depth - 1)),
    );
    if (weight > 0) {
      for (const entry of optional) {
        const picked = (rolls * Math.max(0, entry.weight)) / weight;
        add(entry.definition, picked * meanInt(entry.countMin, entry.countMax));
      }
    }
    const rarity = this.rarityAt(depth);
    for (const [id, count] of expected) this.addItem(out, id, count, rarity);

    // Gold. `rollGold`.
    if (table.goldChance > 0 && table.goldRange[1] > 0) {
      const low = Math.max(0, Math.min(table.goldRange[0], table.goldRange[1]));
      const high = Math.max(table.goldRange[0], table.goldRange[1]);
      const [mean, variance] = goldMoments(
        low,
        high,
        1 + table.goldPerDepth * Math.max(0, depth - 1),
      );
      const chance = Math.min(1, table.goldChance);
      addTo(out, this.at.gold, chance * mean);
      addTo(out, this.at.goldVariance, chance * (variance + mean * mean) - (chance * mean) ** 2);
    }

    // Reagents: at most one kind, by the table's chance. `rollReagents`.
    if (table.reagentChance > 0) {
      const here = this.reagentDefinitions.filter((item) => {
        const source = item.reagent;
        return (
          source !== undefined &&
          source.foundIn.includes(tableName) &&
          depth >= source.minDepth &&
          (source.maxDepth === 0 || depth <= source.maxDepth)
        );
      });
      const total = here.reduce((sum, item) => sum + Math.max(0, item.reagent?.findWeight ?? 0), 0);
      if (total > 0) {
        const chance = Math.min(1, table.reagentChance);
        for (const item of here) {
          const source = item.reagent;
          if (source === undefined) continue;
          addTo(
            out,
            this.at.reagents + this.index(item.id),
            ((chance * Math.max(0, source.findWeight)) / total) *
              meanInt(source.countMin, source.countMax),
          );
        }
      }
    }

    return out;
  }

  /** Adds `count` of item `id`, rolled at `rarity`'s chances, to `out`. `rollItem`. */
  private addItem(out: Float64Array, id: string, count: number, rarity: Float64Array): void {
    const definition = this.catalogue.items.get(id);
    if (definition === undefined) return;
    if (!definition.wearable) {
      const rung = definition.fixedRarity >= 0 ? definition.fixedRarity : RARITY_COMMON;
      addTo(out, this.at.finds + rung, count);
      if (definition.kind === 'trophy') addTo(out, this.at.trophies + this.index(id), count);
      else if (SUPPLY_KINDS.has(definition.kind)) {
        addTo(out, this.at.supplies + this.index(id), count);
      } else this.addSale(out, definition, rung, count);
      return;
    }
    if (definition.unique) {
      this.addGear(out, definition, RARITY_NAMED_UNIQUE, count);
      return;
    }
    if (definition.kind === 'organ' || definition.kind === 'relic') {
      addTo(out, definition.kind === 'organ' ? this.at.organs : this.at.relics, count);
      for (let rung = 0; rung < RARITIES; rung += 1) {
        addTo(out, this.at.finds + rung, count * (rarity[rung] ?? 0));
      }
      return;
    }
    for (let rung = 0; rung < RARITIES; rung += 1) {
      const share = count * (rarity[rung] ?? 0);
      if (share <= 0) continue;
      this.addGear(out, definition, rung, share);
      this.addSale(out, definition, rung, share);
    }
  }

  private addGear(
    out: Float64Array,
    definition: ItemDefinition,
    rarity: number,
    count: number,
  ): void {
    const cell = Math.min(Math.max(definition.slot, 0), SLOTS - 1) * RARITIES + rarity;
    addTo(out, this.at.gear + cell, count);
    addTo(out, this.at.gearTier + cell, count * definition.tier);
    addTo(out, this.at.finds + rarity, count);
  }

  /** Something the quartermaster would buy, filed by the gold it fetches per cell of the bag. */
  private addSale(
    out: Float64Array,
    definition: ItemDefinition,
    rarity: number,
    count: number,
  ): void {
    const condition = Math.min(
      1,
      Math.max(0, (definition.conditionRange[0] + definition.conditionRange[1]) / 2),
    );
    const value = sellPrice(this.catalogue, definition.id, rarity, condition);
    if (value <= 0) return;
    const cells = Math.max(1, definition.gridSize[0] * definition.gridSize[1]);
    const perCell = value / cells;
    const bucket = perCell < 1 ? 0 : Math.min(SALE_BUCKETS - 1, 1 + Math.floor(Math.log2(perCell)));
    addTo(out, this.at.saleCount + bucket, count);
    addTo(out, this.at.saleValue + bucket, count * value);
    addTo(out, this.at.saleCells + bucket, count * cells);
  }

  private floorAt(depth: number): [string, Floor, Float64Array] {
    const found = biomeForDepth(this.catalogue, depth);
    const floor = this.emptyFloor();
    const counts = new Float64Array(this.creatures.length);
    if (found === null) return ['', floor, counts];
    const [name, biome] = found;
    for (const [table, mean] of biome.containerMeans) {
      LootModel.addScaled(floor.containers, this.source(table, depth), mean);
    }
    const weight = biome.creatures.reduce((sum, creature) => sum + Math.max(0, creature.weight), 0);
    if (weight > 0) {
      for (const creature of biome.creatures) {
        const bodies =
          (biome.enemyCount * Math.max(0, creature.weight) * creature.packSize) / weight;
        LootModel.addScaled(floor.bodies, this.source(creature.lootTable, depth), bodies);
        addTo(counts, this.creatures.indexOf(creature.id), bodies);
      }
    }
    this.addTreasure(floor, biome, depth);
    // Loose piles: gold and nothing else. `rollGoldPile`.
    const low = Math.max(1, Math.min(biome.goldPileRange[0], biome.goldPileRange[1]));
    const high = Math.max(low, Math.max(biome.goldPileRange[0], biome.goldPileRange[1]));
    const [mean, variance] = goldMoments(
      low,
      high,
      1 + biome.goldPilePerDepth * Math.max(0, depth - 1),
    );
    addTo(floor.piles, this.at.gold, biome.goldPileCount * mean);
    addTo(floor.piles, this.at.goldVariance, biome.goldPileCount * variance);
    return [name, floor, counts];
  }

  /**
   * A floor's treasure, kind by kind: how many it holds, shared among its sources by their
   * treasure weights, each counted as the item it would be in that source. `rollTreasure`.
   */
  private addTreasure(floor: Floor, biome: Biome, depth: number): void {
    const creatures = biome.creatures.reduce(
      (sum, creature) => sum + Math.max(0, creature.weight),
      0,
    );
    const hosts: { table: string; count: number; into: Float64Array }[] = [];
    for (const [table, mean] of biome.containerMeans) {
      hosts.push({ table, count: mean, into: floor.containers });
    }
    if (creatures > 0) {
      for (const creature of biome.creatures) {
        const bodies =
          (biome.enemyCount * Math.max(0, creature.weight) * creature.packSize) / creatures;
        hosts.push({ table: creature.lootTable, count: bodies, into: floor.bodies });
      }
    }
    for (const kind of this.catalogue.treasure) {
      const rate = treasureRate(kind, depth);
      if (rate <= 0) continue;
      const shares = hosts.map(
        (host) =>
          host.count * hostWeight(this.catalogue, kind, this.catalogue.loot.get(host.table), depth),
      );
      const total = shares.reduce((sum, share) => sum + share, 0);
      if (total <= 0) continue;
      hosts.forEach((host, index) => {
        const share = (rate * (shares[index] ?? 0)) / total;
        if (share > 0) this.addFind(host.into, kind, host.table, depth, share);
      });
    }
  }

  /** `count` finds of `kind` lying in sources drawing on `tableName`, as the items they are. */
  private addFind(
    out: Float64Array,
    kind: TreasureKind,
    tableName: string,
    depth: number,
    count: number,
  ): void {
    if (kind.kind === 'book') {
      const here = this.recipes
        .map((recipe, index) => ({ recipe, index }))
        .filter(
          ({ recipe }) =>
            recipe.tier === kind.tier &&
            depth >= recipe.minDepth &&
            (recipe.maxDepth === 0 || depth <= recipe.maxDepth),
        );
      const total = here.reduce((sum, { recipe }) => sum + Math.max(0, recipe.findWeight), 0);
      if (total <= 0) return;
      for (const { recipe, index } of here) {
        const found = (count * Math.max(0, recipe.findWeight)) / total;
        const book = Math.min(
          1,
          Math.max(0, this.catalogue.crafting.rules.bookShare[recipe.tier] ?? 0),
        );
        addTo(out, this.at.library + this.bookOf(index), found * book);
        const pages = recipe.pages.length;
        for (let page = 1; page <= pages; page += 1) {
          addTo(out, this.at.library + this.pageOf(index, page), (found * (1 - book)) / pages);
        }
      }
      return;
    }
    const table = this.catalogue.loot.get(tableName);
    if (table === undefined) return;
    const entries = treasureEntries(this.catalogue, kind.kind, table, depth);
    const weights = entries.map((entry) => Math.max(0, entry.weight));
    const total = weights.reduce((sum, weight) => sum + weight, 0);
    entries.forEach((entry, index) => {
      const definition = this.catalogue.items.get(entry.definition);
      if (definition === undefined) return;
      const share =
        count * (total > 0 ? (weights[index] ?? 0) / total : 1 / Math.max(1, entries.length));
      if (definition.unique) {
        this.addGear(out, definition, RARITY_NAMED_UNIQUE, share);
      } else if (definition.kind === 'organ' || definition.kind === 'relic') {
        addTo(out, definition.kind === 'organ' ? this.at.organs : this.at.relics, share);
        addTo(out, this.at.finds + kind.rarity, share);
      } else {
        this.addGear(out, definition, kind.rarity, share);
        this.addSale(out, definition, kind.rarity, share);
      }
    });
  }

  private emptyFloor(): Floor {
    return {
      containers: new Float64Array(this.size),
      bodies: new Float64Array(this.size),
      piles: new Float64Array(this.size),
    };
  }

  private static addScaled(into: Float64Array, from: Float64Array, scale: number): void {
    for (let index = 0; index < from.length; index += 1) {
      into[index] = (into[index] ?? 0) + (from[index] ?? 0) * scale;
    }
  }

  private static sum(a: Float64Array, b: Float64Array): Float64Array {
    const out = new Float64Array(a.length);
    for (let index = 0; index < a.length; index += 1)
      out[index] = (a[index] ?? 0) + (b[index] ?? 0);
    return out;
  }
}
