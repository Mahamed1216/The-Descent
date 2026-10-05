/**
 * What every simulated player shares: the treasury, the fire, the library's capped supply, the
 * contract boards and their daily caps, and the record of it all. Decision 0041.
 *
 * Coin here is whole tokens, as every price on the server is. Moving it follows the server's
 * rules: a sink takes the price from the player, burns its share and sends the rest to the
 * treasury; a hard contract pays from the treasury, inside the per-account and total caps.
 */

import type { Catalogue } from '../content/catalogue.js';
import { boardFor, dayOf, endOfPeriod, weekOf } from '../contracts/board.js';
import type { Contract, ContractBook, Goal } from '../contracts/book.js';
import { LootModel, RARITIES } from './loot_model.js';
import type { Scenario } from './scenario.js';

export const DAY_MS = 24 * 60 * 60 * 1000;

export const COIN_SINKS = [
  'repair',
  'insure',
  'bind',
  'dye',
  'light_upgrade',
  'organ_surgery',
  'reroll',
  'craft',
  'experiment',
] as const;
export type CoinSink = (typeof COIN_SINKS)[number];

export const GOLD_SOURCES = ['drops', 'piles', 'sales', 'contracts'] as const;
export type GoldSource = (typeof GOLD_SOURCES)[number];

export const GOLD_SINKS = ['store', 'repair'] as const;
export type GoldSink = (typeof GOLD_SINKS)[number];

/** Why a hard contract's tokens were not paid when it was collected. */
export const REFUSALS = ['unfunded', 'treasury_cap', 'account_cap', 'treasury_empty'] as const;
export type Refusal = (typeof REFUSALS)[number];

/** The days whose holdings the report shows in full. */
export const SNAPSHOT_DAYS = [30, 90, 179] as const;

/** Whoever holds coin and gold: the part of a player the world moves money for. */
export interface Purse {
  coin: number;
  gold: number;
  goldEarned: number;
  tokensToday: number;
  tokensDay: number;
}

/** How a contract fared across every player it was offered to. */
export interface ContractRecord {
  /** Player-periods in which the contract was on the board and the player played. */
  offered: number;
  completed: number;
  /** Tokens or gold actually paid. */
  paid: number;
}

const series = (days: number): Float64Array => new Float64Array(days);

function record<K extends string>(keys: readonly K[], days: number): Record<K, Float64Array> {
  return Object.fromEntries(keys.map((key) => [key, series(days)])) as Record<K, Float64Array>;
}

/** Everything counted, day by day. */
export class Metrics {
  readonly population: Float64Array;
  readonly active: Float64Array;
  readonly runs: Float64Array;
  readonly deaths: Float64Array;
  readonly extractions: Float64Array;
  readonly ropeSaves: Float64Array;
  readonly depthReached: Float64Array;
  readonly goldIn: Record<GoldSource, Float64Array>;
  readonly goldOut: Record<GoldSink, Float64Array>;
  readonly goldHeld: Float64Array;
  readonly deposited: Float64Array;
  readonly burnt: Record<CoinSink, Float64Array>;
  readonly toTreasury: Record<CoinSink, Float64Array>;
  readonly contractPaid: Float64Array;
  readonly contractEarned: Float64Array;
  readonly refused: Record<Refusal, Float64Array>;
  readonly treasury: Float64Array;
  readonly coinHeld: Float64Array;
  readonly craftAttempts: Float64Array;
  readonly craftSuccesses: Float64Array;
  /** By recipe tier, over the whole run. */
  readonly craftsByTier = new Float64Array(RARITIES);
  readonly craftFeesByTier = new Float64Array(RARITIES);
  readonly booksByTier = new Float64Array(RARITIES);
  readonly pagesByTier = new Float64Array(RARITIES);
  /** Library finds that came to nothing, their supply being spent. */
  readonly findsRefused = new Float64Array(RARITIES);
  readonly outcomesRefused = new Float64Array(RARITIES);
  readonly contracts = new Map<string, ContractRecord>();

  constructor(readonly days: number) {
    this.population = series(days);
    this.active = series(days);
    this.runs = series(days);
    this.deaths = series(days);
    this.extractions = series(days);
    this.ropeSaves = series(days);
    this.depthReached = series(days);
    this.goldIn = record(GOLD_SOURCES, days);
    this.goldOut = record(GOLD_SINKS, days);
    this.goldHeld = series(days);
    this.deposited = series(days);
    this.burnt = record(COIN_SINKS, days);
    this.toTreasury = record(COIN_SINKS, days);
    this.contractPaid = series(days);
    this.contractEarned = series(days);
    this.refused = record(REFUSALS, days);
    this.treasury = series(days);
    this.coinHeld = series(days);
    this.craftAttempts = series(days);
    this.craftSuccesses = series(days);
  }

  contract(id: string): ContractRecord {
    let found = this.contracts.get(id);
    if (found === undefined) {
      found = { offered: 0, completed: 0, paid: 0 };
      this.contracts.set(id, found);
    }
    return found;
  }
}

/** A library find as the supply allowed it: the book, a page, or nothing. */
export interface Minted {
  readonly recipe: number;
  /** Nought for the book. */
  readonly page: number;
}

export class World {
  readonly metrics: Metrics;
  treasury: number;
  day = 0;
  dailyPeriod = '';
  weeklyPeriod = '';
  dailyBoard: Contract[] = [];
  weeklyBoard: Contract[] = [];
  /** Whether hard contracts can pay at all. */
  readonly funded: boolean;
  /** How deep a run has to go to have a chance at each contract. */
  readonly depthFor = new Map<string, number>();
  /** The rarest creature of each biome, which the model kills less often. */
  readonly elites: ReadonlySet<string>;
  /** The least rarity any contract counts finds from. */
  readonly findsFrom: number;

  private paidToday = 0;
  private readonly start: number;
  private readonly booksMinted: Int32Array;
  private readonly pagesMinted: Int32Array[];
  private readonly outcomesMade: Int32Array;
  /** The day each recipe's books, and then every one of its pages, ran out; -1 while not. */
  private readonly bookCapDay: Int32Array;
  private readonly pageCapDay: Int32Array;

  constructor(
    readonly scenario: Scenario,
    readonly catalogue: Catalogue,
    readonly model: LootModel,
    readonly book: ContractBook,
  ) {
    this.metrics = new Metrics(scenario.days);
    this.treasury = scenario.treasuryStart;
    this.funded = scenario.contractTotalCap !== null;
    this.start = Date.parse(`${scenario.start}T12:00:00.000Z`);
    this.booksMinted = new Int32Array(model.recipes.length);
    this.pagesMinted = model.recipes.map((recipe) => new Int32Array(recipe.pages.length + 1));
    this.outcomesMade = new Int32Array(model.recipes.length);
    this.bookCapDay = new Int32Array(model.recipes.length).fill(-1);
    this.pageCapDay = new Int32Array(model.recipes.length).fill(-1);
    const elites = new Set<string>();
    for (const biome of catalogue.biomes.values()) {
      const rarest = [...biome.creatures].sort((a, b) => a.weight - b.weight)[0];
      if (rarest !== undefined) elites.add(rarest.id);
    }
    this.elites = elites;
    let findsFrom = RARITIES;
    for (const contract of book.contracts.values()) {
      this.depthFor.set(contract.id, this.depthNeeded(contract.goal));
      if (contract.goal.kind === 'find') findsFrom = Math.min(findsFrom, contract.goal.rarity);
    }
    this.findsFrom = findsFrom;
  }

  /** Turns the world over to `day`: its date, its boards, and a fresh daily cap. */
  startDay(day: number): void {
    this.day = day;
    const now = this.dateOf(day);
    const daily = dayOf(now);
    const weekly = weekOf(now);
    if (daily !== this.dailyPeriod) {
      this.dailyPeriod = daily;
      this.dailyBoard = boardFor(this.book, 'daily', daily);
    }
    if (weekly !== this.weeklyPeriod) {
      this.weeklyPeriod = weekly;
      this.weeklyBoard = boardFor(this.book, 'weekly', weekly);
    }
    this.paidToday = 0;
  }

  dateOf(day: number): Date {
    return new Date(this.start + day * DAY_MS);
  }

  /** The last simulated day a contract finished in `period` can still be collected. */
  lastDayToCollect(period: string): number {
    const end = endOfPeriod(period);
    if (end === null) return this.day;
    return Math.floor((end.getTime() - this.start) / DAY_MS) + this.book.graceDays;
  }

  /**
   * Takes `tokens` from a player for a sink, burning its share and sending the rest to the
   * treasury. False, and nothing moved, when the player has too little.
   */
  charge(purse: Purse, tokens: number, sink: CoinSink): boolean {
    if (!(tokens > 0) || purse.coin < tokens) return false;
    purse.coin -= tokens;
    const share =
      sink === 'craft' || sink === 'experiment'
        ? this.scenario.craftBurnShare
        : this.scenario.sinkBurnShare;
    const burnt = tokens * share;
    this.treasury += tokens - burnt;
    this.add(this.metrics.burnt[sink], burnt);
    this.add(this.metrics.toTreasury[sink], tokens - burnt);
    return true;
  }

  /**
   * Credits gold, as the server's `changeGold` does, under the scenario's retune for where it
   * came from: floor gold by `goldScale`, the quartermaster's prices by `saleScale`. Answers
   * the gold credited.
   */
  earnGold(purse: Purse, amount: number, source: GoldSource): number {
    const scale =
      source === 'sales'
        ? this.scenario.saleScale
        : source === 'contracts'
          ? 1
          : this.scenario.goldScale;
    const gold = Math.round(amount * scale);
    if (gold <= 0) return 0;
    purse.gold += gold;
    purse.goldEarned += gold;
    this.add(this.metrics.goldIn[source], gold);
    return gold;
  }

  /** Pays a hard contract's tokens from the treasury, inside the caps, or says why not. */
  payToken(purse: Purse, tokens: number): Refusal | null {
    const total = this.scenario.contractTotalCap;
    if (total === null) return 'unfunded';
    if (this.paidToday + tokens > total) return 'treasury_cap';
    if (purse.tokensDay !== this.day) {
      purse.tokensDay = this.day;
      purse.tokensToday = 0;
    }
    if (purse.tokensToday + tokens > this.scenario.contractAccountCap) return 'account_cap';
    if (this.treasury < tokens) return 'treasury_empty';
    this.treasury -= tokens;
    this.paidToday += tokens;
    purse.tokensToday += tokens;
    purse.coin += tokens;
    this.add(this.metrics.contractPaid, tokens);
    return null;
  }

  /**
   * Mints a library find against its recipe's supply, as `mintFind` does: a book past its cap
   * becomes one of the recipe's pages, chosen by `fallbackPage`, and a page past its cap is
   * nothing at all.
   */
  mint(recipe: number, page: number, fallbackPage: number): Minted | null {
    const definition = this.model.recipes[recipe];
    if (definition === undefined) return null;
    if (page === 0) {
      if (definition.bookCap <= 0 || (this.booksMinted[recipe] ?? 0) < definition.bookCap) {
        this.booksMinted[recipe] = (this.booksMinted[recipe] ?? 0) + 1;
        this.metrics.booksByTier[definition.tier] =
          (this.metrics.booksByTier[definition.tier] ?? 0) + 1;
        if (this.booksMinted[recipe] === definition.bookCap) this.bookCapDay[recipe] = this.day;
        return { recipe, page: 0 };
      }
      return this.mintPage(recipe, fallbackPage);
    }
    return this.mintPage(recipe, page);
  }

  /** Whether a recipe's outcome can still be made, and counts it if so. */
  makeOutcome(recipe: number, count: number): boolean {
    const definition = this.model.recipes[recipe];
    if (definition === undefined) return false;
    const made = this.outcomesMade[recipe] ?? 0;
    if (definition.outcomeCap > 0 && made + count > definition.outcomeCap) return false;
    this.outcomesMade[recipe] = made + count;
    return true;
  }

  outcomesLeft(recipe: number): number {
    const definition = this.model.recipes[recipe];
    if (definition === undefined || definition.outcomeCap <= 0) return Number.POSITIVE_INFINITY;
    return definition.outcomeCap - (this.outcomesMade[recipe] ?? 0);
  }

  /**
   * Copies minted so far, by recipe: books, the most minted of any one page, outcomes made, and
   * the days the books and then all the pages ran out.
   */
  supply(): {
    recipe: string;
    tier: number;
    books: number;
    bookCap: number;
    pages: number;
    pageCap: number;
    made: number;
    outcomeCap: number;
    bookCapDay: number;
    pageCapDay: number;
  }[] {
    return this.model.recipes.map((recipe, index) => ({
      recipe: recipe.id,
      tier: recipe.tier,
      books: this.booksMinted[index] ?? 0,
      bookCap: recipe.bookCap,
      pages: Math.max(0, ...(this.pagesMinted[index] ?? [])),
      pageCap: recipe.pageCap,
      made: this.outcomesMade[index] ?? 0,
      outcomeCap: recipe.outcomeCap,
      bookCapDay: this.bookCapDay[index] ?? -1,
      pageCapDay: this.pageCapDay[index] ?? -1,
    }));
  }

  /** Adds to today's entry of a daily series. */
  add(daily: Float64Array, amount: number): void {
    daily[this.day] = (daily[this.day] ?? 0) + amount;
  }

  private mintPage(recipe: number, page: number): Minted | null {
    const definition = this.model.recipes[recipe];
    const pages = this.pagesMinted[recipe];
    if (
      definition === undefined ||
      pages === undefined ||
      page < 1 ||
      page > definition.pages.length
    ) {
      return null;
    }
    if (definition.pageCap > 0 && (pages[page] ?? 0) >= definition.pageCap) {
      this.metrics.findsRefused[definition.tier] =
        (this.metrics.findsRefused[definition.tier] ?? 0) + 1;
      return null;
    }
    pages[page] = (pages[page] ?? 0) + 1;
    this.metrics.pagesByTier[definition.tier] =
      (this.metrics.pagesByTier[definition.tier] ?? 0) + 1;
    if (
      definition.pageCap > 0 &&
      (this.pageCapDay[recipe] ?? -1) < 0 &&
      pages.every((count, index) => index === 0 || count >= definition.pageCap)
    ) {
      this.pageCapDay[recipe] = this.day;
    }
    return { recipe, page };
  }

  /**
   * How deep a run has to go to have a chance at a goal: the first floor of the biome its
   * creatures live in, or the floor it names, and never shallower than its own condition.
   */
  private depthNeeded(goal: Goal): number {
    let depth = 1;
    if (goal.kind === 'reach') depth = goal.depth;
    if (goal.kind === 'explore') depth = this.catalogue.biomes.get(goal.biome)?.firstFloor ?? 1;
    if (goal.kind === 'slay') {
      depth = Number.POSITIVE_INFINITY;
      for (const biome of this.catalogue.biomes.values()) {
        if (biome.creatures.some((creature) => goal.creatures.includes(creature.id))) {
          depth = Math.min(depth, biome.firstFloor + 1);
        }
      }
      if (!Number.isFinite(depth)) depth = 1;
    }
    return Math.max(depth, goal.min_depth ?? 1);
  }
}
