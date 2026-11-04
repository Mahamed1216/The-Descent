/**
 * The simulation itself: players joining, playing, spending and giving up, day after day, and
 * what it all came to. Decision 0041.
 *
 * Deterministic: a scenario and its seed always give the same answer, because every draw comes
 * from a seeded stream, each player has a stream of their own, and players take their turns in
 * an order the day's own stream decides.
 */

import type { Catalogue } from '../content/catalogue.js';
import type { ContractBook } from '../contracts/book.js';
import { deposit, monthly } from './camp.js';
import { emptyTally, makeCharacter, type ClassTally } from './classes.js';
import { delve, offer, retryPending } from './delve.js';
import { LootModel, RARITIES } from './loot_model.js';
import { MILESTONES, Player, Shop, type Milestone } from './player.js';
import { FastRng } from './prng.js';
import {
  CLASS_NAMES,
  PACE,
  type ArchetypeName,
  type ClassName,
  type Scenario,
} from './scenario.js';
import {
  COIN_SINKS,
  GOLD_SINKS,
  GOLD_SOURCES,
  REFUSALS,
  SNAPSHOT_DAYS,
  World,
  type CoinSink,
  type GoldSink,
  type GoldSource,
  type Refusal,
} from './world.js';

/** The deepest floor the loot model works out; deeper floors give up what it does. */
export const MODEL_DEPTH = 30;
/** Players who joined in launch week are the cohort whose progress is followed. */
const COHORT_DAYS = 7;
/** How often the gold each kind of player holds is sampled, in days. */
const GOLD_EVERY = 10;

export interface MilestoneSummary {
  /** Shares of the launch cohort who reached it within 30 and 90 days, and at all. */
  readonly within30: number;
  readonly within90: number;
  readonly ever: number;
  /** Among those who reached it: the median days and runs it took. */
  readonly medianDays: number | null;
  readonly medianRuns: number | null;
}

export interface Snapshot {
  readonly day: number;
  readonly players: number;
  readonly gearScore: readonly [number, number, number];
  readonly goldMedian: number;
  readonly coinMedian: number;
}

export interface ArchetypeSummary {
  readonly players: number;
  readonly cohort: number;
  readonly runs: number;
  readonly deathRate: number;
  readonly depositedPerPlayer: number;
  readonly coinSpentPerPlayer: number;
  readonly tokensEarnedPerPlayer: number;
  /** Days played, on average, and tokens earned from contracts per day played. */
  readonly daysPlayedPerPlayer: number;
  readonly tokensPerDayPlayed: number;
  readonly goldPerDayPlayed: number;
  readonly craftsPerPlayer: number;
  /** Share of players who ever made something at the crucible. */
  readonly crafted: number;
  readonly milestones: Readonly<Record<Milestone, MilestoneSummary>>;
  readonly snapshots: readonly Snapshot[];
  /** Median gold held by those still playing, every `GOLD_EVERY` days. */
  readonly goldOverTime: readonly number[];
}

/** What one class came to across every player's characters of it (decision 0073). */
export interface ClassSummary extends ClassTally {
  readonly deathRate: number;
  readonly goldPerRun: number;
  readonly supplyGoldPerRun: number;
}

export interface Summary {
  readonly scenario: Scenario;
  readonly wallMs: number;
  readonly totals: {
    readonly runs: number;
    readonly deaths: number;
    readonly extractions: number;
    readonly ropeSaves: number;
    readonly meanDepth: number;
    readonly playerDays: number;
    readonly activeDays: number;
    readonly goldIn: Readonly<Record<GoldSource, number>>;
    readonly goldOut: Readonly<Record<GoldSink, number>>;
    readonly goldHeld: number;
    readonly deposited: number;
    readonly burnt: Readonly<Record<CoinSink, number>>;
    readonly toTreasury: Readonly<Record<CoinSink, number>>;
    readonly contractEarned: number;
    readonly contractPaid: number;
    readonly refused: Readonly<Record<Refusal, number>>;
    readonly treasury: number;
    readonly treasuryLowest: number;
    readonly coinHeld: number;
    readonly craftAttempts: number;
    readonly craftSuccesses: number;
    readonly craftsByTier: readonly number[];
    readonly craftFeesByTier: readonly number[];
    readonly booksByTier: readonly number[];
    readonly pagesByTier: readonly number[];
    readonly findsRefused: readonly number[];
    readonly outcomesRefused: readonly number[];
    readonly surplusFinds: number;
  };
  /** Day by day. */
  readonly daily: {
    readonly population: readonly number[];
    readonly active: readonly number[];
    readonly runs: readonly number[];
    readonly deaths: readonly number[];
    readonly deposited: readonly number[];
    readonly burnt: readonly number[];
    readonly toTreasury: readonly number[];
    readonly contractPaid: readonly number[];
    readonly contractEarned: readonly number[];
    readonly treasury: readonly number[];
    readonly goldIn: readonly number[];
    readonly goldOut: readonly number[];
    readonly goldHeld: readonly number[];
    readonly coinHeld: readonly number[];
    readonly crafts: readonly number[];
  };
  readonly archetypes: Readonly<Record<ArchetypeName, ArchetypeSummary>>;
  /** By class, when the scenario has classes. */
  readonly classes: Readonly<Record<ClassName, ClassSummary>>;
  readonly contracts: readonly {
    readonly id: string;
    readonly title: string;
    readonly cadence: string;
    readonly tier: string;
    readonly reward: string;
    readonly offered: number;
    readonly completed: number;
    readonly rate: number;
    readonly paid: number;
  }[];
  readonly supply: ReturnType<World['supply']>;
}

/**
 * Runs one scenario to its end. A loot model may be shared between scenarios, as it never
 * changes; one is made for a scenario that retunes rarity.
 */
export function simulate(
  scenario: Scenario,
  catalogue: Catalogue,
  book: ContractBook,
  given?: LootModel,
): Summary {
  const began = Date.now();
  const model =
    given !== undefined && given.rareScale === scenario.rareScale
      ? given
      : new LootModel(catalogue, MODEL_DEPTH, scenario.rareScale);
  const shop = new Shop(catalogue, model, scenario);
  const world = new World(scenario, catalogue, model, book);
  const root = new FastRng(scenario.seed);
  const players = enrol(scenario, model, root);
  const scratch = new Float64Array(model.size);
  const days = new FastRng(scenario.seed ^ 0x5eed);
  const snapshots = new Map<ArchetypeName, Snapshot[]>();
  const goldOverTime = new Map<ArchetypeName, number[]>();
  let joined = 0;

  for (let day = 0; day < scenario.days; day += 1) {
    world.startDay(day);
    while (joined < players.length && (players[joined]?.joinDay ?? Infinity) <= day) {
      const player = players[joined] as Player;
      deposit(player, world, player.kind.deposit);
      if (scenario.classes) makeCharacter(player, shop);
      joined += 1;
    }
    const present = players.slice(0, joined).filter((player) => day < player.leaveDay);
    world.metrics.population[day] = present.length;
    days.shuffle(present);
    for (const player of present) {
      if (day > player.joinDay && (day - player.joinDay) % 30 === 0) monthly(player, world, shop);
      retryPending(player, world);
      if (!player.rng.chance(player.kind.playChance)) continue;
      world.add(world.metrics.active, 1);
      player.daysPlayed += 1;
      offer(player, world);
      const [least, most] = player.kind.minutes;
      let left = least + (most - least) * player.rng.next();
      while (left >= PACE.leastRun) {
        left -= Math.max(PACE.leastRun, delve(player, world, shop, scratch, left));
      }
    }
    let gold = 0;
    let coin = 0;
    for (let index = 0; index < joined; index += 1) {
      gold += players[index]?.gold ?? 0;
      coin += players[index]?.coin ?? 0;
    }
    world.metrics.goldHeld[day] = gold;
    world.metrics.coinHeld[day] = coin;
    world.metrics.treasury[day] = world.treasury;
    if ((SNAPSHOT_DAYS as readonly number[]).includes(day)) snapshot(day, present, snapshots);
    if (day % GOLD_EVERY === 0 || day === scenario.days - 1) sampleGold(present, goldOverTime);
  }
  return summarise(scenario, world, players, snapshots, goldOverTime, Date.now() - began);
}

/** Everyone who will join, when, as what, and when they will give up. */
function enrol(scenario: Scenario, model: LootModel, root: FastRng): Player[] {
  const draw = root.fork(1);
  const launch = Math.round(scenario.players * scenario.launchShare);
  const players: Player[] = [];
  for (let id = 0; id < scenario.players; id += 1) {
    const kind =
      scenario.archetypes[draw.weighted(scenario.archetypes.map((entry) => entry.share))];
    if (kind === undefined) throw new Error('a scenario needs an archetype');
    const joinDay =
      id < launch ? draw.int(0, COHORT_DAYS - 1) : draw.int(COHORT_DAYS, scenario.days - 1);
    const lifetime = (-Math.log(1 - draw.next()) * kind.lifetimeDays) / Math.LN2;
    players.push(
      new Player(
        id,
        kind,
        joinDay,
        joinDay + Math.max(1, Math.ceil(lifetime)),
        root.fork(1000 + id),
        model,
      ),
    );
  }
  return players.sort((a, b) => a.joinDay - b.joinDay || a.id - b.id);
}

function snapshot(
  day: number,
  present: readonly Player[],
  into: Map<ArchetypeName, Snapshot[]>,
): void {
  for (const [name, group] of byKind(present)) {
    const scores = group.map((player) => player.gearScore()).sort((a, b) => a - b);
    const list = into.get(name) ?? [];
    list.push({
      day,
      players: group.length,
      gearScore: [quantile(scores, 0.1), quantile(scores, 0.5), quantile(scores, 0.9)],
      goldMedian: median(group.map((player) => player.gold)),
      coinMedian: median(group.map((player) => player.coin)),
    });
    into.set(name, list);
  }
}

function sampleGold(present: readonly Player[], into: Map<ArchetypeName, number[]>): void {
  const groups = byKind(present);
  for (const name of ['casual', 'regular', 'hardcore'] as const) {
    const list = into.get(name) ?? [];
    list.push(median((groups.get(name) ?? []).map((player) => player.gold)));
    into.set(name, list);
  }
}

function summarise(
  scenario: Scenario,
  world: World,
  players: readonly Player[],
  snapshots: Map<ArchetypeName, Snapshot[]>,
  goldOverTime: Map<ArchetypeName, number[]>,
  wallMs: number,
): Summary {
  const metrics = world.metrics;
  const total = (daily: Float64Array): number => daily.reduce((sum, value) => sum + value, 0);
  const totals = <K extends string>(
    keys: readonly K[],
    from: Record<K, Float64Array>,
  ): Record<K, number> =>
    Object.fromEntries(keys.map((key) => [key, total(from[key])])) as Record<K, number>;
  const perDay = (pick: (day: number) => number): number[] =>
    Array.from({ length: scenario.days }, (_unused, day) => pick(day));
  const runs = total(metrics.runs);

  const archetypes = {} as Record<ArchetypeName, ArchetypeSummary>;
  for (const kind of scenario.archetypes) {
    const group = players.filter((player) => player.kind.name === kind.name);
    const cohort = group.filter((player) => player.joinDay < COHORT_DAYS);
    const groupRuns = group.reduce((sum, player) => sum + player.runs, 0);
    const milestones = {} as Record<Milestone, MilestoneSummary>;
    MILESTONES.forEach((milestone, index) => {
      const days = cohort.map((player) => player.reached[index] ?? -1);
      const reached = cohort.filter((_player, at) => (days[at] ?? -1) >= 0);
      const share = (limit: number): number =>
        cohort.length === 0
          ? 0
          : days.filter((day) => day >= 0 && day <= limit).length / cohort.length;
      milestones[milestone] = {
        within30: share(30),
        within90: share(90),
        ever: share(Number.POSITIVE_INFINITY),
        medianDays:
          reached.length === 0 ? null : median(reached.map((player) => player.reached[index] ?? 0)),
        medianRuns:
          reached.length === 0
            ? null
            : median(reached.map((player) => player.reachedRuns[index] ?? 0)),
      };
    });
    const each = (value: (player: Player) => number): number =>
      group.length === 0 ? 0 : group.reduce((sum, player) => sum + value(player), 0) / group.length;
    archetypes[kind.name] = {
      players: group.length,
      cohort: cohort.length,
      runs: groupRuns,
      deathRate:
        groupRuns === 0 ? 0 : group.reduce((sum, player) => sum + player.deaths, 0) / groupRuns,
      depositedPerPlayer: each((player) => player.deposited),
      coinSpentPerPlayer: each((player) => player.coinSpent),
      tokensEarnedPerPlayer: each((player) => player.tokensEarned),
      daysPlayedPerPlayer: each((player) => player.daysPlayed),
      tokensPerDayPlayed: perDayPlayed(group, (player) => player.tokensEarned),
      goldPerDayPlayed: perDayPlayed(group, (player) => player.goldEarned),
      craftsPerPlayer: each((player) => player.crafts),
      crafted: each((player) => (player.crafts > 0 ? 1 : 0)),
      milestones,
      snapshots: snapshots.get(kind.name) ?? [],
      goldOverTime: goldOverTime.get(kind.name) ?? [],
    };
  }

  const contracts = [...world.book.contracts.values()].map((contract) => {
    const seen = metrics.contracts.get(contract.id) ?? { offered: 0, completed: 0, paid: 0 };
    return {
      id: contract.id,
      title: contract.title,
      cadence: contract.cadence,
      tier: contract.tier,
      reward:
        'gold' in contract.reward
          ? `${contract.reward.gold} gold`
          : `${contract.reward.token} tokens`,
      offered: seen.offered,
      completed: seen.completed,
      rate: seen.offered === 0 ? 0 : seen.completed / seen.offered,
      paid: seen.paid,
    };
  });

  return {
    scenario,
    wallMs,
    totals: {
      runs,
      deaths: total(metrics.deaths),
      extractions: total(metrics.extractions),
      ropeSaves: total(metrics.ropeSaves),
      meanDepth: runs === 0 ? 0 : total(metrics.depthReached) / runs,
      playerDays: total(metrics.population),
      activeDays: total(metrics.active),
      goldIn: totals(GOLD_SOURCES, metrics.goldIn),
      goldOut: totals(GOLD_SINKS, metrics.goldOut),
      goldHeld: metrics.goldHeld[scenario.days - 1] ?? 0,
      deposited: total(metrics.deposited),
      burnt: totals(COIN_SINKS, metrics.burnt),
      toTreasury: totals(COIN_SINKS, metrics.toTreasury),
      contractEarned: total(metrics.contractEarned),
      contractPaid: total(metrics.contractPaid),
      refused: totals(REFUSALS, metrics.refused),
      treasury: world.treasury,
      treasuryLowest: Math.min(scenario.treasuryStart, ...metrics.treasury),
      coinHeld: metrics.coinHeld[scenario.days - 1] ?? 0,
      craftAttempts: total(metrics.craftAttempts),
      craftSuccesses: total(metrics.craftSuccesses),
      craftsByTier: [...metrics.craftsByTier],
      craftFeesByTier: [...metrics.craftFeesByTier],
      booksByTier: [...metrics.booksByTier],
      pagesByTier: [...metrics.pagesByTier],
      findsRefused: [...metrics.findsRefused],
      outcomesRefused: [...metrics.outcomesRefused],
      surplusFinds: players.reduce((sum, player) => sum + player.surplusFinds, 0),
    },
    daily: {
      population: [...metrics.population],
      active: [...metrics.active],
      runs: [...metrics.runs],
      deaths: [...metrics.deaths],
      deposited: [...metrics.deposited],
      burnt: perDay((day) =>
        COIN_SINKS.reduce((sum, sink) => sum + (metrics.burnt[sink][day] ?? 0), 0),
      ),
      toTreasury: perDay((day) =>
        COIN_SINKS.reduce((sum, sink) => sum + (metrics.toTreasury[sink][day] ?? 0), 0),
      ),
      contractPaid: [...metrics.contractPaid],
      contractEarned: [...metrics.contractEarned],
      treasury: [...metrics.treasury],
      goldIn: perDay((day) =>
        GOLD_SOURCES.reduce((sum, source) => sum + (metrics.goldIn[source][day] ?? 0), 0),
      ),
      goldOut: perDay((day) =>
        GOLD_SINKS.reduce((sum, sink) => sum + (metrics.goldOut[sink][day] ?? 0), 0),
      ),
      goldHeld: [...metrics.goldHeld],
      coinHeld: [...metrics.coinHeld],
      crafts: [...metrics.craftAttempts],
    },
    archetypes,
    classes: classesOf(players),
    contracts,
    supply: world.supply(),
  };
}

/** Each class's tallies, summed over every player's characters of it. */
function classesOf(players: readonly Player[]): Record<ClassName, ClassSummary> {
  const found = {} as Record<ClassName, ClassSummary>;
  for (const name of CLASS_NAMES) {
    const sum = emptyTally();
    for (const player of players) {
      const tally = player.byClass.get(name);
      if (tally === undefined) continue;
      sum.characters += tally.characters;
      sum.runs += tally.runs;
      sum.deaths += tally.deaths;
      sum.goldEarned += tally.goldEarned;
      sum.supplyGold += tally.supplyGold;
      sum.arrowsBought += tally.arrowsBought;
      sum.manaDraughtsBought += tally.manaDraughtsBought;
    }
    const per = (value: number): number => (sum.runs === 0 ? 0 : value / sum.runs);
    found[name] = {
      ...sum,
      deathRate: per(sum.deaths),
      goldPerRun: per(sum.goldEarned),
      supplyGoldPerRun: per(sum.supplyGold),
    };
  }
  return found;
}

function perDayPlayed(group: readonly Player[], value: (player: Player) => number): number {
  const days = group.reduce((sum, player) => sum + player.daysPlayed, 0);
  return days === 0 ? 0 : group.reduce((sum, player) => sum + value(player), 0) / days;
}

function byKind(players: readonly Player[]): Map<ArchetypeName, Player[]> {
  const groups = new Map<ArchetypeName, Player[]>();
  for (const player of players) {
    const list = groups.get(player.kind.name) ?? [];
    list.push(player);
    groups.set(player.kind.name, list);
  }
  return groups;
}

export function quantile(sorted: readonly number[], share: number): number {
  if (sorted.length === 0) return 0;
  const at = Math.min(sorted.length - 1, Math.max(0, Math.round(share * (sorted.length - 1))));
  return sorted[at] ?? 0;
}

export function median(values: readonly number[]): number {
  return quantile(
    [...values].sort((a, b) => a - b),
    0.5,
  );
}

/** Rarity names, for the report. */
export const RARITY_NAMES: readonly string[] = [
  'Worn',
  'Common',
  'Uncommon',
  'Rare',
  'Epic',
  'Legendary',
  'Mythic',
  'Relic',
  'Artifact',
  'Named Unique',
].slice(0, RARITIES);
