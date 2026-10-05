/**
 * A small, fast, seeded generator for the economy simulation. Decision 0041.
 *
 * The server's own `Rng` is splitmix64 over BigInt, which is exact and slow; the simulation
 * makes hundreds of millions of draws, so it uses sfc32 over 32-bit integers instead. Loot
 * itself is still drawn through the server's functions (see `outcomes.ts`); this only chooses
 * among the outcomes they produced, and what simulated players do.
 */
export class FastRng {
  private a: number;
  private b: number;
  private c: number;
  private d: number;

  constructor(seed: number) {
    this.a = 0x9e3779b9;
    this.b = 0x243f6a88;
    this.c = 0xb7e15162;
    this.d = seed >>> 0;
    for (let warm = 0; warm < 16; warm += 1) this.next();
  }

  /** A float in [0, 1). */
  next(): number {
    this.a >>>= 0;
    this.b >>>= 0;
    this.c >>>= 0;
    this.d >>>= 0;
    let t = (this.a + this.b) | 0;
    this.a = this.b ^ (this.b >>> 9);
    this.b = (this.c + (this.c << 3)) | 0;
    this.c = (this.c << 21) | (this.c >>> 11);
    this.d = (this.d + 1) | 0;
    t = (t + this.d) | 0;
    this.c = (this.c + t) | 0;
    return (t >>> 0) / 4294967296;
  }

  /** An integer in [low, high], both ends included. */
  int(low: number, high: number): number {
    if (high <= low) return low;
    return low + Math.floor(this.next() * (high - low + 1));
  }

  chance(probability: number): boolean {
    return this.next() < probability;
  }

  /** One of `items`, or undefined for none. */
  pick<T>(items: readonly T[]): T | undefined {
    if (items.length === 0) return undefined;
    return items[Math.floor(this.next() * items.length)];
  }

  /** An index chosen in proportion to `weights`, or -1 when none is positive. */
  weighted(weights: readonly number[]): number {
    let total = 0;
    for (const weight of weights) total += Math.max(0, weight);
    if (total <= 0) return -1;
    let roll = this.next() * total;
    for (let index = 0; index < weights.length; index += 1) {
      roll -= Math.max(0, weights[index] ?? 0);
      if (roll <= 0) return index;
    }
    return weights.length - 1;
  }

  /** A number drawn around `mean`, spread by `spread` either side, never below `floor`. */
  around(mean: number, spread: number, floor = 0): number {
    return Math.max(floor, mean + (this.next() * 2 - 1) * spread);
  }

  /** A standard normal draw, by Box and Muller. */
  normal(): number {
    const u = Math.max(this.next(), 1e-12);
    return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * this.next());
  }

  /**
   * How many of something turned up, when `mean` is expected: Poisson, by inversion for a small
   * mean and by the normal approximation for a large one, where the two agree closely.
   */
  poisson(mean: number): number {
    if (!(mean > 0)) return 0;
    if (mean > 40) return Math.max(0, Math.round(mean + Math.sqrt(mean) * this.normal()));
    const roll = this.next();
    let term = Math.exp(-mean);
    let total = term;
    let count = 0;
    while (roll > total && count < 400) {
      count += 1;
      term *= mean / count;
      total += term;
    }
    return count;
  }

  /** Fisher and Yates, in place. */
  shuffle<T>(items: T[]): T[] {
    for (let index = items.length - 1; index > 0; index -= 1) {
      const swap = this.int(0, index);
      const held = items[index] as T;
      items[index] = items[swap] as T;
      items[swap] = held;
    }
    return items;
  }

  /** The chance that at least one of something turned up, when `mean` is expected. */
  any(mean: number): boolean {
    return mean > 0 && this.next() < 1 - Math.exp(-mean);
  }

  /** A stream of its own, for one player or one day, so adding draws elsewhere moves nothing. */
  fork(salt: number): FastRng {
    return new FastRng((Math.imul(this.d ^ salt, 0x45d9f3b) ^ (salt * 2654435761)) >>> 0);
  }
}
