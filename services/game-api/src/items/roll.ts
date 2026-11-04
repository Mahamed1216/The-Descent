/**
 * Minting an item.
 *
 * This is the function Phase 9's acceptance criterion is about. "The client
 * cannot manufacture loot" is true because loot is made here, from content the
 * server read off disk, using a seed the server issued, and the client is told
 * the answer.
 *
 * Ported from the game's `ItemFactory`, `RarityTable`, `RarityBand` and
 * `AffixRoller`, in that order of resolution:
 *
 *     rarity   -> from the band weights, which shift with depth
 *     quality  -> uniform inside the band
 *     condition-> uniform inside the base's range
 *     affixes  -> legal combinations only, one at a time
 *
 * The client keeps its own copy of all of this for offline and development
 * play. That copy is not an authority and never was; from 9d it never decides
 * what anybody owns.
 */

import {
  chargesWhenMade,
  treasureRate,
  type AffixDefinition,
  type Biome,
  type Catalogue,
  type ItemDefinition,
  type LootEntry,
  type LootTable,
  type RarityBand,
  type Recipe,
  type TreasureKind,
} from '../content/catalogue.js';
import type { Rng } from '../content/rng.js';

/** Matching `AffixDefinition.Kind` in the game. */
export const AFFIX_STAT = 0;
export const AFFIX_TRAIT = 2;

/** Matching `ItemRarity.Tier.COMMON` in the game. */
export const RARITY_COMMON = 1;
/** The Named Unique rung of the rarity ladder: one of a kind. */
export const RARITY_NAMED_UNIQUE = 9;

export interface RolledItem {
  readonly definition: string;
  readonly rarity: number;
  readonly quality: number;
  readonly condition: number;
  readonly affixes: readonly string[];
  readonly charges: number;
}

/** The band for a rarity, or the lowest one if the tier has none. */
function bandFor(catalogue: Catalogue, rarity: number): RarityBand {
  const found = catalogue.bands.find((band) => band.rarity === rarity);
  if (found !== undefined) return found;
  const first = catalogue.bands[0];
  if (first === undefined) throw new Error('the rarity table has no bands');
  return first;
}

/**
 * Which rung this roll lands on.
 *
 * Weights shift with depth, which is how going deeper pays better without
 * anything else changing. The reason floor number is server-issued: it is the
 * single most valuable integer for a client to inflate.
 */
export function rollRarity(catalogue: Catalogue, depth: number, rng: Rng): number {
  const weights = catalogue.bands.map((band) =>
    Math.max(0, band.lootWeight + band.lootWeightPerDepth * Math.max(0, depth - 1)),
  );
  const index = rng.weightedIndex(weights);
  const band = catalogue.bands[index < 0 ? 0 : index];
  return band?.rarity ?? 0;
}

/**
 * Whether an affix may appear on this item at this rarity.
 *
 * The same rules as `AffixRules.may_appear_on`: slot, family, and the minimum
 * rung the affix is worth appearing on.
 */
export function mayAppearOn(
  affix: AffixDefinition,
  definition: ItemDefinition,
  rarity: number,
): boolean {
  if (rarity < affix.minRarity) return false;
  if (affix.allowedSlots.length > 0 && !affix.allowedSlots.includes(definition.slot)) return false;
  if (affix.allowedFamilies.length > 0 && !affix.allowedFamilies.includes(definition.family)) {
    return false;
  }
  return true;
}

/**
 * Whether a set of affixes can coexist.
 *
 * Two from the same group contradict each other, and a tag one affix excludes
 * cannot be present on another. Checked as a set rather than pairwise on the
 * way in, because "is this combination legal" is the question that matters and
 * it is the one a hand-edited save would try to answer differently.
 */
export function isValidCombination(affixes: readonly AffixDefinition[]): boolean {
  const groups = new Set<string>();
  const tags = new Set<string>();
  const excluded = new Set<string>();

  for (const affix of affixes) {
    if (affix.group !== '') {
      if (groups.has(affix.group)) return false;
      groups.add(affix.group);
    }
    for (const tag of affix.tags) tags.add(tag);
    for (const tag of affix.excludesTags) excluded.add(tag);
  }

  for (const tag of excluded) {
    if (tags.has(tag)) return false;
  }
  return true;
}

/** How many affixes this band wants, and of what kinds. */
function rollAffixes(
  catalogue: Catalogue,
  definition: ItemDefinition,
  rarity: number,
  pool: readonly string[],
  band: RarityBand,
  rng: Rng,
): string[] {
  const wanted = rng.int(band.affixMin, band.affixMax);
  if (wanted <= 0) return [];

  const candidates: AffixDefinition[] = [];
  for (const id of pool) {
    const affix = catalogue.affixes.get(id);
    if (affix !== undefined && mayAppearOn(affix, definition, rarity)) candidates.push(affix);
  }
  if (candidates.length === 0) return [];

  const chosen: AffixDefinition[] = [];
  let statCount = 0;

  // A trait first when the band demands one, so a band that requires identity
  // does not spend all its slots on numbers and then have none left.
  if (band.requiresTrait) {
    const traits = candidates.filter((affix) => affix.kind === AFFIX_TRAIT);
    const trait = traits[rng.weightedIndex(traits.map((affix) => affix.weight))];
    if (trait !== undefined) chosen.push(trait);
  }

  // Drawn one at a time and tested against the whole set, so nothing is ever
  // added that makes the combination illegal. Bounded rather than looped until
  // satisfied: a pool with nothing legal left must end the loop, not spin.
  let attempts = 0;
  const limit = candidates.length * 4 + 8;
  while (chosen.length < wanted && attempts < limit) {
    attempts += 1;
    const remaining = candidates.filter((affix) => {
      if (chosen.includes(affix)) return false;
      if (affix.kind === AFFIX_STAT && statCount >= band.statAffixCap) return false;
      return isValidCombination([...chosen, affix]);
    });
    if (remaining.length === 0) break;

    const picked = remaining[rng.weightedIndex(remaining.map((affix) => affix.weight))];
    if (picked === undefined) break;
    chosen.push(picked);
    if (picked.kind === AFFIX_STAT) statCount += 1;
  }

  return chosen.map((affix) => affix.id);
}

/**
 * Re-draws an item's quality and affixes, keeping what it is and how rare.
 *
 * The rarity is deliberately held. Re-rolling is a bounded number of attempts
 * at a better roll on an item that still has to be found; letting it move the
 * rarity would make it a way to buy a Legendary, which is the exact thing the
 * two-attempt cap exists to prevent.
 *
 * The condition is held too, for a duller reason: an item's wear is what the
 * player did to it, and a sink that quietly mended things would undercut the
 * one that charges for it.
 */
export function rerollItem(
  catalogue: Catalogue,
  definitionId: string,
  rarity: number,
  pool: readonly string[],
  rng: Rng,
): { quality: number; affixes: string[] } {
  const definition = catalogue.items.get(definitionId);
  if (definition === undefined) throw new Error(`no such item ${definitionId}`);

  const band = bandFor(catalogue, rarity);
  const quality = rng.derive('quality').range(band.qualityMin, band.qualityMax);
  return {
    quality: Math.min(1, Math.max(0, quality)),
    affixes: rollAffixes(catalogue, definition, rarity, pool, band, rng.derive('affixes')),
  };
}

/**
 * Rolls one item from a base.
 *
 * Nothing here takes a value from a caller that a client could have supplied.
 * The definition id comes from a loot table, the depth from the run row, and
 * the randomness from the run's own seed.
 */
export function rollItem(
  catalogue: Catalogue,
  definitionId: string,
  depth: number,
  pool: readonly string[],
  rng: Rng,
): RolledItem {
  const definition = catalogue.items.get(definitionId);
  if (definition === undefined) throw new Error(`no such item ${definitionId}`);

  // Something never worn - a trophy, a draught - has no rarity to speak of and no
  // affix to carry. The game's ItemFactory mints it the same way, and the two have
  // to agree about what a skull is.
  if (!definition.wearable) {
    const condition = rng
      .derive('condition')
      .range(definition.conditionRange[0], definition.conditionRange[1]);
    return {
      definition: definitionId,
      // How hard it is to come by, for a reagent, a trophy or a recipe book; Common for a
      // thing that does not say. Decision 0039.
      rarity: definition.fixedRarity >= 0 ? definition.fixedRarity : RARITY_COMMON,
      quality: 0.5,
      condition: Math.min(1, Math.max(0, condition)),
      affixes: [],
      charges: chargesWhenMade(definition),
    };
  }

  // One of a kind: whole, at its best and as it was made, whatever the roll. The game's
  // ItemFactory does the same; decision 0032.
  if (definition.unique) {
    return {
      definition: definitionId,
      rarity: RARITY_NAMED_UNIQUE,
      quality: 1,
      condition: 1,
      affixes: [],
      charges: chargesWhenMade(definition),
    };
  }

  return rollAtRarity(
    catalogue,
    definitionId,
    rollRarity(catalogue, depth, rng.derive('rarity')),
    pool,
    rng,
  );
}

/**
 * Rolls a piece of gear at a rarity already decided: its quality inside the band, its
 * condition, its affixes. How a floor's treasure is made, and every source roll once its
 * rarity is drawn.
 */
export function rollAtRarity(
  catalogue: Catalogue,
  definitionId: string,
  rarity: number,
  pool: readonly string[],
  rng: Rng,
): RolledItem {
  const definition = catalogue.items.get(definitionId);
  if (definition === undefined) throw new Error(`no such item ${definitionId}`);
  const band = bandFor(catalogue, rarity);

  const quality = rng.derive('quality').range(band.qualityMin, band.qualityMax);
  const condition = rng
    .derive('condition')
    .range(definition.conditionRange[0], definition.conditionRange[1]);
  const affixes = rollAffixes(catalogue, definition, rarity, pool, band, rng.derive('affixes'));

  return {
    definition: definitionId,
    rarity,
    quality: Math.min(1, Math.max(0, quality)),
    condition: Math.min(1, Math.max(0, condition)),
    affixes,
    charges: chargesWhenMade(definition),
  };
}

/**
 * Whether an item is placed only by a floor's treasure, never by a source's own roll: a named
 * unique, an organ or a relic. The game's `LootTable.is_treasure_only`. Decision 0042.
 */
export function isTreasureOnly(definition: ItemDefinition | undefined): boolean {
  return (
    definition !== undefined &&
    (definition.unique || definition.kind === 'organ' || definition.kind === 'relic')
  );
}

/**
 * Everything one loot source yields.
 *
 * Guaranteed entries first, then weighted picks. `nothingWeight` is what makes
 * an empty urn possible: a container that always pays is a container nobody has
 * to decide whether to open.
 */
export function rollLoot(
  catalogue: Catalogue,
  tableName: string,
  depth: number,
  rng: Rng,
): RolledItem[] {
  const table = catalogue.loot.get(tableName);
  if (table === undefined) throw new Error(`no such loot table ${tableName}`);

  const rolled: RolledItem[] = [];
  let index = 0;

  // A named unique, an organ or a relic is the floor's treasure to place, never a source's own
  // roll. The game leaves them out of its picks the same way. Decision 0042.
  const ordinary = table.entries.filter(
    (entry) => !isTreasureOnly(catalogue.items.get(entry.definition)),
  );
  for (const entry of ordinary) {
    if (!entry.guaranteed || entry.minDepth > depth) continue;
    const count = rng.derive(`guaranteed:${index}`).int(entry.countMin, entry.countMax);
    for (let made = 0; made < count; made += 1) {
      rolled.push(
        rollItem(
          catalogue,
          entry.definition,
          depth,
          table.affixPool,
          rng.derive(`item:${index}:${made}`),
        ),
      );
    }
    index += 1;
  }

  // A row for a deeper floor is left out altogether rather than weighted to nothing, so
  // the chance of nothing stays what the table says it is. The game does the same.
  const optional = ordinary.filter((entry) => !entry.guaranteed && entry.minDepth <= depth);
  const rolls = Math.max(
    0,
    rng.derive('rolls').int(table.rollsMin, table.rollsMax) +
      Math.floor(table.rollsPerDepth * Math.max(0, depth - 1)),
  );

  for (let roll = 0; roll < rolls; roll += 1) {
    const weights = [...optional.map((entry) => entry.weight), table.nothingWeight];
    const chosen = rng.derive(`pick:${roll}`).weightedIndex(weights);
    const entry = optional[chosen];
    if (entry === undefined) continue; // 'nothing' won, or there was nothing to win.

    const count = rng.derive(`count:${roll}`).int(entry.countMin, entry.countMax);
    for (let made = 0; made < count; made += 1) {
      rolled.push(
        rollItem(
          catalogue,
          entry.definition,
          depth,
          table.affixPool,
          rng.derive(`roll:${roll}:${made}`),
        ),
      );
    }
  }

  return rolled;
}

/**
 * The gold a loot source holds, by its table's chance and range, more on deeper floors. The
 * game's `LootTable.roll_gold`, rule for rule.
 */
export function rollGold(catalogue: Catalogue, tableName: string, depth: number, rng: Rng): number {
  const table = catalogue.loot.get(tableName);
  if (table === undefined || table.goldChance <= 0 || table.goldRange[1] <= 0) return 0;
  if (!rng.derive('chance').chance(table.goldChance)) return 0;
  const low = Math.max(0, Math.min(table.goldRange[0], table.goldRange[1]));
  const high = Math.max(table.goldRange[0], table.goldRange[1]);
  const base = rng.derive('amount').int(low, high);
  return Math.max(1, Math.round(base * (1 + table.goldPerDepth * Math.max(0, depth - 1))));
}

/** The gold one loose pile holds on floor `depth`. The game's `_gold_amount`, rule for rule. */
export function rollGoldPile(biome: Biome, depth: number, rng: Rng): number {
  const low = Math.max(1, Math.min(biome.goldPileRange[0], biome.goldPileRange[1]));
  const high = Math.max(low, Math.max(biome.goldPileRange[0], biome.goldPileRange[1]));
  const base = rng.int(low, high);
  return Math.max(1, Math.round(base * (1 + biome.goldPilePerDepth * Math.max(0, depth - 1))));
}

/**
 * The reagents a source gives up, by id and count: at most one kind, by the table's chance,
 * chosen among the reagents that say they turn up in this table at this depth. The game's
 * `LootRoller.reagents_for_source`. Decision 0039.
 */
export function rollReagents(
  catalogue: Catalogue,
  tableName: string,
  depth: number,
  rng: Rng,
): Map<string, number> {
  const found = new Map<string, number>();
  const table = catalogue.loot.get(tableName);
  if (table === undefined || table.reagentChance <= 0) return found;
  if (!rng.derive('chance').chance(table.reagentChance)) return found;
  const here = [...catalogue.items.values()].filter(
    (item) =>
      item.reagent !== undefined &&
      item.reagent.foundIn.includes(tableName) &&
      depth >= item.reagent.minDepth &&
      (item.reagent.maxDepth === 0 || depth <= item.reagent.maxDepth),
  );
  if (here.length === 0) return found;
  const chosen =
    here[rng.derive('which').weightedIndex(here.map((item) => item.reagent?.findWeight ?? 0))];
  if (chosen?.reagent === undefined) return found;
  const count = rng.derive('count').int(chosen.reagent.countMin, chosen.reagent.countMax);
  if (count > 0) found.set(chosen.id, count);
  return found;
}

/** A floor's treasure, found in one of its sources: an item, or a recipe's book or page. */
export type TreasureFind =
  | { readonly kind: 'item'; readonly item: RolledItem }
  | {
      readonly kind: 'library';
      readonly recipe: Recipe;
      readonly item: string;
      readonly isBook: boolean;
    };

/** The most of any one kind a floor holds, whatever its rate says: a guard against a typo. */
export const MOST_OF_A_KIND = 12;

/** How many turned up, when `mean` is expected: Poisson, by inversion. The game's own. */
export function poisson(mean: number, rng: Rng): number {
  if (!(mean > 0)) return 0;
  const roll = rng.float();
  let term = Math.exp(-mean);
  let total = term;
  let count = 0;
  while (roll > total && count < 100) {
    count += 1;
    term *= mean / count;
    total += term;
  }
  return count;
}

/**
 * What a floor at `depth` hides, given the loot table of each of its sources in order (null for
 * one that holds only gold): each find, by the index of the source it lies in.
 *
 * Decided for the whole floor rather than source by source, so a floor of two hundred urns
 * holds no more than a floor of twenty: each kind's count is drawn from its rate a floor, and
 * each find is hidden in a source by the source's treasure weight (its library chance, for a
 * book). The game's `TreasureTable.roll`, rule for rule. Decision 0042.
 */
export function rollTreasure(
  catalogue: Catalogue,
  depth: number,
  tables: readonly (string | null)[],
  rng: Rng,
): Map<number, TreasureFind[]> {
  const found = new Map<number, TreasureFind[]>();
  catalogue.treasure.forEach((kind, index) => {
    const stream = rng.derive(`kind:${index}`);
    const count = Math.min(
      MOST_OF_A_KIND,
      poisson(treasureRate(kind, depth), stream.derive('count')),
    );
    for (let find = 0; find < count; find += 1) {
      const one = stream.derive(`find:${find}`);
      const host = hostFor(catalogue, kind, depth, tables, one.derive('host'));
      if (host < 0) continue;
      const table = catalogue.loot.get(tables[host] ?? '');
      if (table === undefined) continue;
      const made = treasureItem(catalogue, kind, table, depth, one);
      if (made === null) continue;
      const list = found.get(host) ?? [];
      list.push(made);
      found.set(host, list);
    }
  });
  return found;
}

/** The rows a find of `kind` in a source drawing on `table` could be, at `depth`. */
export function treasureEntries(
  catalogue: Catalogue,
  kind: TreasureKind['kind'],
  table: LootTable,
  depth: number,
): LootEntry[] {
  return table.entries.filter((entry) => {
    if (entry.minDepth > depth) return false;
    const definition = catalogue.items.get(entry.definition);
    if (definition === undefined) return false;
    switch (kind) {
      case 'gear':
        return definition.wearable && !isTreasureOnly(definition);
      case 'unique':
        return definition.unique;
      case 'organ':
        return definition.kind === 'organ';
      case 'relic':
        return definition.kind === 'relic';
      case 'book':
        return false;
    }
  });
}

/** How likely a source drawing on `table` is to hold a find of `kind`, against the others. */
export function hostWeight(
  catalogue: Catalogue,
  kind: TreasureKind,
  table: LootTable | undefined,
  depth: number,
): number {
  if (table === undefined) return 0;
  if (kind.kind === 'book') return Math.max(0, table.libraryChance);
  if (treasureEntries(catalogue, kind.kind, table, depth).length === 0) return 0;
  return Math.max(0, table.treasureWeight);
}

function hostFor(
  catalogue: Catalogue,
  kind: TreasureKind,
  depth: number,
  tables: readonly (string | null)[],
  rng: Rng,
): number {
  const weights = tables.map((name) =>
    hostWeight(catalogue, kind, name === null ? undefined : catalogue.loot.get(name), depth),
  );
  return rng.weightedIndex(weights);
}

function treasureItem(
  catalogue: Catalogue,
  kind: TreasureKind,
  table: LootTable,
  depth: number,
  rng: Rng,
): TreasureFind | null {
  if (kind.kind === 'book') {
    const found = rollRecipeOfTier(catalogue, kind.tier, depth, rng.derive('recipe'));
    return found === null ? null : { kind: 'library', ...found };
  }
  const entries = treasureEntries(catalogue, kind.kind, table, depth);
  if (entries.length === 0) return null;
  const weights = entries.map((entry) => Math.max(0, entry.weight));
  const picked = weights.some((weight) => weight > 0)
    ? rng.derive('entry').weightedIndex(weights)
    : rng.derive('entry').int(0, entries.length - 1);
  const entry = entries[picked];
  if (entry === undefined) return null;
  const definition = catalogue.items.get(entry.definition);
  if (definition === undefined) return null;
  const item = definition.unique
    ? rollItem(catalogue, entry.definition, depth, table.affixPool, rng.derive('item'))
    : rollAtRarity(catalogue, entry.definition, kind.rarity, table.affixPool, rng.derive('item'));
  return { kind: 'item', item };
}

/**
 * A book or torn page of a `tier` recipe found at `depth`, or null when no recipe of that tier
 * is found there: the recipe by find weight, then the book or a page by the tier. The game's
 * `RecipeLibrary.roll_of_tier`. Whether a copy is left to mint is the supply's to say.
 */
export function rollRecipeOfTier(
  catalogue: Catalogue,
  tier: number,
  depth: number,
  rng: Rng,
): { recipe: Recipe; item: string; isBook: boolean } | null {
  const here = [...catalogue.crafting.recipes.values()].filter(
    (recipe) =>
      recipe.tier === tier &&
      depth >= recipe.minDepth &&
      (recipe.maxDepth === 0 || depth <= recipe.maxDepth),
  );
  const recipe = here[rng.derive('recipe').weightedIndex(here.map((entry) => entry.findWeight))];
  if (recipe === undefined) return null;
  const share = catalogue.crafting.rules.bookShare[recipe.tier] ?? 0;
  if (rng.derive('book').chance(share)) return { recipe, item: recipe.book, isBook: true };
  const page = rng.derive('page').int(1, recipe.pages.length);
  return { recipe, item: recipe.pages[page - 1] ?? recipe.book, isBook: false };
}

/**
 * What a recipe makes: its outcome, as many as it makes, each at a rarity its chances choose,
 * fresh from the crucible. The game's `Crafting.make`.
 */
export function rollCrafted(catalogue: Catalogue, recipe: Recipe, rng: Rng): RolledItem[] {
  const made: RolledItem[] = [];
  const definition = catalogue.items.get(recipe.outcome);
  if (definition === undefined) throw new Error(`no such item ${recipe.outcome}`);
  const pool = [...catalogue.affixes.keys()];
  for (let index = 0; index < recipe.outcomeCount; index += 1) {
    const stream = rng.derive(`item:${index}`);
    if (!recipe.rollsRarity) {
      made.push({
        ...rollItem(catalogue, recipe.outcome, recipe.minDepth, pool, stream),
        condition: 1,
      });
      continue;
    }
    const rarity = chooseRarity(recipe, stream.derive('rarity'));
    const band = bandFor(catalogue, rarity);
    const quality = stream.derive('quality').range(band.qualityMin, band.qualityMax);
    made.push({
      definition: recipe.outcome,
      rarity,
      quality: Math.min(1, Math.max(0, quality)),
      condition: 1,
      affixes: rollAffixes(catalogue, definition, rarity, pool, band, stream.derive('affixes')),
      charges: chargesWhenMade(definition),
    });
  }
  return made;
}

function chooseRarity(recipe: Recipe, rng: Rng): number {
  let roll = rng.float();
  for (const chance of recipe.rarityChances) {
    roll -= chance.share;
    if (roll <= 0) return chance.rarity;
  }
  return recipe.rarityChances[recipe.rarityChances.length - 1]?.rarity ?? RARITY_COMMON;
}
