/**
 * One simulated player: what they wear, hold, know and have reached. Decision 0041.
 *
 * Gear is kept as the best piece in each slot, by rarity, with the tier, quality and condition
 * that price it and the binding and policy that decide what a death takes. Everything below
 * Rare that is found and not worn is sold, as there is no marketplace yet to hold it for.
 */

import type { Catalogue } from '../content/catalogue.js';
import { sellPrice } from '../economy/gold.js';
import { performanceMultiplier } from '../economy/pricing.js';
import { feeOf } from '../crafting/craft.js';
import { LIGHT_SLOT, LootModel, RARITIES, SLOTS } from './loot_model.js';
import type { FastRng } from './prng.js';
import { DANGER, type Archetype, type Scenario } from './scenario.js';
import type { Purse } from './world.js';

export interface Gear {
  /** -1 for an empty slot: only the lantern's starts so. */
  rarity: number;
  tier: number;
  quality: number;
  condition: number;
  bound: boolean;
  insured: boolean;
  rerolls: number;
}

export const MILESTONES = [
  'rare',
  'epic',
  'legendary',
  'mythic',
  'rare_kit',
  'epic_kit',
  'book',
  'craft',
  'hard_contract',
  'gold_1k',
  'gold_10k',
  'gold_100k',
] as const;
export type Milestone = (typeof MILESTONES)[number];

/** A contract's progress in the period it was last moved in. */
export interface Progress {
  period: string;
  progress: number;
  done: boolean;
}

/** A finished hard contract whose tokens were refused for a cap, waiting to be collected. */
export interface Pending {
  readonly contract: string;
  readonly tokens: number;
  readonly lastDay: number;
}

/** What a recipe takes, by where each ingredient is kept. */
export interface Line {
  readonly reagent: boolean;
  readonly index: number;
  readonly quantity: number;
}

/** Prices and lookups every player shares, worked out once. */
export class Shop {
  /** By slot and tier: a piece of gear that stands for any of that slot and tier when sold. */
  private readonly standIn: string[][] = [];
  readonly trophyValue: Float64Array;
  readonly supplyResale: Float64Array;
  readonly supplyPrice: Float64Array;
  readonly lines: readonly (readonly Line[])[];
  readonly fees: Float64Array;
  readonly surgery: number;
  readonly lightUpgrade: number;
  readonly dyes: readonly { readonly price: number; readonly weight: number }[];
  /** Each slot's lantern-or-gear item for an outcome, or -1 for one that is not worn. */
  readonly outcomeSlot: Int32Array;
  readonly outcomeTier: Int32Array;
  /** Where an outcome that is not worn goes in the supplies, or -1. */
  readonly outcomeSupply: Int32Array;
  readonly draughts: readonly number[];
  readonly keys: number;
  readonly rope: number;
  readonly cures: readonly number[];

  constructor(
    readonly catalogue: Catalogue,
    readonly model: LootModel,
    scenario: Scenario,
  ) {
    for (let slot = 0; slot < SLOTS; slot += 1) {
      const pieces = [...catalogue.items.values()].filter(
        (item) =>
          item.wearable &&
          !item.unique &&
          item.slot === slot &&
          item.kind !== 'organ' &&
          item.kind !== 'relic',
      );
      const byTier: string[] = [];
      for (let tier = 0; tier <= 6; tier += 1) {
        const nearest = [...pieces].sort(
          (a, b) => Math.abs(a.tier - tier) - Math.abs(b.tier - tier) || (a.id < b.id ? -1 : 1),
        )[0];
        byTier.push(nearest?.id ?? '');
      }
      this.standIn.push(byTier);
    }
    this.trophyValue = Float64Array.from(model.trophies, (id) =>
      sellPrice(catalogue, id, catalogue.items.get(id)?.fixedRarity ?? 1, 1),
    );
    this.supplyResale = Float64Array.from(model.supplies, (id) => sellPrice(catalogue, id, 1, 1));
    this.supplyPrice = Float64Array.from(
      model.supplies,
      (id) => catalogue.store.find((offer) => offer.definition === id)?.price ?? 0,
    );
    this.lines = model.recipes.map((recipe) =>
      recipe.lines.map((line) => {
        const reagent = catalogue.items.get(line.ingredient)?.kind === 'reagent';
        return { reagent, index: model.index(line.ingredient), quantity: line.quantity };
      }),
    );
    this.fees = Float64Array.from(model.recipes, (recipe) =>
      Math.max(1, Math.round(feeOf(catalogue, recipe.lines) * scenario.craftFeeScale)),
    );
    const organs = [...catalogue.items.values()].filter((item) => item.kind === 'organ');
    this.surgery = Math.round(
      organs.reduce((sum, item) => sum + (item.surgeryCost ?? 0), 0) / Math.max(1, organs.length),
    );
    this.lightUpgrade = catalogue.items.get('pitch_torch')?.upgradeCost ?? 0;
    this.dyes = [...catalogue.premium.dyes.values()].map((dye) => ({
      price: dye.price,
      weight: 1 / Math.max(1, dye.price),
    }));
    this.outcomeSlot = Int32Array.from(model.recipes, (recipe) => {
      const item = catalogue.items.get(recipe.outcome);
      return item?.wearable === true ? item.slot : -1;
    });
    this.outcomeTier = Int32Array.from(
      model.recipes,
      (recipe) => catalogue.items.get(recipe.outcome)?.tier ?? 1,
    );
    this.outcomeSupply = Int32Array.from(model.recipes, (recipe) => model.index(recipe.outcome));
    const supply = (id: string): number => model.supplies.indexOf(id);
    this.draughts = [supply('greater_healing_draught'), supply('healing_draught')].filter(
      (i) => i >= 0,
    );
    this.keys = supply('skeleton_key');
    this.rope = supply('climbing_rope');
    this.cures = [supply('antidote'), supply('blessed_water')].filter((i) => i >= 0);
  }

  /** What the quartermaster pays for a worn piece of this slot, tier, rarity and condition. */
  sale(slot: number, tier: number, rarity: number, condition: number): number {
    const id = this.standIn[slot]?.[Math.min(Math.max(tier, 0), 6)] ?? '';
    return id === '' ? 0 : sellPrice(this.catalogue, id, Math.min(rarity, RARITIES - 1), condition);
  }

  /** The middle of a rarity's quality band. */
  quality(rarity: number): number {
    const band = this.catalogue.bands.find((entry) => entry.rarity === rarity);
    return band === undefined ? 0.5 : (band.qualityMin + band.qualityMax) / 2;
  }
}

/** What a piece of a rarity is worth in a fight, a Named Unique counting as between Mythic and
 *  Relic. */
export function power(rarity: number): number {
  return rarity < 0 ? -1 : rarity >= 9 ? 6.5 : rarity;
}

/** How much of a piece still works at this condition: the server's `performanceMultiplier`. */
export function working(condition: number): number {
  return performanceMultiplier(condition);
}

/** What a piece is worth in a fight as it is: its rarity's worth, discounted for wear. */
export function effective(piece: Gear): number {
  return piece.rarity < 0 ? -1 : power(piece.rarity) * working(piece.condition);
}

export class Player implements Purse {
  coin = 0;
  gold = 0;
  tokensToday = 0;
  tokensDay = -1;
  deposited = 0;
  tokensEarned = 0;
  goldEarned = 0;
  coinSpent = 0;
  runs = 0;
  deaths = 0;
  daysPlayed = 0;
  crafts = 0;
  skill: number;
  readonly skillCap: number;
  readonly gear: Gear[] = [];
  readonly satchel: Int32Array;
  readonly trophies: Int32Array;
  readonly supplies: Int32Array;
  /** One for a recipe whose book is in the stash. */
  readonly books: Uint8Array;
  /** Which of a recipe's pages are in the stash, one bit each. */
  readonly pages: Uint8Array;
  /** Trophies worth keeping for the recipes known: twice what each takes. */
  readonly trophyNeed: Int32Array;
  surplusFinds = 0;
  organs = 0;
  organInstalled = false;
  relicCharges = 0;
  lastWeekPlayed = '';
  readonly progress = new Map<string, Progress>();
  readonly pending: Pending[] = [];
  /** Days after joining each milestone was reached, or -1. */
  readonly reached: Int32Array;
  readonly reachedRuns: Int32Array;

  constructor(
    readonly id: number,
    readonly kind: Archetype,
    readonly joinDay: number,
    readonly leaveDay: number,
    readonly rng: FastRng,
    model: LootModel,
  ) {
    this.skill = kind.skill[0] + (kind.skill[1] - kind.skill[0]) * rng.next();
    this.skillCap = Math.min(1, this.skill + kind.skillGrowth);
    for (let slot = 0; slot < SLOTS; slot += 1) {
      // A common blade and torch to start, worn odds and ends elsewhere, and no lantern.
      const rarity = slot === LIGHT_SLOT ? -1 : slot <= 1 ? 1 : 0;
      this.gear.push(Player.basic(rarity));
    }
    this.satchel = new Int32Array(model.reagents.length);
    this.trophies = new Int32Array(model.trophies.length);
    this.supplies = new Int32Array(model.supplies.length);
    this.books = new Uint8Array(model.recipes.length);
    this.pages = new Uint8Array(model.recipes.length);
    this.trophyNeed = new Int32Array(model.trophies.length);
    this.reached = new Int32Array(MILESTONES.length).fill(-1);
    this.reachedRuns = new Int32Array(MILESTONES.length).fill(-1);
  }

  /** What a slot holds after a death took what was in it: the worn gear every floor drops. */
  static basic(rarity = 0): Gear {
    return {
      rarity,
      tier: 1,
      quality: 0.2,
      condition: 0.75,
      bound: false,
      insured: false,
      rerolls: 0,
    };
  }

  /** Mean rarity across the nine slots that decide a fight, discounted for wear. */
  gearScore(): number {
    let total = 0;
    for (let slot = 0; slot < LIGHT_SLOT; slot += 1)
      total += Math.max(0, effective(this.gear[slot] as Gear));
    return total / LIGHT_SLOT;
  }

  /** The floor this player can work at with an ordinary chance of dying. */
  comfort(): number {
    return (
      DANGER.comfortBase +
      DANGER.perGear * this.gearScore() +
      DANGER.perSkill * this.skill +
      ((this.gear[LIGHT_SLOT]?.rarity ?? -1) >= 0 ? DANGER.lantern : 0) +
      (this.organInstalled ? DANGER.organ : 0)
    );
  }

  knows(recipe: number): boolean {
    return (this.books[recipe] ?? 0) === 1 || (this.pages[recipe] ?? 0) !== 0;
  }

  pageCount(recipe: number): number {
    let bits = this.pages[recipe] ?? 0;
    let count = 0;
    while (bits !== 0) {
      count += bits & 1;
      bits >>= 1;
    }
    return count;
  }

  /** Marks a milestone reached today, the first time. */
  note(milestone: Milestone, day: number): void {
    const index = MILESTONES.indexOf(milestone);
    if ((this.reached[index] ?? -1) >= 0) return;
    this.reached[index] = day - this.joinDay;
    this.reachedRuns[index] = this.runs;
  }

  /** Notes the gear and gold milestones the player now stands at. */
  noteStanding(day: number): void {
    let best = 0;
    for (let slot = 0; slot < LIGHT_SLOT; slot += 1)
      best = Math.max(best, this.gear[slot]?.rarity ?? 0);
    if (best >= 3) this.note('rare', day);
    if (best >= 4) this.note('epic', day);
    if (best >= 5) this.note('legendary', day);
    if (best >= 6) this.note('mythic', day);
    let lowest = Number.POSITIVE_INFINITY;
    for (let slot = 0; slot < LIGHT_SLOT; slot += 1)
      lowest = Math.min(lowest, this.gear[slot]?.rarity ?? 0);
    if (lowest >= 3) this.note('rare_kit', day);
    if (lowest >= 4) this.note('epic_kit', day);
    if (this.gold >= 1_000) this.note('gold_1k', day);
    if (this.gold >= 10_000) this.note('gold_10k', day);
    if (this.gold >= 100_000) this.note('gold_100k', day);
  }

  /** Works out again which trophies are worth keeping, after learning a recipe. */
  relearn(shop: Shop): void {
    this.trophyNeed.fill(0);
    shop.lines.forEach((lines, recipe) => {
      if (!this.knows(recipe)) return;
      for (const line of lines) {
        if (!line.reagent && line.index >= 0) {
          this.trophyNeed[line.index] = Math.min(
            12,
            (this.trophyNeed[line.index] ?? 0) + line.quantity * 2,
          );
        }
      }
    });
  }
}
