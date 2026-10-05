/**
 * A run's seeds, and the size a floor's budget had before floors were declared.
 *
 * What each loot source holds used to be derived here from the run's seed, with every
 * container an urn and every body a catacomb skeleton. Floors are declared now and claimed in
 * `floors.ts` (decision 0036); what is left here is minting the seeds a run is issued.
 */

import { randomBytes } from 'node:crypto';
import type { Biome } from '../content/catalogue.js';

/** How many sources a floor of this biome has: one per container, one per creature. */
export function manifestSize(biome: Biome): number {
  return biome.containerCount + biome.enemyCount;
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
