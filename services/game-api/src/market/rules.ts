/**
 * The Night Market's rules: what a sale pays, how long a listing lasts, how far a bid must
 * climb. Decision 0043.
 *
 * The owner set the fee and its split: a sale pays 5%, half burnt and half to the treasury. The
 * rest are engineering's defaults, chosen to make the market hard to clog and hard to snipe,
 * and kept here so changing one is one line.
 */

/** What a sale pays, in basis points of the price: 5%. The seller pays it from the price. */
export const FEE_BASIS_POINTS = 500n;

/** How much of the fee is burnt, in basis points: half. The rest goes to the treasury. */
export const FEE_BURN_BASIS_POINTS = 5_000n;

/** Whole tokens: the least and the most anything may be listed or bid at. */
export const LEAST_PRICE = 1;
export const MOST_PRICE = 10_000_000;

/** How long a listing may last, in hours. */
export const DURATIONS: readonly number[] = [24, 48, 72];

/** The most listings one account may have open at once. */
export const MOST_OPEN_LISTINGS = 20;

/** A bid must beat the highest by this share of it, and by a whole token at the least. */
export const BID_STEP = 0.05;

/** A bid this close to the end pushes the end back this far, so a last-second bid cannot win
 *  unanswered. */
export const SNIPE_WINDOW_MS = 5 * 60 * 1000;

/** How far back a kind of item's price history reaches, in days, and how many sales it lists. */
export const PRICE_DAYS = 30;
export const PRICE_RECENT = 20;

/** What a sale at `price` whole tokens moves, in base units. */
export interface Split {
  readonly price: bigint;
  readonly fee: bigint;
  readonly burnt: bigint;
  readonly toTreasury: bigint;
  readonly toSeller: bigint;
}

/**
 * How a sale's price divides. In base units throughout, so nothing rounds away: the burn is
 * rounded down and the treasury takes the remainder, the conservative direction, as every
 * other sink does.
 */
export function splitSale(priceTokens: number, decimals: number): Split {
  const price = BigInt(priceTokens) * 10n ** BigInt(decimals);
  const fee = (price * FEE_BASIS_POINTS) / 10_000n;
  const burnt = (fee * FEE_BURN_BASIS_POINTS) / 10_000n;
  return { price, fee, burnt, toTreasury: fee - burnt, toSeller: price - fee };
}

/** The least the next bid may be, in whole tokens. */
export function leastNextBid(startBid: number, highBid: number | null): number {
  if (highBid === null) return startBid;
  return highBid + Math.max(1, Math.ceil(highBid * BID_STEP));
}

/** Whether `price` is a whole number of tokens the market accepts. */
export function isPrice(price: unknown): price is number {
  return (
    typeof price === 'number' &&
    Number.isInteger(price) &&
    price >= LEAST_PRICE &&
    price <= MOST_PRICE
  );
}
