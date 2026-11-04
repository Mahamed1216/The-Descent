/**
 * Characters (decision 0069, milestone 13a of the Phase 13 plan).
 *
 * An account plays one living character at a time, of a class chosen when it is made. Making one
 * mints the class's kit into the stash, each piece marked with the character (`items.kit_of`), and
 * the kit is given once: a kit piece is used and repaired and nothing more, and the rest of the
 * service refuses it at the market, the store, insurance, binding, re-rolls, dyes, light upgrades
 * and drops for others (see `isKit` callers). A character dies with its delver: every way a run
 * can end in a death or an abandonment ends the living character (`endCharacterIn`), and what is
 * left of its kit is lost. The stash, gold, coin, skulls, the name and the fitted organ are the
 * account's and stay.
 */

import { chargesWhenMade, type Catalogue } from '../content/catalogue.js';
import { inTransaction, type Database, type Transaction } from '../db.js';
import { freeCellFor } from '../runs/stash.js';
import type { Look } from './looks.js';

/** How a kit piece is made: worn, as a first kit should be. Rarity 0 is Worn. */
const KIT_RARITY = 0;

/** How many fallen characters the camp is told of, newest first. */
export const FALLEN_TOLD = 20;

export type CharacterRefusal = 'already_living' | 'unknown_class' | 'not_playable' | 'no_room';

export class CharacterRefused extends Error {
  constructor(readonly code: CharacterRefusal) {
    super(code);
    this.name = 'CharacterRefused';
  }
}

export interface StoredCharacter {
  readonly id: string;
  readonly classId: string;
  readonly look: Record<string, unknown>;
  readonly madeAt: Date;
  readonly diedAt: Date | null;
}

interface CharacterRow {
  id: string;
  class_id: string;
  look: Record<string, unknown>;
  made_at: Date;
  died_at: Date | null;
}

function toCharacter(row: CharacterRow): StoredCharacter {
  return {
    id: row.id,
    classId: row.class_id,
    look: row.look,
    madeAt: row.made_at,
    diedAt: row.died_at,
  };
}

/** A character as the game reads it. */
export function publicCharacter(character: StoredCharacter): Record<string, unknown> {
  return {
    id: character.id,
    classId: character.classId,
    madeAt: Math.floor(character.madeAt.getTime() / 1000),
    look: character.look,
    ...(character.diedAt === null ? {} : { diedAt: Math.floor(character.diedAt.getTime() / 1000) }),
  };
}

/** The account's living character, or null when the next is still to be made. */
export async function livingCharacterOf(
  tx: Transaction | Database,
  accountId: string,
): Promise<StoredCharacter | null> {
  const { rows } = await tx.query<CharacterRow>(
    `SELECT id, class_id, look, made_at, died_at FROM characters
      WHERE account_id = $1 AND died_at IS NULL`,
    [accountId],
  );
  return rows[0] === undefined ? null : toCharacter(rows[0]);
}

/** The account's fallen characters, newest first, as many as the camp is told of. */
export async function fallenOf(
  tx: Transaction | Database,
  accountId: string,
): Promise<StoredCharacter[]> {
  const { rows } = await tx.query<CharacterRow>(
    `SELECT id, class_id, look, made_at, died_at FROM characters
      WHERE account_id = $1 AND died_at IS NOT NULL
      ORDER BY died_at DESC, made_at DESC LIMIT $2`,
    [accountId, FALLEN_TOLD],
  );
  return rows.map(toCharacter);
}

/**
 * Makes a character of `classId` for the account, worn in `look` (decision 0072; already held to
 * the lists by `lookFrom`, and the body's own when not given), and mints its kit into the stash,
 * all or none: a stash without room for the whole kit refuses, and nothing is made.
 */
export async function makeCharacter(
  db: Database,
  catalogue: Catalogue,
  accountId: string,
  classId: string,
  look: Look = {},
): Promise<StoredCharacter> {
  const chosen = catalogue.classes.byId.get(classId);
  if (chosen === undefined) throw new CharacterRefused('unknown_class');
  if (!chosen.playable) throw new CharacterRefused('not_playable');
  return inTransaction(db, async (tx) => {
    // Locked first, so two requests to make a character cannot both find none living.
    await tx.query(`SELECT id FROM accounts WHERE id = $1 FOR UPDATE`, [accountId]);
    if ((await livingCharacterOf(tx, accountId)) !== null) {
      throw new CharacterRefused('already_living');
    }
    const { rows } = await tx.query<CharacterRow>(
      `INSERT INTO characters (account_id, class_id, look) VALUES ($1, $2, $3)
       RETURNING id, class_id, look, made_at, died_at`,
      [accountId, classId, JSON.stringify(look)],
    );
    const character = toCharacter(rows[0]!);
    for (const definition of chosen.kit) {
      const cell = await freeCellFor(tx, catalogue, accountId, definition);
      // Thrown inside the transaction, which takes back the character and every piece placed.
      if (cell === null) throw new CharacterRefused('no_room');
      const base = catalogue.items.get(definition);
      await tx.query(
        `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                            charges_remaining, location, stash_x, stash_y, minted_from, kit_of)
         VALUES ($1, $2, $3, $4, $5, '[]'::jsonb, $6, 'stash', $7, $8, $9, $10)`,
        [
          accountId,
          definition,
          KIT_RARITY,
          catalogue.classes.kitQuality,
          catalogue.classes.kitCondition,
          chargesWhenMade(base),
          cell.x,
          cell.y,
          `kit:${classId}`,
          character.id,
        ],
      );
    }
    await mintKitArrows(tx, catalogue, accountId, classId, character.id);
    return character;
  });
}

/**
 * Ends the account's living character, if it has one, inside `tx`: the run it died in is kept,
 * and what is left of its kit in the stash is lost. Called by every way a run ends in a death or
 * an abandonment, after the run's own items are settled, so a kit piece kept in the safe box goes
 * with the rest. Returns the character that died, or null when none was living.
 */
export async function endCharacterIn(
  tx: Transaction,
  accountId: string,
  runId: string | null,
): Promise<string | null> {
  const { rows } = await tx.query<{ id: string }>(
    `UPDATE characters SET died_at = now(), died_in_run = $2
      WHERE account_id = $1 AND died_at IS NULL
      RETURNING id`,
    [accountId, runId],
  );
  const died = rows[0]?.id ?? null;
  if (died !== null) {
    // Wherever it is: in the stash, still carried, or lying on an instance's floor where the
    // death dropped it, so nobody else can carry a dead character's kit home.
    await tx.query(
      `UPDATE items SET location = 'lost', run_id = NULL, stash_x = NULL, stash_y = NULL,
                          in_safe_box = false, dropped_in = NULL, updated_at = now()
        WHERE kit_of = $1 AND location IN ('stash', 'run', 'floor')`,
      [died],
    );
  }
  return died;
}

/**
 * The kit's arrows (decision 0070): as few bundles as hold the class's count, each whole but the
 * last, common and whole like any arrow and marked with the character like the rest of the kit.
 * The game's `ClassKit`, rule for rule.
 */
async function mintKitArrows(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
  classId: string,
  characterId: string,
): Promise<void> {
  const chosen = catalogue.classes.byId.get(classId);
  const ammo =
    chosen?.ammo === null || chosen === undefined ? undefined : catalogue.items.get(chosen.ammo);
  if (chosen === undefined || ammo === undefined) return;
  const stack = Math.max(1, ammo.stack ?? 1);
  for (let left = chosen.ammoCount; left > 0; left -= stack) {
    const cell = await freeCellFor(tx, catalogue, accountId, ammo.id);
    if (cell === null) throw new CharacterRefused('no_room');
    await tx.query(
      `INSERT INTO items (account_id, definition, rarity, quality, condition, affixes,
                          charges_remaining, location, stash_x, stash_y, minted_from, kit_of)
       VALUES ($1, $2, 1, 0.5, 1, '[]'::jsonb, $3, 'stash', $4, $5, $6, $7)`,
      [accountId, ammo.id, Math.min(left, stack), cell.x, cell.y, `kit:${classId}`, characterId],
    );
  }
}

/** Whether the item with `kitOf` (an `items.kit_of`) is a character's first kit. */
export function isKit(kitOf: string | null | undefined): boolean {
  return kitOf !== null && kitOf !== undefined;
}
