/**
 * What things cost, and where the currency goes.
 *
 * Ported from the game's own rules so there is one answer rather than two that
 * drift: `item_value.gd`, `condition.gd` and `repair.gd` are the originals, and
 * `pricing.test.ts` checks this against the numbers they produce. The client
 * keeps its copy for showing a quote before the player commits; the server's is
 * the one that decides.
 *
 * **Every sink splits.** Decision 0013 closes the economy loop by burning part
 * of each sink and returning the rest to the treasury, so the only faucet is
 * not a countdown to zero. The split is configuration, as
 * `BLOCKCHAIN_AND_TOKEN_REQUIREMENTS.md` requires, rather than a constant in a
 * handler.
 *
 * **The prices are the game's existing balance numbers, carried over.** What a
 * repair costs *in tokens* is an economic parameter, and the token document
 * requires simulation and owner approval for those before mainnet. Nothing here
 * is a recommendation about that; it is the current game balance expressed in
 * the one currency there now is.
 */

/** Rarity bands, indexed by tier, from `item_value.gd`. */
export const BASE_VALUE = [8, 18, 40, 90, 200, 450, 1000, 2200, 5000, 12000] as const;

/** Fraction of an item's value charged to insure it. */
export const PREMIUM_FRACTION = 0.22;
export const MINIMUM_PREMIUM = 4;

/** Performance of an item at zero condition, from `condition.gd`. */
export const CONDITION_FLOOR = 0.55;

/** Repair, from `repair.gd`. */
export const MINIMUM_WEAR = 0.1;
export const MINIMUM_REPAIR_COST = 3;
export const REPAIR_COST_FRACTION = 0.55;

/** What an item has to be for a price to be put on it. Server-held values, in
 *  9d read from the item's own row - never sent by a client. */
export interface PricedItem {
  readonly rarity: number;
  /** 0 to 1. */
  readonly quality: number;
  /** 0 to 1. */
  readonly condition: number;
}

/** How a sink divides what it takes. */
export interface Split {
  /** Destroyed for good. */
  readonly burn: string;
  /** Returned to the treasury, which is what pays contracts and bounties. */
  readonly treasury: string;
}

export interface SinkPolicy {
  /** Share of every charge that is burned, 0 to 1. The remainder goes to the
   *  treasury. */
  readonly burnShare: number;
}

/**
 * Half burned, half back to the treasury.
 *
 * A starting point, not a finding. The real number wants the simulation the
 * token document asks for; an even split is the least opinionated thing to
 * begin from and is trivial to change because it lives here.
 */
export const DEFAULT_SINK_POLICY: SinkPolicy = { burnShare: 0.5 };

function clamp01(value: number): number {
  return Math.min(1, Math.max(0, value));
}

/** How much of an item still works, from `Condition.performance_multiplier`. */
export function performanceMultiplier(condition: number): number {
  return CONDITION_FLOOR + (1 - CONDITION_FLOOR) * clamp01(condition);
}

function baseFor(rarity: number): number {
  return BASE_VALUE[rarity] ?? BASE_VALUE[0];
}

/**
 * What an item is worth, in whole tokens.
 *
 * One place, because a value the insurer and the marketplace compute
 * differently is an arbitrage a player finds long before anybody else does.
 */
export function marketValue(item: PricedItem): number {
  // The roll spans a band around the base rather than only adding to it, so a
  // poor Legendary really can be worth less than a superb Rare.
  const roll = 0.7 + 0.6 * clamp01(item.quality);
  const wear = performanceMultiplier(item.condition);
  return Math.max(1, Math.round(baseFor(item.rarity) * roll * wear));
}

export function insurancePremium(item: PricedItem): number {
  return Math.max(MINIMUM_PREMIUM, Math.round(marketValue(item) * PREMIUM_FRACTION));
}

/** How much condition an item has lost, 0 to 1. */
export function wearOf(item: PricedItem): number {
  return clamp01(1 - item.condition);
}

export function canRepair(item: PricedItem): boolean {
  return wearOf(item) >= MINIMUM_WEAR;
}

/**
 * What repairing an item costs, or zero if it is not worn enough to bother.
 *
 * Measured against what the item will be worth once mended, so the price
 * tracks the thing being bought rather than the wreck being traded in.
 */
export function repairCost(item: PricedItem): number {
  if (!canRepair(item)) return 0;
  const whole = marketValue(item) / performanceMultiplier(item.condition);
  return Math.max(MINIMUM_REPAIR_COST, Math.round(whole * wearOf(item) * REPAIR_COST_FRACTION));
}

/** Whole tokens as base units. */
export function toBaseUnits(tokens: number, decimals: number): string {
  if (!Number.isInteger(tokens) || tokens < 0) {
    throw new Error(`price must be a whole non-negative number of tokens, got ${tokens}`);
  }
  return String(BigInt(tokens) * 10n ** BigInt(decimals));
}

/**
 * Divides a charge between the fire and the treasury.
 *
 * The remainder goes to the treasury rather than being burned, so the split can
 * never destroy more than was charged. Rounding in favour of the treasury is
 * the conservative direction: burning is irreversible and a rounding error that
 * burns is a rounding error nobody can undo.
 */
export function splitCharge(amount: string, policy: SinkPolicy = DEFAULT_SINK_POLICY): Split {
  const total = BigInt(amount);
  if (total < 0n) throw new Error('cannot split a negative charge');

  const share = clamp01(policy.burnShare);
  // Scaled to an integer percentage of a basis-point grid rather than
  // multiplied as a float, because a float share of 10^27 is not an integer
  // anybody would recognise.
  const basisPoints = BigInt(Math.round(share * 10_000));
  const burn = (total * basisPoints) / 10_000n;
  return { burn: String(burn), treasury: String(total - burn) };
}
