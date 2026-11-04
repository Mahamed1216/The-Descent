/**
 * One simulated run: how deep to go, the descent floor by floor, and what comes home. Decision
 * 0041.
 *
 * A player aims for the floor they are comfortable at, give or take their nerve, or deeper
 * when a contract on the board is worth it. Each floor is a chance of dying that grows past
 * comfort. A rope can turn a death into a climb out. What a run that comes home found is drawn
 * from the loot model, the bag decides how much of it can be sold, and the run is credited to
 * the contracts on the board by the server's own `advanceOf`.
 */

import { targetOf, type Contract } from '../contracts/book.js';
import { advanceOf, type RunFacts } from '../contracts/progress.js';
import { afterRun, prepare, settleKit, stock } from './camp.js';
import { makeCharacter, prepareClass, settleClass } from './classes.js';
import { LIGHT_SLOT, RARITIES, SALE_BUCKETS, SLOTS } from './loot_model.js';
import { effective, Player, power, working, type Gear, type Shop } from './player.js';
import { RUN_LIFETIME_MINUTES } from '../runs/store.js';
import { DANGER, PACE, SUPPLIES } from './scenario.js';
import type { World } from './world.js';

/** The deepest any run aims. */
export const DEEPEST_TARGET = 30;
/** How much a token is worth to a player choosing between contracts, in gold. */
const TOKEN_WEIGHT = 4;
/** Floors past their usual aim a player will go for a contract. */
const REACH = 2;
/** Charges on a relic found: the pallid seal's. */
const RELIC_CHARGES = 5;
/** The condition gear is found in, about the middle of most pieces' ranges. */
const FOUND_CONDITION = 0.8;

function clamp(value: number, low: number, high: number): number {
  return Math.min(high, Math.max(low, value));
}

/**
 * One run, from choosing a depth to what the camp does after, in no more than `minutes`.
 * Answers the minutes it took.
 */
export function delve(
  player: Player,
  world: World,
  shop: Shop,
  scratch: Float64Array,
  minutes: number,
): number {
  const rng = player.rng;
  const kind = player.kind;
  const model = world.model;
  const comfort = player.comfort();
  let target = clamp(Math.round(comfort + kind.aggression + rng.around(0, 1.5)), 1, DEEPEST_TARGET);
  if (rng.chance(kind.chase)) target = Math.max(target, chase(player, world, comfort));

  // As thorough as the player likes to be, hurried to fit the time, and shallower if even a
  // hurried search will not fit.
  const available = Math.min(minutes, RUN_LIFETIME_MINUTES);
  const wantContainers = clamp(kind.searchContainers + rng.around(0, 0.08), 0.1, 1);
  const wantBodies = clamp(kind.searchBodies + rng.around(0, 0.08), 0.1, 1);
  const searching = (depth: number): number =>
    wantContainers * model.containersTo(depth) * PACE.perContainer +
    wantBodies * model.bodiesTo(depth) * PACE.perBody;
  let haste = 1;
  for (;;) {
    const spare = available - target * PACE.crossing;
    haste = Math.min(1, spare / Math.max(1e-9, searching(target)));
    if (haste >= PACE.leastSearch || target <= 1) break;
    target -= 1;
  }
  haste = clamp(haste, 0.05, 1);
  const containers = wantContainers * haste;
  const bodies = wantBodies * haste;
  const piles = 0.85;
  const kit = prepare(player, world, shop, target);
  const classKit = prepareClass(player, world, shop, target);
  const earnedBefore = player.goldEarned;

  let reached = 0;
  let died = false;
  let roped = false;
  for (let depth = 1; depth <= target; depth += 1) {
    reached = depth;
    const hazard =
      clamp(
        DANGER.atComfort * Math.exp(DANGER.growth * (depth - comfort)),
        DANGER.least,
        DANGER.most,
      ) * world.scenario.hazardScale;
    if (!rng.chance(Math.min(0.95, hazard))) continue;
    if (kit.rope && rng.chance(DANGER.ropeSave)) {
      roped = true;
      kit.rope = false;
    } else died = true;
    break;
  }

  const metrics = world.metrics;
  world.add(metrics.runs, 1);
  world.add(metrics.depthReached, reached);
  player.runs += 1;
  player.skill = Math.min(player.skillCap, player.skill + 0.003);
  for (const piece of player.gear) {
    if (piece.rarity < 0) continue;
    const wear =
      DANGER.wearPerFloor[0] + (DANGER.wearPerFloor[1] - DANGER.wearPerFloor[0]) * rng.next();
    piece.condition = Math.max(0, piece.condition - wear * reached);
  }
  settleKit(player, shop, kit, reached, died);
  settleClass(player, shop, classKit, reached, died);
  const playing = player.classId === null ? null : player.tally(player.classId);
  if (playing !== null) {
    playing.runs += 1;
    if (died) playing.deaths += 1;
  }

  if (died) {
    world.add(metrics.deaths, 1);
    player.deaths += 1;
    lose(player);
    // A character dies with its delver, and the next is made with a kit of its own.
    if (world.scenario.classes) makeCharacter(player, shop);
  } else {
    world.add(roped ? metrics.ropeSaves : metrics.extractions, 1);
    // A climb out leaves the floor it began on unsearched.
    const looted = roped ? reached - 1 : reached;
    const finds = bank(player, world, shop, looted, containers, bodies, piles, scratch);
    credit(
      player,
      world,
      facts(player, world, reached, looted, containers, bodies, comfort, finds),
    );
  }
  if (playing !== null) playing.goldEarned += player.goldEarned - earnedBefore;
  afterRun(player, world, shop);
  player.noteStanding(world.day);
  return reached * PACE.crossing + haste * searching(reached);
}

/** Offers today's boards to a player playing today: once a day, and the weekly once a week. */
export function offer(player: Player, world: World): void {
  for (const contract of world.dailyBoard) world.metrics.contract(contract.id).offered += 1;
  if (player.lastWeekPlayed !== world.weeklyPeriod) {
    player.lastWeekPlayed = world.weeklyPeriod;
    for (const contract of world.weeklyBoard) world.metrics.contract(contract.id).offered += 1;
  }
}

/** Collects finished hard contracts a cap turned away, while their grace lasts. */
export function retryPending(player: Player, world: World): void {
  for (let index = player.pending.length - 1; index >= 0; index -= 1) {
    const waiting = player.pending[index];
    if (waiting === undefined) continue;
    const refusal = world.payToken(player, waiting.tokens);
    if (refusal === null) {
      paid(player, world, waiting.contract, waiting.tokens);
      player.pending.splice(index, 1);
    } else if (world.day >= waiting.lastDay) {
      world.add(world.metrics.refused[refusal], waiting.tokens);
      player.pending.splice(index, 1);
    }
  }
}

/** The deepest floor a contract worth chasing asks for, or nought for none. */
function chase(player: Player, world: World, comfort: number): number {
  let bestValue = 0;
  let depth = 0;
  for (const contract of [...world.dailyBoard, ...world.weeklyBoard]) {
    const period = contract.cadence === 'daily' ? world.dailyPeriod : world.weeklyPeriod;
    const state = player.progress.get(contract.id);
    if (state !== undefined && state.period === period && state.done) continue;
    const value =
      'gold' in contract.reward
        ? contract.reward.gold
        : world.funded
          ? Number(contract.reward.token) * TOKEN_WEIGHT
          : 0;
    if (value <= bestValue) continue;
    const need = world.depthFor.get(contract.id) ?? 1;
    if (need > comfort + player.kind.aggression + REACH) continue;
    bestValue = value;
    depth = need;
  }
  return depth;
}

/** What a death takes: everything worn that is neither bound nor insured, unless a relic saves it. */
function lose(player: Player): void {
  if (player.relicCharges > 0) {
    player.relicCharges -= 1;
    return;
  }
  for (let slot = 0; slot < SLOTS; slot += 1) {
    const piece = player.gear[slot] as Gear;
    if (piece.rarity < 0) continue;
    if (piece.bound) piece.condition = 0;
    else if (piece.insured) piece.insured = false;
    else player.gear[slot] = Player.basic(slot === LIGHT_SLOT ? -1 : 0);
  }
}

/**
 * Banks what a run that came home found on floors 1 to `floors`: gold, upgrades worn, the bag
 * sold, trophies and supplies kept or sold, reagents, organs, a relic, and the library's finds.
 * Answers the rarities found that a contract could count.
 */
function bank(
  player: Player,
  world: World,
  shop: Shop,
  floors: number,
  containers: number,
  bodies: number,
  piles: number,
  scratch: Float64Array,
): number[] {
  const rng = player.rng;
  const model = world.model;
  const at = model.at;
  const found = model.runTo(floors, containers, bodies, 0, scratch);
  const got = (index: number): number => found[index] ?? 0;
  const scenario = world.scenario;
  const items = scenario.itemScale;
  const earn = (amount: number, source: 'drops' | 'piles' | 'sales'): void => {
    world.earnGold(player, amount, source);
  };

  earn(Math.max(0, got(at.gold) + Math.sqrt(got(at.goldVariance)) * rng.normal()), 'drops');
  const [pileMean, pileVariance] = model.pileGold(floors, piles);
  earn(Math.max(0, pileMean + Math.sqrt(pileVariance) * rng.normal()), 'piles');

  // The best piece found for each slot, worn if it would do more than what is worn: a broken
  // Legendary gives way to a whole Epic.
  for (let slot = 0; slot < SLOTS; slot += 1) {
    const current = player.gear[slot] as Gear;
    const worth = effective(current);
    let least = 0;
    while (least < RARITIES && power(least) * working(FOUND_CONDITION) <= worth) least += 1;
    const roll = rng.next();
    let expected = 0;
    for (let rarity = RARITIES - 1; rarity >= least; rarity -= 1) {
      const cell = slot * RARITIES + rarity;
      expected += items * got(at.gear + cell);
      if (roll >= 1 - Math.exp(-expected)) continue;
      const tier = Math.max(
        1,
        Math.round(got(at.gearTier + cell) / Math.max(1e-9, got(at.gear + cell))),
      );
      // A kit piece given way to is put by, never sold (decision 0069).
      if (current.rarity >= 0 && current.kit !== true)
        earn(shop.sale(slot, current.tier, current.rarity, current.condition), 'sales');
      player.gear[slot] = {
        rarity,
        tier,
        quality: shop.quality(rarity),
        condition: FOUND_CONDITION,
        bound: false,
        insured: false,
        rerolls: 0,
      };
      break;
    }
  }

  // The bag: the most gold per cell first, until it is full.
  let room: number = SUPPLIES.bagCells;
  for (let bucket = SALE_BUCKETS - 1; bucket >= 0 && room >= 1; bucket -= 1) {
    const usual = got(at.saleCount + bucket);
    if (usual <= 0) continue;
    const count = rng.poisson(items * usual);
    if (count === 0) continue;
    const cells = got(at.saleCells + bucket) / usual;
    const taken = Math.min(count, Math.floor(room / cells));
    earn((taken * got(at.saleValue + bucket)) / usual, 'sales');
    room -= taken * cells;
  }

  model.trophies.forEach((_id, index) => {
    const count = rng.poisson(items * got(at.trophies + index));
    if (count === 0) return;
    const kept = Math.min(
      count,
      Math.max(0, (player.trophyNeed[index] ?? 0) - (player.trophies[index] ?? 0)),
    );
    player.trophies[index] = (player.trophies[index] ?? 0) + kept;
    earn((count - kept) * (shop.trophyValue[index] ?? 0), 'sales');
  });
  model.supplies.forEach((_id, index) => {
    stock(player, world, shop, index, rng.poisson(items * got(at.supplies + index)));
  });
  model.reagents.forEach((_id, index) => {
    player.satchel[index] =
      (player.satchel[index] ?? 0) + rng.poisson(scenario.reagentScale * got(at.reagents + index));
  });
  player.organs += rng.poisson(items * got(at.organs));
  player.relicCharges += RELIC_CHARGES * rng.poisson(items * got(at.relics));
  library(player, world, shop, found);

  const finds: number[] = [];
  for (let rarity = world.findsFrom; rarity < RARITIES; rarity += 1) {
    const count = rng.poisson(items * got(at.finds + rarity));
    for (let one = 0; one < count; one += 1) finds.push(rarity);
  }
  return finds;
}

/** The library's finds: a book or page each, minted against the supply, kept or spare. */
function library(player: Player, world: World, shop: Shop, found: Float64Array): void {
  const model = world.model;
  const start = model.at.library;
  let total = 0;
  for (let index = 0; index < model.library.length; index += 1) total += found[start + index] ?? 0;
  const count = player.rng.poisson(total * world.scenario.libraryScale);
  for (let one = 0; one < count; one += 1) {
    let roll = player.rng.next() * total;
    let chosen = model.library.length - 1;
    for (let index = 0; index < model.library.length; index += 1) {
      roll -= found[start + index] ?? 0;
      if (roll <= 0) {
        chosen = index;
        break;
      }
    }
    const entry = model.library[chosen];
    if (entry === undefined) continue;
    const minted = world.mint(
      entry.recipe,
      entry.page,
      player.rng.int(1, world.catalogue.crafting.rules.pages),
    );
    if (minted === null) continue;
    if (minted.page === 0) {
      if (player.books[minted.recipe] === 1) player.surplusFinds += 1;
      else {
        player.books[minted.recipe] = 1;
        player.note('book', world.day);
      }
    } else {
      const bit = 1 << (minted.page - 1);
      if (((player.pages[minted.recipe] ?? 0) & bit) !== 0) player.surplusFinds += 1;
      else player.pages[minted.recipe] = (player.pages[minted.recipe] ?? 0) | bit;
    }
    player.relearn(shop);
  }
}

/** What a run that came home did, as the server's settlement reads it from its own rows. */
function facts(
  player: Player,
  world: World,
  reached: number,
  looted: number,
  containers: number,
  bodies: number,
  comfort: number,
  finds: number[],
): RunFacts {
  const model = world.model;
  const biomes = new Set<string>();
  const expected = new Float64Array(model.creatures.length);
  let opened = 0;
  for (let depth = 1; depth <= reached; depth += 1) {
    const biome = model.biomeAt[Math.min(depth, model.deepest)] ?? '';
    if (biome !== '') biomes.add(biome);
    if (depth > looted) continue;
    opened += model.containersOn(depth) * containers;
    const counts = model.bodiesAt[Math.min(depth, model.deepest)];
    if (counts === undefined) continue;
    model.creatures.forEach((creature, index) => {
      const here = counts[index] ?? 0;
      if (here <= 0) return;
      const share = world.elites.has(creature)
        ? clamp(DANGER.eliteKill + DANGER.eliteKillPerFloor * (comfort - depth), 0.1, 1)
        : 1;
      expected[index] = (expected[index] ?? 0) + here * bodies * share;
    });
  }
  const slain = new Map<string, number>();
  model.creatures.forEach((creature, index) => {
    const count = player.rng.poisson(expected[index] ?? 0);
    if (count > 0) slain.set(creature, count);
  });
  return { depth: reached, biomes, slain, opened: Math.round(opened), finds };
}

/** Moves every contract on the boards by what a run did, collecting any it finishes. */
function credit(player: Player, world: World, run: RunFacts): void {
  for (const contract of [...world.dailyBoard, ...world.weeklyBoard]) {
    const add = advanceOf(contract.goal, run);
    if (add <= 0) continue;
    const period = contract.cadence === 'daily' ? world.dailyPeriod : world.weeklyPeriod;
    let state = player.progress.get(contract.id);
    if (state === undefined || state.period !== period) {
      state = { period, progress: 0, done: false };
      player.progress.set(contract.id, state);
    }
    if (state.done) continue;
    const target = targetOf(contract.goal);
    state.progress = Math.min(
      target,
      contract.goal.single_run === true ? Math.max(state.progress, add) : state.progress + add,
    );
    if (state.progress < target) continue;
    state.done = true;
    complete(player, world, contract, period);
  }
}

function complete(player: Player, world: World, contract: Contract, period: string): void {
  world.metrics.contract(contract.id).completed += 1;
  if ('gold' in contract.reward) {
    world.earnGold(player, contract.reward.gold, 'contracts');
    world.metrics.contract(contract.id).paid += contract.reward.gold;
    return;
  }
  const tokens = Number(contract.reward.token);
  player.note('hard_contract', world.day);
  world.add(world.metrics.contractEarned, tokens);
  const refusal = world.payToken(player, tokens);
  if (refusal === null) paid(player, world, contract.id, tokens);
  else if (refusal === 'unfunded') world.add(world.metrics.refused.unfunded, tokens);
  else
    player.pending.push({ contract: contract.id, tokens, lastDay: world.lastDayToCollect(period) });
}

function paid(player: Player, world: World, contract: string, tokens: number): void {
  player.tokensEarned += tokens;
  world.metrics.contract(contract).paid += tokens;
}
