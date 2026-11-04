/**
 * Classes in the simulation (decision 0073): every character made of a class, given its kit once,
 * and the arrows a Ranger looses and the mana draughts a Mystic drinks bought from the
 * quartermaster like any supply.
 *
 * The kit is the service's own (`classes.json`, decisions 0069 and 0070): worn pieces of the
 * kit's quality and condition, worn straight away in a slot that holds nothing better, never sold
 * and never insured, and lost with the character. What a class does to a run's chances is assumed
 * to be nothing: the duel table (decision 0073) is where classes are weighed against each other,
 * and the floors are no kinder to one than another until playtests say otherwise.
 */

import { LIGHT_SLOT } from './loot_model.js';
import type { Player, Shop } from './player.js';
import { CLASS_NAMES, CLASS_PLAY, type ClassName } from './scenario.js';
import type { World } from './world.js';

/** What a run takes down for its class: arrows and mana draughts. */
export interface ClassKit {
  arrows: number;
  manaDraughts: number;
}

/** What one class came to, over every character made of it. */
export interface ClassTally {
  characters: number;
  runs: number;
  deaths: number;
  goldEarned: number;
  /** Gold spent on arrows or mana draughts, and how many of each were bought. */
  supplyGold: number;
  arrowsBought: number;
  manaDraughtsBought: number;
}

export function emptyTally(): ClassTally {
  return {
    characters: 0,
    runs: 0,
    deaths: 0,
    goldEarned: 0,
    supplyGold: 0,
    arrowsBought: 0,
    manaDraughtsBought: 0,
  };
}

/**
 * Makes the player's next character: the class they played before again, as often as players
 * keep to one, or one drawn by how many play each; and its kit, given once.
 */
export function makeCharacter(player: Player, shop: Shop): void {
  const keep = player.classId !== null && player.rng.chance(CLASS_PLAY.loyalty);
  const chosen: ClassName = keep
    ? (player.classId as ClassName)
    : (CLASS_NAMES[
        player.rng.weighted(CLASS_NAMES.map((name) => CLASS_PLAY.shares[name]))
      ] as ClassName);
  player.classId = chosen;
  player.tally(chosen).characters += 1;
  const kit = shop.kits.get(chosen);
  if (kit === undefined) return;
  for (const piece of kit.pieces) {
    if (piece.slot === LIGHT_SLOT) continue;
    const worn = player.gear[piece.slot];
    // A slot holding something better keeps it: a bound piece sent home, or one insured.
    if (worn !== undefined && worn.rarity > 0) continue;
    player.gear[piece.slot] = {
      rarity: 0,
      tier: piece.tier,
      quality: shop.catalogue.classes.kitQuality,
      condition: shop.catalogue.classes.kitCondition,
      bound: false,
      insured: false,
      rerolls: 0,
      kit: true,
    };
  }
  player.arrows += kit.arrows;
  if (shop.manaDraught >= 0) {
    player.supplies[shop.manaDraught] = (player.supplies[shop.manaDraught] ?? 0) + kit.manaDraughts;
  }
}

/** Takes down what a run to `target` needs for the player's class, bought when the stash is short. */
export function prepareClass(player: Player, world: World, shop: Shop, target: number): ClassKit {
  const kit: ClassKit = { arrows: 0, manaDraughts: 0 };
  if (player.classId === 'ranger') {
    const wanted = Math.ceil(CLASS_PLAY.arrowsPerFloor * target);
    while (player.arrows < wanted && shop.arrowPrice > 0 && player.gold >= shop.arrowPrice) {
      spend(player, world, shop.arrowPrice);
      player.arrows += shop.arrowStack;
      player.tally('ranger').arrowsBought += shop.arrowStack;
    }
    kit.arrows = Math.min(player.arrows, wanted);
    player.arrows -= kit.arrows;
  } else if (player.classId === 'mystic' && shop.manaDraught >= 0) {
    const wanted = Math.ceil(CLASS_PLAY.manaDraughtsPerFloor * target);
    const held = player.supplies[shop.manaDraught] ?? 0;
    let short = Math.max(0, wanted - held);
    while (short > 0 && shop.manaDraughtPrice > 0 && player.gold >= shop.manaDraughtPrice) {
      spend(player, world, shop.manaDraughtPrice);
      player.supplies[shop.manaDraught] = (player.supplies[shop.manaDraught] ?? 0) + 1;
      player.tally('mystic').manaDraughtsBought += 1;
      short -= 1;
    }
    kit.manaDraughts = Math.min(player.supplies[shop.manaDraught] ?? 0, wanted);
    player.supplies[shop.manaDraught] = (player.supplies[shop.manaDraught] ?? 0) - kit.manaDraughts;
  }
  return kit;
}

/** Settles what was taken down: loosed and lost, drunk, or everything with a death. */
export function settleClass(
  player: Player,
  shop: Shop,
  kit: ClassKit,
  floors: number,
  died: boolean,
): void {
  if (died) return;
  const lost = Math.min(
    kit.arrows,
    player.rng.poisson(CLASS_PLAY.arrowsPerFloor * (1 - CLASS_PLAY.arrowsRecovered) * floors),
  );
  player.arrows += kit.arrows - lost;
  const drunk = Math.min(
    kit.manaDraughts,
    player.rng.poisson(CLASS_PLAY.manaDraughtsPerFloor * floors),
  );
  if (shop.manaDraught >= 0) {
    player.supplies[shop.manaDraught] =
      (player.supplies[shop.manaDraught] ?? 0) + kit.manaDraughts - drunk;
  }
}

/**
 * Keeps what a class uses of a supply found: bundles of arrows for a Ranger, mana draughts for a
 * Mystic, each up to what is kept. Answers how many of the `count` found were kept; the rest are
 * sold as anyone would.
 */
export function keepFound(player: Player, shop: Shop, index: number, count: number): number {
  if (index === shop.arrowsIndex && player.classId === 'ranger') {
    const room = Math.max(0, CLASS_PLAY.keepArrows - player.arrows);
    const kept = Math.min(count, Math.ceil(room / CLASS_PLAY.arrowsPerFoundBundle));
    player.arrows += kept * CLASS_PLAY.arrowsPerFoundBundle;
    return kept;
  }
  if (index === shop.manaDraught && player.classId === 'mystic') {
    const room = Math.max(0, CLASS_PLAY.keepManaDraughts - (player.supplies[index] ?? 0));
    const kept = Math.min(count, room);
    player.supplies[index] = (player.supplies[index] ?? 0) + kept;
    return kept;
  }
  return 0;
}

function spend(player: Player, world: World, price: number): void {
  player.gold -= price;
  world.add(world.metrics.goldOut.store, price);
  if (player.classId !== null) player.tally(player.classId).supplyGold += price;
}
