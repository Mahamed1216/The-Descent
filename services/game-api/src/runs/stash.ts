/**
 * Where an item may sit in a stash.
 *
 * The server does not place items. Placement is a user interface problem and
 * `InventoryGrid.place_auto` already solves it well, including the part where
 * a player drags a breastplate somewhere sensible. What the server has to do is
 * refuse a placement that is not real, and that is a fraction of the code.
 *
 * Three things make a placement real:
 *
 * 1. the footprint comes from the server's own copy of the definition, never
 *    from the request, so a client cannot declare a chest piece to be one cell;
 * 2. every cell of that footprint is inside the grid;
 * 3. no cell is shared with anything already there.
 *
 * The database enforces the cheap half of (3) — two items cannot claim the same
 * top-left corner — and cannot enforce the rest, because a footprint spans
 * cells the row does not name. So this runs in the same transaction as the
 * write and takes the lock that makes it true.
 */

import type { Catalogue } from '../content/catalogue.js';
import type { Transaction } from '../db.js';

/** The stash, matching `PlayerProfile.STASH_WIDTH` and `STASH_HEIGHT`. */
export const STASH_WIDTH = 12;
export const STASH_HEIGHT = 10;

export interface Placement {
  readonly itemId: string;
  readonly x: number;
  readonly y: number;
  readonly rotated: boolean;
}

export type PlacementRefusal =
  'unknown_item' | 'not_yours' | 'out_of_bounds' | 'overlaps' | 'duplicate_item';

export class InvalidPlacement extends Error {
  constructor(
    readonly refusal: PlacementRefusal,
    readonly itemId: string,
  ) {
    super(refusal);
    this.name = 'InvalidPlacement';
  }
}

/** The cells an item covers, given its own definition and whether it is turned. */
export function footprintOf(
  catalogue: Catalogue,
  definition: string,
  rotated: boolean,
): { width: number; height: number } {
  const item = catalogue.items.get(definition);
  if (item === undefined) throw new Error(`no definition named ${definition}`);
  const [width, height] = item.gridSize;
  return rotated ? { width: height, height: width } : { width, height };
}

/**
 * Whether every cell of a footprint at (x, y) is on the grid.
 *
 * Checked against the far corner rather than the origin. An origin inside the
 * grid says nothing about a three-wide item placed in the last column, and that
 * is the case a client gets wrong by accident and an attacker gets wrong on
 * purpose.
 */
function fitsOnTheGrid(x: number, y: number, width: number, height: number): boolean {
  if (!Number.isInteger(x) || !Number.isInteger(y)) return false;
  if (x < 0 || y < 0) return false;
  return x + width <= STASH_WIDTH && y + height <= STASH_HEIGHT;
}

function overlaps(
  a: { x: number; y: number; width: number; height: number },
  b: { x: number; y: number; width: number; height: number },
): boolean {
  return a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;
}

interface Occupant {
  readonly itemId: string;
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
}

/**
 * Checks a set of placements against the stash and against each other.
 *
 * Takes a transaction rather than a pool, because the rows it reads have to
 * stay still until the placement is written. Locking them is what stops two
 * requests each finding a free corner and both taking it.
 *
 * `moving` are items already in the stash that this call is about to move; they
 * are ignored when reading what is in the way, because an item cannot overlap
 * the space it is leaving.
 */
export async function validatePlacements(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
  placements: readonly Placement[],
): Promise<void> {
  const seen = new Set<string>();
  for (const placement of placements) {
    if (seen.has(placement.itemId)) {
      throw new InvalidPlacement('duplicate_item', placement.itemId);
    }
    seen.add(placement.itemId);
  }

  const ids = placements.map((placement) => placement.itemId);
  // Locked for the length of the transaction. Everything after this reads a
  // stash that cannot change underneath it.
  const { rows } = await tx.query<{
    id: string;
    definition: string;
    location: string;
    stash_x: number | null;
    stash_y: number | null;
    rotated: boolean;
  }>(
    `SELECT id, definition, location, stash_x, stash_y, rotated FROM items
      WHERE account_id = $1 AND (location = 'stash' OR id = ANY($2::uuid[]))
      FOR UPDATE`,
    [accountId, ids],
  );

  const owned = new Map(rows.map((row) => [row.id, row]));

  // What is already in the way: everything in the stash that this call is not
  // itself moving.
  const occupied: Occupant[] = [];
  for (const row of rows) {
    if (row.location !== 'stash' || seen.has(row.id)) continue;
    if (row.stash_x === null || row.stash_y === null) continue;
    const size = footprintOf(catalogue, row.definition, row.rotated);
    occupied.push({ itemId: row.id, x: row.stash_x, y: row.stash_y, ...size });
  }

  for (const placement of placements) {
    const row = owned.get(placement.itemId);
    // One refusal for "not yours" and "not there" alike. Telling a player which
    // of the two it was confirms that somebody else's item exists.
    if (row === undefined) throw new InvalidPlacement('not_yours', placement.itemId);
    // Nor for one that is theirs but elsewhere: at the market, on a run or in the body. It has no
    // place in the stash to be given, and was once accepted and counted as moved when it was not.
    if (row.location !== 'stash') throw new InvalidPlacement('not_yours', placement.itemId);

    let size: { width: number; height: number };
    try {
      size = footprintOf(catalogue, row.definition, placement.rotated);
    } catch {
      throw new InvalidPlacement('unknown_item', placement.itemId);
    }

    if (!fitsOnTheGrid(placement.x, placement.y, size.width, size.height)) {
      throw new InvalidPlacement('out_of_bounds', placement.itemId);
    }

    const candidate = { x: placement.x, y: placement.y, ...size };
    for (const other of occupied) {
      if (overlaps(candidate, other)) {
        throw new InvalidPlacement('overlaps', placement.itemId);
      }
    }
    // Added as it is accepted, so two placements in one request are checked
    // against one another as well as against what was already there.
    occupied.push({ itemId: placement.itemId, ...candidate });
  }
}

/**
 * The first free corner a footprint fits in, scanning rows then columns.
 *
 * The server's own placement, used only where there is nobody to ask: loot
 * banked by settlement has to land somewhere, and a player who died is not at
 * the keyboard arranging it. The same order `InventoryGrid.place_auto` uses, so
 * a stash the server filled looks like one the player filled.
 *
 * Returns null when the stash is full, which settlement reports rather than
 * quietly dropping the item.
 */
export function firstFreeCell(
  occupied: readonly Occupant[],
  width: number,
  height: number,
): { x: number; y: number } | null {
  for (let y = 0; y + height <= STASH_HEIGHT; y += 1) {
    for (let x = 0; x + width <= STASH_WIDTH; x += 1) {
      const candidate = { x, y, width, height };
      if (!occupied.some((other) => overlaps(candidate, other))) return { x, y };
    }
  }
  return null;
}

/**
 * The first place in an account's stash where a new `definition` fits, upright, or null for a
 * full stash. Read inside the transaction that places it.
 */
export async function freeCellFor(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
  definition: string,
): Promise<{ x: number; y: number } | null> {
  const { rows } = await tx.query<{
    id: string;
    definition: string;
    stash_x: number;
    stash_y: number;
    rotated: boolean;
  }>(
    `SELECT id, definition, stash_x, stash_y, rotated FROM items
      WHERE account_id = $1 AND location = 'stash'`,
    [accountId],
  );
  const occupied: Occupant[] = rows.map((row) => ({
    itemId: row.id,
    x: row.stash_x,
    y: row.stash_y,
    ...footprintOf(catalogue, row.definition, row.rotated),
  }));
  const size = footprintOf(catalogue, definition, false);
  return firstFreeCell(occupied, size.width, size.height);
}

export type { Occupant };
