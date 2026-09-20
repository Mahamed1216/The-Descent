/**
 * A seeded random number generator, with named streams.
 *
 * The same discipline as the game's `DeterministicRng`: a stream is derived by
 * name, so arming traps cannot shift what a container held and rolling one
 * corpse's loot cannot depend on which corpse was rolled first.
 *
 * **It deliberately does not reproduce the client's stream.** The server decides
 * what a container held and tells the client, so the two never have to agree on
 * a number. Trying to match them exactly would be two implementations of the
 * same arithmetic that must stay identical forever, which is a cost with no
 * benefit here.
 *
 * What determinism buys is support: a run's loot can be regenerated from its
 * seed to work out what somebody actually got, without keeping every roll.
 */

/** FNV-1a over 64 bits, for turning a stream name into a seed. */
function fnv1a64(text: string): bigint {
  let hash = 0xcbf29ce484222325n;
  const prime = 0x100000001b3n;
  const mask = 0xffffffffffffffffn;
  for (const byte of Buffer.from(text, 'utf8')) {
    hash = ((hash ^ BigInt(byte)) * prime) & mask;
  }
  return hash;
}

export class Rng {
  private state: bigint;

  constructor(seed: bigint | number) {
    // Zero is a fixed point for most generators, so it is nudged rather than
    // left to produce the same number forever.
    const value = BigInt(seed) & 0xffffffffffffffffn;
    this.state = value === 0n ? 0x9e3779b97f4a7c15n : value;
  }

  /** A stream of its own, named. Two names never share a sequence. */
  derive(name: string): Rng {
    return new Rng(this.state ^ fnv1a64(name));
  }

  get seed(): bigint {
    return this.state;
  }

  /** splitmix64: small, fast, and good enough for loot. */
  private next(): bigint {
    const mask = 0xffffffffffffffffn;
    this.state = (this.state + 0x9e3779b97f4a7c15n) & mask;
    let z = this.state;
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & mask;
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & mask;
    return z ^ (z >> 31n);
  }

  /** A float in [0, 1). */
  float(): number {
    // 53 bits, which is every bit a double holds exactly.
    return Number(this.next() >> 11n) / 2 ** 53;
  }

  /** A float in [low, high]. */
  range(low: number, high: number): number {
    return low + (high - low) * this.float();
  }

  /** An integer in [low, high], both ends included. */
  int(low: number, high: number): number {
    if (high <= low) return low;
    return low + Math.floor(this.float() * (high - low + 1));
  }

  /** True with probability `chance`. */
  chance(probability: number): boolean {
    return this.float() < probability;
  }

  /** An index chosen in proportion to `weights`. Returns -1 if none are positive. */
  weightedIndex(weights: readonly number[]): number {
    let total = 0;
    for (const weight of weights) total += Math.max(0, weight);
    if (total <= 0) return -1;

    let roll = this.float() * total;
    for (let index = 0; index < weights.length; index += 1) {
      roll -= Math.max(0, weights[index] ?? 0);
      if (roll <= 0) return index;
    }
    return weights.length - 1;
  }

  /** One of `items`, or undefined when there are none. */
  pick<T>(items: readonly T[]): T | undefined {
    if (items.length === 0) return undefined;
    return items[this.int(0, items.length - 1)];
  }

  /** Fisher-Yates, in place, using this stream rather than a global one. */
  shuffle<T>(items: T[]): T[] {
    for (let index = items.length - 1; index > 0; index -= 1) {
      const swap = this.int(0, index);
      const held = items[index] as T;
      items[index] = items[swap] as T;
      items[swap] = held;
    }
    return items;
  }
}

/** A generator for a run, from the seed the server issued it. */
export function rngForRun(runSeed: bigint | number, stream: string): Rng {
  return new Rng(runSeed).derive(stream);
}
