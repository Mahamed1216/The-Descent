/**
 * The game's content, as the server sees it.
 *
 * Read once at boot from `shared/schemas/`, which `game/tools/export_schemas.gd`
 * writes from the Godot resources. The resources stay the single source of
 * truth; a test in the Godot suite fails if the export is stale, so the two
 * cannot drift.
 *
 * Validated on the way in rather than trusted. These files are checked into the
 * repository and are not player input, but a service that mints items from a
 * file should not discover halfway through a run that the file was missing a
 * field.
 */

import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

/** Shape this service understands. A file that says anything else is refused. */
export const SUPPORTED_SCHEMA_VERSION = 1;

const SCHEMA_DIR = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  '..',
  '..',
  '..',
  'shared',
  'schemas',
);

export interface ItemDefinition {
  readonly id: string;
  readonly displayName: string;
  readonly kind: string;
  readonly slot: number;
  readonly family: string;
  readonly setId: string;
  readonly tier: number;
  readonly gridSize: readonly [number, number];
  readonly weight: number;
  readonly conditionRange: readonly [number, number];
  /**
   * Whether it goes on a body at all. A trophy or a draught never does, and so
   * never rolls a rarity or an affix: it is always common and always plain.
   */
  readonly wearable: boolean;
  /** One of a kind: always whole, at its best, never with an affix. Decision 0032. */
  readonly unique: boolean;
  /** What a trophy sells for, in gold. */
  readonly value?: number;
  /** Present on lights and organs; the price of the action they allow. */
  readonly upgradeCost?: number;
  readonly upgradesTo?: string;
  readonly surgeryCost?: number;
  readonly removalCost?: number;
  readonly charges?: number;
  /** A relic that spends a charge to save a run's gear. Settlement turns on it. */
  readonly protectsGearOnDeath?: boolean;
  /**
   * How rare a thing never worn is: a reagent, a trophy, a recipe book. -1 when it does not
   * say, which is Common. Decision 0039.
   */
  readonly fixedRarity: number;
  /** For a reagent: where it turns up. */
  readonly reagent?: ReagentSource;
  /** For a recipe book or torn page: the recipe it holds, and which page. */
  readonly recipe?: string;
  readonly page?: number;
  /**
   * What a bow spends, and what a bundle of arrows is: the bundle's kind and the bow's alike, so
   * a bow spends only arrows its kind names. Decision 0070.
   */
  readonly ammo?: string;
  /** For a bundle of arrows: how many it holds whole, and the share of those loosed that fall
   *  whole to be picked up again. */
  readonly stack?: number;
  readonly recoverShare?: number;
}

/**
 * How many charges a new one of [definition] holds: a bundle of arrows its whole stack (its
 * `charges_remaining` is how many arrows it holds), a relic its uses, and anything else none (-1).
 * Every way an item is made asks this, so a bundle bought, found or given is never empty.
 */
export function chargesWhenMade(definition: ItemDefinition | undefined): number {
  if (definition === undefined) return -1;
  if (definition.kind === 'ammo') return Math.max(1, definition.stack ?? 1);
  return definition.charges ?? -1;
}

/** How much of a whole one an item is: a bundle of arrows holding [charges] its share of a full
 *  bundle, and anything else one. The game's `ItemValue.share_of_whole`, rule for rule. */
export function shareOfWhole(definition: ItemDefinition | undefined, charges: number): number {
  if (definition?.kind !== 'ammo') return 1;
  const stack = Math.max(1, definition.stack ?? 1);
  return Math.min(Math.max(charges / stack, 0), 1);
}

/** Where a reagent turns up: the loot tables, the floors, how likely, and how many. */
export interface ReagentSource {
  readonly foundIn: readonly string[];
  readonly findWeight: number;
  readonly minDepth: number;
  /** 0 for no deepest floor. */
  readonly maxDepth: number;
  readonly countMin: number;
  readonly countMax: number;
}

/** One line of a recipe. */
export interface RecipeLine {
  readonly ingredient: string;
  readonly quantity: number;
}

/** What the crucible can make and exactly what it takes. Decision 0039. */
export interface Recipe {
  readonly id: string;
  readonly title: string;
  readonly tier: number;
  readonly lines: readonly RecipeLine[];
  readonly outcome: string;
  readonly outcomeCount: number;
  readonly rollsRarity: boolean;
  readonly rarityChances: readonly { readonly rarity: number; readonly share: number }[];
  readonly minDepth: number;
  readonly maxDepth: number;
  readonly findWeight: number;
  /** The most copies of its book, and of each page, that will ever exist; 0 is no limit. */
  readonly bookCap: number;
  readonly pageCap: number;
  /** The most of what it makes that will ever be made; 0 is no limit. */
  readonly outcomeCap: number;
  readonly book: string;
  readonly pages: readonly string[];
}

/** The crucible's numbers. Every price a placeholder for E5. */
export interface CraftingRules {
  readonly feeBase: number;
  readonly feePerRarity: readonly number[];
  readonly chanceUnknown: number;
  readonly chancePerPage: number;
  readonly burnShare: number;
  readonly bookShare: readonly number[];
  readonly maxLines: number;
  readonly maxQuantity: number;
  readonly room: readonly [number, number];
  readonly pages: number;
}

/** A dye: cosmetic only. Decision 0040. */
export interface Dye {
  readonly id: string;
  readonly displayName: string;
  readonly rarity: number;
  readonly price: number;
}

/** The premium acts' numbers, exported from the game. Decision 0040. */
export interface Premium {
  readonly dyes: ReadonlyMap<string, Dye>;
  /** Binding costs this share of an item's whole value, and never less than the minimum. */
  readonly bindingValueFraction: number;
  readonly bindingMinimumCost: number;
  /** From this rarity up a repair is high-tier, in coin; below it a basic one, in gold. */
  readonly highTierRepairFrom: number;
}

export interface Crafting {
  readonly rules: CraftingRules;
  readonly recipes: ReadonlyMap<string, Recipe>;
  /** Each recipe by its mixture, as `mixtureKey` writes it. */
  readonly byMixture: ReadonlyMap<string, Recipe>;
}

/** A mixture as text, the same for the same ingredients in any order. */
export function mixtureKey(lines: readonly RecipeLine[]): string {
  return lines
    .map((line) => `${line.ingredient}=${line.quantity}`)
    .sort()
    .join(',');
}

export interface AffixDefinition {
  readonly id: string;
  readonly displayName: string;
  /** 0 stat, 1 drawback, 2 trait - matching `AffixDefinition.Kind`. */
  readonly kind: number;
  readonly group: string;
  readonly tags: readonly string[];
  readonly excludesTags: readonly string[];
  readonly allowedSlots: readonly number[];
  readonly allowedFamilies: readonly string[];
  readonly minRarity: number;
  readonly weight: number;
}

export interface RarityBand {
  readonly rarity: number;
  readonly affixMin: number;
  readonly affixMax: number;
  readonly statAffixCap: number;
  readonly requiresTrait: boolean;
  readonly qualityMin: number;
  readonly qualityMax: number;
  readonly lootWeight: number;
  readonly lootWeightPerDepth: number;
}

export interface LootEntry {
  readonly definition: string;
  readonly weight: number;
  readonly countMin: number;
  readonly countMax: number;
  readonly guaranteed: boolean;
  /** The shallowest floor the row drops on. Deeper floors hold better things. */
  readonly minDepth: number;
}

export interface LootTable {
  readonly entries: readonly LootEntry[];
  readonly nothingWeight: number;
  readonly rollsMin: number;
  readonly rollsMax: number;
  readonly rollsPerDepth: number;
  readonly affixPool: readonly string[];
  /** How likely a source drawing on it is to hold gold, and how much at the first floor. */
  readonly goldChance: number;
  readonly goldRange: readonly [number, number];
  /** How much more gold each floor deeper holds, as a share. */
  readonly goldPerDepth: number;
  /** How likely a source drawing on it is to give up a reagent, and a recipe book or page. */
  readonly reagentChance: number;
  /** How likely this kind of source is to hold a floor's books and pages, against the rest. */
  readonly libraryChance: number;
  /** How likely this kind of source is to hold a floor's other treasure, against the rest. */
  readonly treasureWeight: number;
}

/** A creature a biome's floors are peopled with. */
export interface BiomeCreature {
  readonly id: string;
  readonly lootTable: string;
  readonly weight: number;
  readonly packSize: number;
}

export interface Biome {
  readonly roomCount: number;
  readonly containerCount: number;
  readonly enemyCount: number;
  readonly lockedDoorCount: number;
  /** The first floor this biome is found on; it holds every floor below until the next. */
  readonly firstFloor: number;
  readonly creatures: readonly BiomeCreature[];
  /**
   * The most of each kind of container, by loot table, one of this biome's floors holds, and
   * the most of all of them together; the most bodies and gold piles. Found by generating
   * many floors, with headroom. A floor said to hold more is refused. Decision 0036.
   */
  readonly containerCaps: ReadonlyMap<string, number>;
  readonly containerTotalCap: number;
  readonly bodyCap: number;
  readonly goldPileCap: number;
  /**
   * How many of each kind of container, by loot table, a floor of this biome holds on average,
   * from the same generated floors. Read by the economy simulation, never by a claim. Decision
   * 0041.
   */
  readonly containerMeans: ReadonlyMap<string, number>;
  /** How many piles of gold a floor of this biome is built with. */
  readonly goldPileCount: number;
  readonly goldPileRange: readonly [number, number];
  readonly goldPilePerDepth: number;
}

export type TreasureKindName = 'gear' | 'unique' | 'organ' | 'relic' | 'book';

/**
 * One kind of thing a floor may hide, and how many a floor holds on average: `rate` at its
 * first floor and `ratePerDepth` more for each floor below. Decision 0042.
 */
export interface TreasureKind {
  readonly kind: TreasureKindName;
  /** The rarity gear, an organ or a relic is found at. */
  readonly rarity: number;
  /** The recipe tier of a book or page. */
  readonly tier: number;
  readonly rate: number;
  readonly ratePerDepth: number;
  readonly minDepth: number;
  /** Nought for every floor below as well. */
  readonly maxDepth: number;
}

/** How many of `kind` a floor at `depth` holds on average. */
export function treasureRate(kind: TreasureKind, depth: number): number {
  if (depth < kind.minDepth || (kind.maxDepth > 0 && depth > kind.maxDepth)) return 0;
  return Math.max(0, kind.rate + kind.ratePerDepth * (depth - kind.minDepth));
}

/** Something the quartermaster sells, and its price in gold. */
export interface StoreOffer {
  readonly definition: string;
  readonly price: number;
}

/**
 * A class a character can be made of: the body's numbers, which the instance server applies from
 * the game's own resources, and the kit this service mints into the stash once. Decision 0069.
 */
export interface CharacterClass {
  readonly id: string;
  readonly displayName: string;
  /** Whether a character can be made of it yet: the Ranger and the Mystic wait on 13b and 13c. */
  readonly playable: boolean;
  readonly health: number;
  readonly stamina: number;
  readonly mana: number;
  readonly moveMultiplier: number;
  readonly carryCapacity: number;
  /** The kit, by item id, in order. */
  readonly kit: readonly string[];
  /** The arrows the kit holds besides, by item id, and how many: as few bundles as hold them,
   *  each whole but the last. Null and nought for a class without a bow. Decision 0070. */
  readonly ammo: string | null;
  readonly ammoCount: number;
}

/**
 * What a look may be (decision 0072): how many choices each part has, the body's own (nought)
 * among them, and how many looks an account keeps by name, under how long a name.
 */
export interface LookRules {
  readonly parts: ReadonlyMap<string, number>;
  readonly mostSaved: number;
  readonly longestName: number;
}

/** The classes, and how worn and how good a kit piece is made. */
export interface Classes {
  readonly byId: ReadonlyMap<string, CharacterClass>;
  readonly kitCondition: number;
  readonly kitQuality: number;
  readonly looks: LookRules;
}

export interface Catalogue {
  readonly items: ReadonlyMap<string, ItemDefinition>;
  readonly affixes: ReadonlyMap<string, AffixDefinition>;
  readonly bands: readonly RarityBand[];
  readonly loot: ReadonlyMap<string, LootTable>;
  readonly biomes: ReadonlyMap<string, Biome>;
  readonly store: readonly StoreOffer[];
  readonly crafting: Crafting;
  readonly premium: Premium;
  /** What a floor hides, kind by kind. Decision 0042. */
  readonly treasure: readonly TreasureKind[];
  /** The classes a character is made of. Decision 0069. */
  readonly classes: Classes;
}

/**
 * The biome floor `depth` belongs to: the one starting deepest at or above it. The ladder the
 * game descends, read from each biome's first floor.
 */
export function biomeForDepth(catalogue: Catalogue, depth: number): [string, Biome] | null {
  let best: [string, Biome] | null = null;
  for (const [name, biome] of catalogue.biomes) {
    if (biome.firstFloor > depth) continue;
    if (best === null || biome.firstFloor > best[1].firstFloor) best = [name, biome];
  }
  return best;
}

type Json = Record<string, unknown>;

async function readSchema(name: string): Promise<Json> {
  let text: string;
  try {
    text = await readFile(join(SCHEMA_DIR, name), 'utf8');
  } catch (error) {
    throw new Error(
      `Could not read shared/schemas/${name}. ` +
        'Run game/tools/export_schemas.gd to produce it. ' +
        `Original error: ${String(error)}`,
    );
  }

  const parsed = JSON.parse(text) as Json;
  const version = parsed['schema_version'];
  if (version !== SUPPORTED_SCHEMA_VERSION) {
    // Refused rather than read anyway. A file whose shape changed is one this
    // code would misread, and misreading content that decides what a player
    // owns is worse than not starting.
    throw new Error(
      `shared/schemas/${name} is schema version ${String(version)}, ` +
        `and this service understands ${SUPPORTED_SCHEMA_VERSION}.`,
    );
  }
  return parsed;
}

function requireArray(document: Json, key: string, name: string): unknown[] {
  const value = document[key];
  if (!Array.isArray(value)) throw new Error(`shared/schemas/${name} has no ${key} array`);
  return value;
}

function requireObject(document: Json, key: string, name: string): Json {
  const value = document[key];
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new Error(`shared/schemas/${name} has no ${key} object`);
  }
  return value as Json;
}

function pair(value: unknown, fallback: [number, number]): [number, number] {
  if (!Array.isArray(value) || value.length < 2) return fallback;
  return [Number(value[0]), Number(value[1])];
}

function toItem(row: Json): ItemDefinition {
  const grid = row['grid_size'] as [number, number];
  const condition = row['condition_range'] as [number, number];
  const item: ItemDefinition = {
    id: String(row['id']),
    displayName: String(row['display_name']),
    kind: String(row['kind']),
    slot: Number(row['slot']),
    family: String(row['family']),
    setId: String(row['set_id']),
    tier: Number(row['tier']),
    gridSize: [grid[0], grid[1]],
    weight: Number(row['weight']),
    conditionRange: [condition[0], condition[1]],
    // Absent from files written before never-worn items existed, when everything
    // was worn.
    wearable: row['wearable'] !== false,
    unique: row['unique'] === true,
    ...(row['value'] !== undefined ? { value: Number(row['value']) } : {}),
    ...(row['upgrade_cost'] !== undefined ? { upgradeCost: Number(row['upgrade_cost']) } : {}),
    ...(row['upgrades_to'] !== undefined ? { upgradesTo: String(row['upgrades_to']) } : {}),
    ...(row['surgery_cost'] !== undefined ? { surgeryCost: Number(row['surgery_cost']) } : {}),
    ...(row['removal_cost'] !== undefined ? { removalCost: Number(row['removal_cost']) } : {}),
    ...(row['charges'] !== undefined ? { charges: Number(row['charges']) } : {}),
    ...(row['protects_gear_on_death'] !== undefined
      ? { protectsGearOnDeath: row['protects_gear_on_death'] === true }
      : {}),
    ...(row['ammo'] !== undefined ? { ammo: String(row['ammo']) } : {}),
    ...(row['stack'] !== undefined ? { stack: Number(row['stack']) } : {}),
    ...(row['recover_share'] !== undefined ? { recoverShare: Number(row['recover_share']) } : {}),
    fixedRarity: Number(row['fixed_rarity'] ?? -1),
    ...(row['kind'] === 'reagent'
      ? {
          reagent: {
            foundIn: (row['found_in'] as string[]) ?? [],
            findWeight: Number(row['find_weight']),
            minDepth: Number(row['min_depth'] ?? 1),
            maxDepth: Number(row['max_depth'] ?? 0),
            countMin: Number(row['count_min'] ?? 1),
            countMax: Number(row['count_max'] ?? 1),
          },
        }
      : {}),
    ...(row['recipe'] !== undefined ? { recipe: String(row['recipe']) } : {}),
    ...(row['page'] !== undefined ? { page: Number(row['page']) } : {}),
  };
  if (item.id === '' || item.id === 'undefined') throw new Error('an item has no id');
  return item;
}

function toAffix(row: Json): AffixDefinition {
  return {
    id: String(row['id']),
    displayName: String(row['display_name']),
    kind: Number(row['kind']),
    group: String(row['group']),
    tags: (row['tags'] as string[]) ?? [],
    excludesTags: (row['excludes_tags'] as string[]) ?? [],
    allowedSlots: (row['allowed_slots'] as number[]) ?? [],
    allowedFamilies: (row['allowed_families'] as string[]) ?? [],
    minRarity: Number(row['min_rarity']),
    weight: Number(row['weight']),
  };
}

/** Reads every schema and checks they agree with each other. */
export async function loadCatalogue(): Promise<Catalogue> {
  const itemsDoc = await readSchema('items.json');
  const rarityDoc = await readSchema('rarity.json');
  const lootDoc = await readSchema('loot.json');
  const floorsDoc = await readSchema('floors.json');
  const storeDoc = await readSchema('store.json');
  const craftingDoc = await readSchema('crafting.json');
  const premiumDoc = await readSchema('premium.json');
  const treasureDoc = await readSchema('treasure.json');
  const classesDoc = await readSchema('classes.json');

  const items = new Map<string, ItemDefinition>();
  for (const row of requireArray(itemsDoc, 'definitions', 'items.json')) {
    const item = toItem(row as Json);
    if (items.has(item.id)) throw new Error(`two items share the id ${item.id}`);
    items.set(item.id, item);
  }

  const affixes = new Map<string, AffixDefinition>();
  for (const row of requireArray(itemsDoc, 'affixes', 'items.json')) {
    const affix = toAffix(row as Json);
    if (affixes.has(affix.id)) throw new Error(`two affixes share the id ${affix.id}`);
    affixes.set(affix.id, affix);
  }

  const bands: RarityBand[] = [];
  for (const row of requireArray(rarityDoc, 'bands', 'rarity.json')) {
    const band = row as Json;
    bands.push({
      rarity: Number(band['rarity']),
      affixMin: Number(band['affix_min']),
      affixMax: Number(band['affix_max']),
      statAffixCap: Number(band['stat_affix_cap']),
      requiresTrait: Boolean(band['requires_trait']),
      qualityMin: Number(band['quality_min']),
      qualityMax: Number(band['quality_max']),
      lootWeight: Number(band['loot_weight']),
      lootWeightPerDepth: Number(band['loot_weight_per_depth']),
    });
  }
  if (bands.length === 0) throw new Error('rarity.json has no bands');

  const loot = new Map<string, LootTable>();
  const tables = requireObject(lootDoc, 'tables', 'loot.json');
  for (const [name, raw] of Object.entries(tables)) {
    const table = raw as Json;
    const entries: LootEntry[] = [];
    for (const row of (table['entries'] as Json[]) ?? []) {
      const id = String(row['definition']);
      // Checked here because a loot table naming an item that does not exist
      // is a container the server could not fill, and finding that out mid-run
      // is finding it out too late.
      if (!items.has(id)) throw new Error(`loot table ${name} drops unknown item ${id}`);
      entries.push({
        definition: id,
        weight: Number(row['weight']),
        countMin: Number(row['count_min']),
        countMax: Number(row['count_max']),
        guaranteed: Boolean(row['guaranteed']),
        // Content exported before rows had a floor drops from the first.
        minDepth: Number(row['min_depth'] ?? 1),
      });
    }
    for (const id of (table['affix_pool'] as string[]) ?? []) {
      if (!affixes.has(id)) throw new Error(`loot table ${name} names unknown affix ${id}`);
    }
    loot.set(name, {
      entries,
      nothingWeight: Number(table['nothing_weight']),
      rollsMin: Number(table['rolls_min']),
      rollsMax: Number(table['rolls_max']),
      rollsPerDepth: Number(table['rolls_per_depth']),
      affixPool: (table['affix_pool'] as string[]) ?? [],
      goldChance: Number(table['gold_chance'] ?? 0),
      goldRange: pair(table['gold_range'], [0, 0]),
      goldPerDepth: Number(table['gold_per_depth'] ?? 0),
      reagentChance: Number(table['reagent_chance'] ?? 0),
      libraryChance: Number(table['library_chance'] ?? 0),
      treasureWeight: Number(table['treasure_weight'] ?? 1),
    });
  }

  const biomes = new Map<string, Biome>();
  for (const [name, raw] of Object.entries(requireObject(floorsDoc, 'biomes', 'floors.json'))) {
    const biome = raw as Json;
    const creatures: BiomeCreature[] = ((biome['creatures'] as Json[]) ?? []).map((row) => ({
      id: String(row['id']),
      lootTable: String(row['loot_table']),
      weight: Number(row['weight']),
      packSize: Math.max(1, Number(row['pack_size'] ?? 1)),
    }));
    for (const creature of creatures) {
      if (!loot.has(creature.lootTable)) {
        throw new Error(`biome ${name} names unknown loot table ${creature.lootTable}`);
      }
    }
    const caps = new Map<string, number>();
    for (const [table, cap] of Object.entries((biome['container_caps'] as Json) ?? {})) {
      if (!loot.has(table)) throw new Error(`biome ${name} caps unknown loot table ${table}`);
      caps.set(table, Number(cap));
    }
    const means = new Map<string, number>();
    for (const [table, mean] of Object.entries((biome['container_means'] as Json) ?? {})) {
      if (!loot.has(table)) throw new Error(`biome ${name} averages unknown loot table ${table}`);
      means.set(table, Number(mean));
    }
    biomes.set(name, {
      roomCount: Number(biome['room_count']),
      containerCount: Number(biome['container_count']),
      enemyCount: Number(biome['enemy_count']),
      lockedDoorCount: Number(biome['locked_door_count']),
      firstFloor: Number(biome['first_floor'] ?? 1),
      creatures,
      containerCaps: caps,
      containerTotalCap: Number(biome['container_total_cap'] ?? 0),
      bodyCap: Number(biome['body_cap'] ?? 0),
      goldPileCap: Number(biome['gold_pile_cap'] ?? 0),
      containerMeans: means,
      goldPileCount: Number(biome['gold_pile_count'] ?? 0),
      goldPileRange: pair(biome['gold_pile_range'], [1, 1]),
      goldPilePerDepth: Number(biome['gold_pile_per_depth'] ?? 0),
    });
  }
  if (biomes.size === 0) throw new Error('floors.json has no biomes');

  const store: StoreOffer[] = [];
  for (const row of requireArray(storeDoc, 'offers', 'store.json')) {
    const offer = row as Json;
    const definition = String(offer['definition']);
    if (!items.has(definition)) throw new Error(`the store sells unknown item ${definition}`);
    store.push({ definition, price: Number(offer['price']) });
  }

  const crafting = readCrafting(craftingDoc, items);
  const premium = readPremium(premiumDoc);
  const treasure = readTreasure(treasureDoc);
  const classes = readClasses(classesDoc, items);

  return { items, affixes, bands, loot, biomes, store, crafting, premium, treasure, classes };
}

/** The classes. A kit naming an item the catalogue lacks stops the service starting. */
function readClasses(document: Json, items: ReadonlyMap<string, ItemDefinition>): Classes {
  const byId = new Map<string, CharacterClass>();
  for (const raw of requireArray(document, 'classes', 'classes.json')) {
    const row = raw as Json;
    const id = String(row['id']);
    if (!/^[a-z][a-z0-9_]{0,31}$/.test(id)) throw new Error(`classes.json has a class id ${id}`);
    if (byId.has(id)) throw new Error(`two classes share the id ${id}`);
    const kit = (Array.isArray(row['kit']) ? row['kit'] : []).map(String);
    for (const item of kit) {
      if (!items.has(item)) throw new Error(`the ${id} kit has unknown item ${item}`);
    }
    const playable = row['playable'] === true;
    if (playable && kit.length === 0) throw new Error(`the playable class ${id} has no kit`);
    const ammo = typeof row['ammo'] === 'string' && row['ammo'] !== '' ? row['ammo'] : null;
    const ammoCount = Number(row['ammo_count'] ?? 0);
    if (ammo !== null && items.get(ammo)?.kind !== 'ammo') {
      throw new Error(`the ${id} kit's arrows are ${ammo}, which is not ammunition`);
    }
    if ((ammo === null) !== !(ammoCount > 0) || !Number.isInteger(ammoCount)) {
      throw new Error(`the ${id} kit's arrows need both a kind and a whole count`);
    }
    byId.set(id, {
      id,
      displayName: String(row['display_name']),
      playable,
      health: Number(row['health']),
      stamina: Number(row['stamina']),
      mana: Number(row['mana']),
      moveMultiplier: Number(row['move_multiplier']),
      carryCapacity: Number(row['carry_capacity']),
      kit,
      ammo,
      ammoCount,
    });
  }
  const kitCondition = Number(document['kit_condition']);
  const kitQuality = Number(document['kit_quality']);
  if (!(kitCondition > 0 && kitCondition <= 1) || !(kitQuality >= 0 && kitQuality <= 1)) {
    throw new Error('classes.json kit condition and quality are from 0 to 1');
  }
  return { byId, kitCondition, kitQuality, looks: readLookRules(document['looks']) };
}

/** The parts a look colours, as the game keeps them (`CharacterLook.PARTS`). */
const LOOK_PARTS: readonly string[] = ['cloth', 'leather', 'metal', 'skin'];

/** What a look may be. Parts other than the game's, or a name longer than the table holds, stop
 *  the service starting. */
function readLookRules(raw: unknown): LookRules {
  const document = (raw ?? {}) as Json;
  const partsDoc = (document['parts'] ?? {}) as Json;
  const parts = new Map<string, number>();
  for (const [part, count] of Object.entries(partsDoc)) {
    if (!LOOK_PARTS.includes(part)) throw new Error(`classes.json looks have a part ${part}`);
    if (!Number.isInteger(count) || (count as number) < 1) {
      throw new Error(`classes.json look part ${part} has no whole count of choices`);
    }
    parts.set(part, count as number);
  }
  if (parts.size !== LOOK_PARTS.length) throw new Error('classes.json looks lack a part');
  const mostSaved = Number(document['most_saved']);
  const longestName = Number(document['longest_name']);
  if (!Number.isInteger(mostSaved) || mostSaved < 1) {
    throw new Error('classes.json looks keep no whole number of saved looks');
  }
  // The table refuses a name longer than 24 (migration 0028).
  if (!Number.isInteger(longestName) || longestName < 1 || longestName > 24) {
    throw new Error('classes.json look names are from 1 to 24 long');
  }
  return { parts, mostSaved, longestName };
}

const TREASURE_KINDS: readonly TreasureKindName[] = ['gear', 'unique', 'organ', 'relic', 'book'];

/** What a floor hides. A kind the service does not know stops it starting. */
function readTreasure(document: Json): TreasureKind[] {
  return requireArray(document, 'kinds', 'treasure.json').map((raw) => {
    const row = raw as Json;
    const kind = String(row['kind']) as TreasureKindName;
    if (!TREASURE_KINDS.includes(kind)) throw new Error(`treasure.json has a kind ${kind}`);
    const rate = Number(row['rate']);
    const ratePerDepth = Number(row['rate_per_depth'] ?? 0);
    if (!(rate >= 0) || !(ratePerDepth >= 0)) throw new Error('a treasure rate is never negative');
    return {
      kind,
      rarity: Number(row['rarity'] ?? 0),
      tier: Number(row['tier'] ?? 1),
      rate,
      ratePerDepth,
      minDepth: Number(row['min_depth'] ?? 1),
      maxDepth: Number(row['max_depth'] ?? 0),
    };
  });
}

/** The dyes, what binding costs and where the high-tier repair begins. */
function readPremium(document: Json): Premium {
  const dyes = new Map<string, Dye>();
  for (const row of requireArray(document, 'dyes', 'premium.json')) {
    const dye = row as Json;
    const id = String(dye['id']);
    if (dyes.has(id)) throw new Error(`two dyes share the id ${id}`);
    dyes.set(id, {
      id,
      displayName: String(dye['display_name']),
      rarity: Number(dye['rarity']),
      price: Number(dye['price']),
    });
  }
  const binding = requireObject(document, 'binding', 'premium.json');
  const repair = requireObject(document, 'repair', 'premium.json');
  return {
    dyes,
    bindingValueFraction: Number(binding['value_fraction']),
    bindingMinimumCost: Number(binding['minimum_cost']),
    highTierRepairFrom: Number(repair['high_tier_from']),
  };
}

/** The crucible's rules and recipes, checked against the items they name. */
function readCrafting(document: Json, items: ReadonlyMap<string, ItemDefinition>): Crafting {
  const raw = requireObject(document, 'rules', 'crafting.json');
  const rules: CraftingRules = {
    feeBase: Number(raw['fee_base']),
    feePerRarity: (raw['fee_per_rarity'] as number[]).map(Number),
    chanceUnknown: Number(raw['chance_unknown']),
    chancePerPage: Number(raw['chance_per_page']),
    burnShare: Number(raw['burn_share']),
    bookShare: (raw['book_share'] as number[]).map(Number),
    maxLines: Number(raw['max_lines']),
    maxQuantity: Number(raw['max_quantity']),
    room: pair(raw['room'], [2, 3]),
    pages: Number(raw['pages'] ?? 3),
  };
  if (rules.burnShare < 0 || rules.burnShare > 1) throw new Error('crafting burn_share is a share');
  const recipes = new Map<string, Recipe>();
  const byMixture = new Map<string, Recipe>();
  for (const row of requireArray(document, 'recipes', 'crafting.json')) {
    const recipe = toRecipe(row as Json);
    for (const line of recipe.lines) {
      const kind = items.get(line.ingredient)?.kind;
      if (kind !== 'reagent' && kind !== 'trophy') {
        throw new Error(
          `recipe ${recipe.id} takes ${line.ingredient}, which the crucible will not`,
        );
      }
    }
    for (const id of [recipe.outcome, recipe.book, ...recipe.pages]) {
      if (!items.has(id)) throw new Error(`recipe ${recipe.id} names unknown item ${id}`);
    }
    const key = mixtureKey(recipe.lines);
    if (byMixture.has(key)) throw new Error(`two recipes take the mixture ${key}`);
    recipes.set(recipe.id, recipe);
    byMixture.set(key, recipe);
  }
  return { rules, recipes, byMixture };
}

function toRecipe(row: Json): Recipe {
  return {
    id: String(row['id']),
    title: String(row['title']),
    tier: Number(row['tier']),
    lines: ((row['lines'] as Json[]) ?? []).map((line) => ({
      ingredient: String(line['ingredient']),
      quantity: Number(line['quantity']),
    })),
    outcome: String(row['outcome']),
    outcomeCount: Number(row['outcome_count'] ?? 1),
    rollsRarity: row['rolls_rarity'] === true,
    rarityChances: ((row['rarity_chances'] as Json[]) ?? []).map((chance) => ({
      rarity: Number(chance['rarity']),
      share: Number(chance['share']),
    })),
    minDepth: Number(row['min_depth'] ?? 1),
    maxDepth: Number(row['max_depth'] ?? 0),
    findWeight: Number(row['find_weight'] ?? 1),
    bookCap: Number(row['book_cap'] ?? 0),
    pageCap: Number(row['page_cap'] ?? 0),
    outcomeCap: Number(row['outcome_cap'] ?? 0),
    book: String(row['book']),
    pages: ((row['pages'] as string[]) ?? []).map(String),
  };
}
