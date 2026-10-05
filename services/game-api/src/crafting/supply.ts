/**
 * The fixed number of the rarer things: recipe books, their torn pages, and what the rarest
 * recipes make. Decision 0039.
 *
 * Each has a key (`book:<recipe>`, `page:<recipe>:<n>`, `craft:<recipe>`) and a cap, and the
 * database refuses a count past the cap, so no handler, however wrong, can mint one more. A
 * copy minted is numbered: the count after it is its serial, the seventh copy of twenty-five.
 */

import type { Transaction } from '../db.js';
import type { Recipe } from '../content/catalogue.js';

/** Mints one more of `key`, capped at `cap`. Its serial, or null when none are left. */
export async function mintCopy(tx: Transaction, key: string, cap: number): Promise<number | null> {
  // The row is made on first use. A cap already recorded is kept: shrinking it below what has
  // been minted is not something a content change may do.
  await tx.query(
    `INSERT INTO item_supply (key, cap) VALUES ($1, $2) ON CONFLICT (key) DO NOTHING`,
    [key, cap],
  );
  const { rows } = await tx.query<{ minted: number }>(
    `UPDATE item_supply SET minted = minted + 1, updated_at = now()
      WHERE key = $1 AND minted < cap
      RETURNING minted`,
    [key],
  );
  return rows[0]?.minted ?? null;
}

/** How many of `key` have been minted, and of how many. */
export async function supplyOf(
  tx: Transaction,
  key: string,
): Promise<{ minted: number; cap: number } | null> {
  const { rows } = await tx.query<{ minted: number; cap: number }>(
    `SELECT minted, cap FROM item_supply WHERE key = $1`,
    [key],
  );
  return rows[0] ?? null;
}

export function bookKey(recipe: Recipe): string {
  return `book:${recipe.id}`;
}

export function pageKey(recipe: Recipe, page: number): string {
  return `page:${recipe.id}:${page}`;
}

export function craftKey(recipe: Recipe): string {
  return `craft:${recipe.id}`;
}

/**
 * Mints the book or page a library roll found, within its recipe's caps. An exhausted book
 * gives way to one of its pages, if any of that page are left; an exhausted page to nothing.
 * The item id and its serial (null for an uncapped recipe), or null for nothing.
 */
export async function mintFind(
  tx: Transaction,
  recipe: Recipe,
  found: { item: string; isBook: boolean },
  fallbackPage: number,
): Promise<{ item: string; serial: number | null } | null> {
  if (found.isBook) {
    if (recipe.bookCap <= 0) return { item: found.item, serial: null };
    const serial = await mintCopy(tx, bookKey(recipe), recipe.bookCap);
    if (serial !== null) return { item: found.item, serial };
    return mintPage(tx, recipe, fallbackPage);
  }
  const page = recipe.pages.indexOf(found.item) + 1;
  return mintPage(tx, recipe, page > 0 ? page : fallbackPage);
}

async function mintPage(
  tx: Transaction,
  recipe: Recipe,
  page: number,
): Promise<{ item: string; serial: number | null } | null> {
  const item = recipe.pages[page - 1];
  if (item === undefined) return null;
  if (recipe.pageCap <= 0) return { item, serial: null };
  const serial = await mintCopy(tx, pageKey(recipe, page), recipe.pageCap);
  return serial === null ? null : { item, serial };
}
