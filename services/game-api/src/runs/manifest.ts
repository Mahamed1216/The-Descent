/**
 * What a run's loot sources hold.
 *
 * The manifest is **derived, never stored**. Index four of run X is the same
 * items whenever it is asked for, because it comes from the run's own seed, so
 * a claim is safe to repeat and nothing has to be written down in advance.
 *
 * Three properties fall out of that, and they are the whole reason loot works
 * this way rather than by the server reproducing the dungeon:
 *
 * 1. **Cheating cannot improve the loot.** The client picks which index to
 *    claim and cannot see what any index holds, so the order buys it nothing.
 *    Claiming every source the instant a run starts yields exactly what playing
 *    properly would have yielded, only sooner.
 * 2. **The floor's budget is the cap.** A run has `manifest_size` sources and
 *    no more, taken from the biome when the run started.
 * 3. **No second implementation of the dungeon.** The server never needs to
 *    know where a room is, only how many sources a floor of this kind has.
 *
 * What it does *not* stop is a client claiming a container it never walked to.
 * That needs the simulation to be server-side, which is Phase 11.
 */

import { randomBytes } from 'node:crypto';
import type { Biome, Catalogue } from '../content/catalogue.js';
import { Rng } from '../content/rng.js';
import { rollLoot, type RolledItem } from '../items/roll.js';

/**
 * Which loot table each kind of creature draws from.
 *
 * Weighted so a floor is mostly the weak thing and occasionally the dangerous
 * one, which is what makes meeting a hulk worth something. The server decides
 * this rather than the client, because otherwise "I killed a hulk" is a
 * sentence a client could say about every urn it opened.
 */
const CREATURE_TABLES: readonly { table: string; weight: number }[] = [
  { table: 'rattler_loot', weight: 5 },
  { table: 'warrior_loot', weight: 3 },
  { table: 'hulk_loot', weight: 1 },
];

/** What a container holds. */
const CONTAINER_TABLE = 'urn_loot';

export interface LootSource {
  readonly index: number;
  /** 'container' or 'creature'. For the response, and for support. */
  readonly kind: 'container' | 'creature';
  readonly table: string;
}

/** How many sources a floor of this biome has: one per container, one per creature. */
export function manifestSize(biome: Biome): number {
  return biome.containerCount + biome.enemyCount;
}

/**
 * Which source an index is.
 *
 * Containers come first and creatures after, which is an arbitrary but fixed
 * arrangement: the client cannot see it, so the only thing that matters is that
 * it is the same every time the same run is asked.
 */
export function sourceAt(biome: Biome, seed: bigint, index: number): LootSource {
  if (index < 0 || index >= manifestSize(biome)) {
    throw new RangeError(`claim ${index} is past this run's ${manifestSize(biome)} sources`);
  }

  if (index < biome.containerCount) {
    return { index, kind: 'container', table: CONTAINER_TABLE };
  }

  // Which creature this one was, decided by the run's seed rather than by
  // anything the client says it fought.
  const rng = new Rng(seed).derive(`creature:${index}`);
  const chosen = rng.weightedIndex(CREATURE_TABLES.map((entry) => entry.weight));
  const table = CREATURE_TABLES[chosen < 0 ? 0 : chosen];
  if (table === undefined) throw new Error('no creature loot tables are configured');
  return { index, kind: 'creature', table: table.table };
}

/**
 * What the source at `index` holds.
 *
 * Pure: the same run, depth and index always produce the same items. Nothing
 * here reads the database, so a claim can be rolled and then written in one
 * transaction, and a support question about what somebody got is answered by
 * calling this again rather than by having kept a copy.
 */
export function lootAt(
  catalogue: Catalogue,
  biome: Biome,
  seed: bigint,
  depth: number,
  index: number,
): { source: LootSource; items: RolledItem[] } {
  const source = sourceAt(biome, seed, index);
  // Derived per index, so claiming source three cannot change what source four
  // holds - the same discipline the game's own named streams keep.
  const rng = new Rng(seed).derive(`loot:${depth}:${index}`);
  return { source, items: rollLoot(catalogue, source.table, depth, rng) };
}

/**
 * A fresh run seed. Server-issued, and never taken from a request.
 *
 * From `randomBytes` rather than `Math.random`, which is predictable from a
 * handful of observed outputs. Predicting a seed would not let anybody change
 * what a floor holds - the budget still caps it - but it would let them know
 * before opening anything, and a value the service decides should not be
 * guessable on principle.
 */
export function mintRunSeed(): bigint {
  // 62 bits: comfortably inside a signed bigint column, and far more than
  // anybody is enumerating in search of a good floor.
  return randomBytes(8).readBigUInt64BE() >> 2n;
}
