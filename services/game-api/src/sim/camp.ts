/**
 * What a simulated player does at camp: buying supplies, insuring, mending, crafting, and the
 * coin spent once a month on binding, dyes and re-rolls. Decision 0041.
 *
 * Every price is the server's own function over the server's own content: `repairCost`,
 * `insurancePremium`, `bindingCost`, `marketValue`, `feeOf`, `chanceOf`, the store's shelf.
 * Only the choices are assumed: when a player thinks a thing worth buying.
 */

import { chanceOf } from '../crafting/craft.js';
import { keepFound } from './classes.js';
import { insurancePremium, marketValue, repairCost } from '../economy/pricing.js';
import { bindingCost, REROLL_FRACTIONS, MAX_REROLLS } from '../economy/sinks.js';
import { LIGHT_SLOT, SLOTS } from './loot_model.js';
import { effective, power, type Gear, type Player, type Shop } from './player.js';
import { DANGER, SUPPLIES } from './scenario.js';
import type { World } from './world.js';

/** What a player took down for a run, so what was used and what was lost can be settled. */
export interface Kit {
  draughts: number;
  keys: number;
  rope: boolean;
}

/** Buys what a run to `target` needs, from the stash first, and insures what is worth it. */
export function prepare(player: Player, world: World, shop: Shop, target: number): Kit {
  const kit: Kit = { draughts: 0, keys: 0, rope: false };
  const wanted = Math.ceil(SUPPLIES.draughtsPerFloor * target);
  for (const index of shop.draughts) kit.draughts += take(player, index, wanted - kit.draughts);
  kit.draughts += buy(
    player,
    world,
    shop,
    shop.draughts[shop.draughts.length - 1] ?? -1,
    wanted - kit.draughts,
  );
  const keys = Math.ceil(SUPPLIES.keysPerFloor * target);
  kit.keys = take(player, shop.keys, keys);
  kit.keys += buy(player, world, shop, shop.keys, keys - kit.keys);
  if (target >= SUPPLIES.ropeFrom) {
    kit.rope = take(player, shop.rope, 1) + buy(player, world, shop, shop.rope, 1) > 0;
  }
  for (let slot = 0; slot < SLOTS; slot += 1) {
    const piece = player.gear[slot] as Gear;
    if (piece.rarity < player.kind.insureFrom || piece.bound || piece.insured) continue;
    const premium = insurancePremium(piece);
    if (player.coin < premium + player.kind.reserve) continue;
    if (world.charge(player, premium, 'insure')) {
      piece.insured = true;
      player.coinSpent += premium;
    }
  }
  return kit;
}

/** Settles a run's kit: what was drunk and opened is gone; the rest comes home unless dead. */
export function settleKit(
  player: Player,
  shop: Shop,
  kit: Kit,
  floors: number,
  died: boolean,
): void {
  const drunk = Math.min(kit.draughts, player.rng.poisson(SUPPLIES.draughtsPerFloor * floors));
  const opened = Math.min(kit.keys, player.rng.poisson(SUPPLIES.keysPerFloor * floors));
  for (const index of shop.cures) {
    const used = Math.min(
      player.supplies[index] ?? 0,
      player.rng.poisson(SUPPLIES.curesPerFloor * floors),
    );
    player.supplies[index] = (player.supplies[index] ?? 0) - used;
  }
  if (died) return;
  const home = shop.draughts[shop.draughts.length - 1];
  if (home !== undefined)
    player.supplies[home] = (player.supplies[home] ?? 0) + kit.draughts - drunk;
  player.supplies[shop.keys] = (player.supplies[shop.keys] ?? 0) + kit.keys - opened;
  if (kit.rope) player.supplies[shop.rope] = (player.supplies[shop.rope] ?? 0) + 1;
}

/** After a run: mending, the crucible, surgery and a lantern, as coin and gold allow. */
export function afterRun(player: Player, world: World, shop: Shop): void {
  mend(player, world);
  craft(player, world, shop);
  experiment(player, world, shop);
  const reserve = player.kind.reserve;
  if (player.organs > 0 && !player.organInstalled && player.coin >= shop.surgery + reserve) {
    if (player.rng.chance(0.6) && world.charge(player, shop.surgery, 'organ_surgery')) {
      player.organs -= 1;
      player.organInstalled = true;
      player.coinSpent += shop.surgery;
    }
  }
  const lantern = player.gear[LIGHT_SLOT] as Gear;
  if (lantern.rarity < 0 && shop.lightUpgrade > 0 && player.coin >= shop.lightUpgrade + reserve) {
    if (player.rng.chance(0.25) && world.charge(player, shop.lightUpgrade, 'light_upgrade')) {
      player.gear[LIGHT_SLOT] = { ...lantern, rarity: 1, tier: 2, quality: 0.35, condition: 0.85 };
      player.coinSpent += shop.lightUpgrade;
    }
  }
}

/** Once a month: a top-up while coin runs low, and binding, dyes and re-rolls by habit. */
export function monthly(player: Player, world: World, shop: Shop): void {
  const kind = player.kind;
  if (player.coin < kind.monthlyDeposit * 2) deposit(player, world, kind.monthlyDeposit);
  if (player.rng.chance(kind.bindChance)) {
    const piece = best(player, (gear) => gear.rarity >= 4 && !gear.bound);
    if (piece !== null) {
      const cost = bindingCost(world.catalogue, piece);
      if (player.coin >= cost + kind.reserve && world.charge(player, cost, 'bind')) {
        piece.bound = true;
        player.coinSpent += cost;
      }
    }
  }
  const dyes = player.rng.poisson(kind.dyesPerMonth);
  for (let bought = 0; bought < dyes; bought += 1) {
    const dye = shop.dyes[player.rng.weighted(shop.dyes.map((entry) => entry.weight))];
    if (dye === undefined || player.coin < dye.price + kind.reserve) continue;
    if (world.charge(player, dye.price, 'dye')) player.coinSpent += dye.price;
  }
  if (player.rng.chance(kind.rerollChance)) {
    const piece = best(player, (gear) => gear.rarity >= 3 && gear.rerolls < MAX_REROLLS);
    if (piece !== null) {
      const fraction = REROLL_FRACTIONS[piece.rerolls] ?? REROLL_FRACTIONS[0];
      const cost = Math.max(1, Math.round(marketValue(piece) * fraction));
      if (player.coin >= cost + kind.reserve && world.charge(player, cost, 'reroll')) {
        piece.rerolls += 1;
        player.coinSpent += cost;
      }
    }
  }
}

export function deposit(player: Player, world: World, amount: number): void {
  player.coin += amount;
  player.deposited += amount;
  world.add(world.metrics.deposited, amount);
}

/** Mends what is worn below the line: gold below Epic, coin from Epic, as the server splits it. */
function mend(player: Player, world: World): void {
  const highTier = world.catalogue.premium.highTierRepairFrom;
  for (const piece of player.gear) {
    if (piece.rarity < 0 || piece.condition >= DANGER.repairBelow) continue;
    const cost = repairCost(piece);
    if (cost <= 0) continue;
    if (piece.rarity < highTier) {
      if (player.gold < cost) continue;
      player.gold -= cost;
      world.add(world.metrics.goldOut.repair, cost);
      piece.condition = 1;
    } else if (player.coin >= cost + player.kind.reserve && world.charge(player, cost, 'repair')) {
      player.coinSpent += cost;
      piece.condition = 1;
    }
  }
}

/** Makes up to two known recipes that would be worth it, paying the fee whatever comes of it. */
function craft(player: Player, world: World, shop: Shop): void {
  const recipes = shop.model.recipes;
  let made = 0;
  for (let index = 0; index < recipes.length && made < 2; index += 1) {
    if (!player.knows(index)) continue;
    const recipe = recipes[index];
    const lines = shop.lines[index];
    if (recipe === undefined || lines === undefined || !holds(player, lines)) continue;
    const slot = shop.outcomeSlot[index] ?? -1;
    let appetite: number;
    if (slot >= 0) {
      const current = effective(player.gear[slot] as Gear);
      const top = Math.max(...recipe.rarityChances.map((chance) => chance.rarity));
      if (power(top) <= current) continue;
      const expected = recipe.rarityChances.reduce(
        (sum, chance) => sum + power(chance.rarity) * chance.share,
        0,
      );
      appetite = player.kind.craftAppetite * (expected > current ? 1 : 0.4);
    } else {
      const supply = shop.outcomeSupply[index] ?? -1;
      appetite = supply >= 0 && (player.supplies[supply] ?? 0) < 2 ? 0.25 : 0.03;
    }
    const chance = chanceOf(world.catalogue, player.books[index] === 1, player.pageCount(index));
    if (!player.rng.chance(appetite * (chance >= 0.65 ? 1 : 0.5))) continue;
    if (world.outcomesLeft(index) < recipe.outcomeCount) {
      world.metrics.outcomesRefused[recipe.tier] =
        (world.metrics.outcomesRefused[recipe.tier] ?? 0) + 1;
      continue;
    }
    const fee = shop.fees[index] ?? 0;
    if (player.coin < fee + player.kind.reserve || !world.charge(player, fee, 'craft')) continue;
    player.coinSpent += fee;
    for (const line of lines) use(player, line);
    made += 1;
    world.add(world.metrics.craftAttempts, 1);
    world.metrics.craftFeesByTier[recipe.tier] =
      (world.metrics.craftFeesByTier[recipe.tier] ?? 0) + fee;
    if (!player.rng.chance(chance) || !world.makeOutcome(index, recipe.outcomeCount)) continue;
    world.add(world.metrics.craftSuccesses, 1);
    world.metrics.craftsByTier[recipe.tier] = (world.metrics.craftsByTier[recipe.tier] ?? 0) + 1;
    player.crafts += 1;
    player.note('craft', world.day);
    if (slot >= 0) wearCrafted(player, world, shop, index, slot);
    else stock(player, world, shop, shop.outcomeSupply[index] ?? -1, recipe.outcomeCount);
  }
}

/** An experiment: three reagents held, one of each, and a fee paid for nothing. */
function experiment(player: Player, world: World, shop: Shop): void {
  if (!player.rng.chance(player.kind.experimentChance)) return;
  const held: number[] = [];
  player.satchel.forEach((count, index) => {
    if (count > 0) held.push(index);
  });
  if (held.length < 3) return;
  const chosen = new Set<number>();
  while (chosen.size < 3) chosen.add(held[player.rng.int(0, held.length - 1)] ?? 0);
  const lines = [...chosen].map((index) => ({
    ingredient: shop.model.reagents[index] ?? '',
    quantity: 1,
  }));
  let fee = world.catalogue.crafting.rules.feeBase;
  for (const line of lines) {
    const rarity = Math.max(0, world.catalogue.items.get(line.ingredient)?.fixedRarity ?? 0);
    fee += world.catalogue.crafting.rules.feePerRarity[rarity] ?? 0;
  }
  fee = Math.max(1, Math.round(fee * world.scenario.craftFeeScale));
  if (player.coin < fee + player.kind.reserve || !world.charge(player, fee, 'experiment')) return;
  player.coinSpent += fee;
  for (const index of chosen) player.satchel[index] = (player.satchel[index] ?? 0) - 1;
  world.add(world.metrics.craftAttempts, 1);
}

/** Rolls what a gear recipe made and wears it if it is better, selling it if not. */
function wearCrafted(player: Player, world: World, shop: Shop, recipe: number, slot: number): void {
  const definition = shop.model.recipes[recipe];
  if (definition === undefined) return;
  let rarity = definition.rarityChances[definition.rarityChances.length - 1]?.rarity ?? 1;
  let roll = player.rng.next();
  for (const chance of definition.rarityChances) {
    roll -= chance.share;
    if (roll <= 0) {
      rarity = chance.rarity;
      break;
    }
  }
  const tier = shop.outcomeTier[recipe] ?? 1;
  const current = player.gear[slot] as Gear;
  if (power(rarity) > effective(current)) {
    if (current.rarity >= 0) {
      world.earnGold(
        player,
        shop.sale(slot, current.tier, current.rarity, current.condition),
        'sales',
      );
    }
    player.gear[slot] = {
      rarity,
      tier,
      quality: shop.quality(rarity),
      condition: 1,
      bound: false,
      insured: false,
      rerolls: 0,
    };
    player.noteStanding(world.day);
  } else {
    world.earnGold(player, shop.sale(slot, tier, rarity, 1), 'sales');
  }
}

/** Adds supplies to the stash up to what is kept, and sells the rest. */
export function stock(
  player: Player,
  world: World,
  shop: Shop,
  index: number,
  count: number,
): void {
  if (index < 0 || count <= 0) return;
  const id = shop.model.supplies[index] ?? '';
  // Arrows for a Ranger and mana draughts for a Mystic are kept as their class uses them.
  const used = keepFound(player, shop, index, count);
  const room = Math.max(0, (SUPPLIES.keep[id] ?? 0) - (player.supplies[index] ?? 0));
  const kept = used > 0 ? used : Math.min(room, count);
  if (used === 0) player.supplies[index] = (player.supplies[index] ?? 0) + kept;
  world.earnGold(player, (count - kept) * (shop.supplyResale[index] ?? 0), 'sales');
}

function holds(
  player: Player,
  lines: readonly { reagent: boolean; index: number; quantity: number }[],
): boolean {
  for (const line of lines) {
    const held = line.reagent ? player.satchel[line.index] : player.trophies[line.index];
    if ((held ?? 0) < line.quantity) return false;
  }
  return true;
}

function use(player: Player, line: { reagent: boolean; index: number; quantity: number }): void {
  const store = line.reagent ? player.satchel : player.trophies;
  store[line.index] = (store[line.index] ?? 0) - line.quantity;
}

/** Takes up to `count` of a supply from the stash. */
function take(player: Player, index: number, count: number): number {
  if (index < 0 || count <= 0) return 0;
  const taken = Math.min(player.supplies[index] ?? 0, count);
  player.supplies[index] = (player.supplies[index] ?? 0) - taken;
  return taken;
}

/** Buys up to `count` of a supply from the quartermaster, as gold allows. */
function buy(player: Player, world: World, shop: Shop, index: number, count: number): number {
  const price = shop.supplyPrice[index] ?? 0;
  if (index < 0 || count <= 0 || price <= 0) return 0;
  const bought = Math.min(count, Math.floor(player.gold / price));
  player.gold -= bought * price;
  world.add(world.metrics.goldOut.store, bought * price);
  return bought;
}

/** The best piece worn that passes `test`, by rarity. */
function best(player: Player, test: (gear: Gear) => boolean): Gear | null {
  let found: Gear | null = null;
  for (const piece of player.gear) {
    if (test(piece) && (found === null || piece.rarity > found.rarity)) found = piece;
  }
  return found;
}
