/**
 * Looks (decision 0072, milestone 13d of the Phase 13 plan).
 *
 * A character is worn in a look: its class body's cloth, leather, metal and skin, each a choice
 * from a fixed list the game ships (`classes.json` "looks"), nought for the body's own colour. The
 * service keeps a look as those four small numbers and refuses any outside the lists, so nobody is
 * drawn to others in a colour the game does not offer. A character keeps the look it was made in
 * (`characters.look`), and an account keeps up to five looks by name to wear on the next one.
 */

import type { LookRules } from '../content/catalogue.js';
import { inTransaction, type Database } from '../db.js';

/** A look as the service keeps it: each part's choice. */
export type Look = Readonly<Record<string, number>>;

export interface SavedLook {
  readonly name: string;
  readonly look: Look;
  readonly savedAt: Date;
}

export type LookRefusal = 'too_many_looks';

export class LookRefused extends Error {
  constructor(readonly code: LookRefusal) {
    super(code);
    this.name = 'LookRefused';
  }
}

/** What a look's name may be once trimmed and single spaced: letters, digits, apostrophes and
 *  hyphens, in words one space apart (as migration 0028 checks). */
const NAME_SHAPE = /^[A-Za-z0-9'-]+( [A-Za-z0-9'-]+)*$/;

/**
 * `raw` as a look the service keeps: every part on its list as a whole number, a part left out
 * being the body's own. Anything else, a key that is not a part among them, is null: refused
 * whole, never quietly mended, so a game sending a colour it does not offer is told so.
 */
export function lookFrom(rules: LookRules, raw: unknown): Look | null {
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const given = raw as Record<string, unknown>;
  for (const key of Object.keys(given)) {
    if (!rules.parts.has(key)) return null;
  }
  const look: Record<string, number> = {};
  for (const [part, count] of rules.parts) {
    const value = given[part] ?? 0;
    if (typeof value !== 'number' || !Number.isInteger(value) || value < 0 || value >= count) {
      return null;
    }
    look[part] = value;
  }
  return look;
}

/** `raw` as a look's name, trimmed and single spaced as the game keeps one, or null when that is
 *  empty, longer than a name may be, or holds anything else. */
export function lookNameFrom(rules: LookRules, raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const name = raw.trim().split(/ +/).join(' ');
  if (name.length === 0 || name.length > rules.longestName || !NAME_SHAPE.test(name)) return null;
  return name;
}

/** The account's saved looks, in the order they were first saved. */
export async function savedLooksOf(db: Database, accountId: string): Promise<SavedLook[]> {
  const { rows } = await db.query<{ name: string; look: Look; saved_at: Date }>(
    `SELECT name, look, saved_at FROM saved_looks WHERE account_id = $1
      ORDER BY saved_at, name`,
    [accountId],
  );
  return rows.map((row) => ({ name: row.name, look: row.look, savedAt: row.saved_at }));
}

/**
 * Keeps `look` as `name` for the account: replacing a look of that name, when it keeps its place,
 * or added when the account keeps fewer than it may. A look past the most is refused rather than
 * pushing an older one out unasked.
 */
export async function saveLook(
  db: Database,
  rules: LookRules,
  accountId: string,
  name: string,
  look: Look,
): Promise<SavedLook> {
  return inTransaction(db, async (tx) => {
    // Locked first, so two saves at once cannot both find room for one more.
    await tx.query(`SELECT id FROM accounts WHERE id = $1 FOR UPDATE`, [accountId]);
    const replaced = await tx.query<{ saved_at: Date }>(
      `UPDATE saved_looks SET look = $3 WHERE account_id = $1 AND name = $2 RETURNING saved_at`,
      [accountId, name, JSON.stringify(look)],
    );
    if (replaced.rows[0] !== undefined) {
      return { name, look, savedAt: replaced.rows[0].saved_at };
    }
    const { rows } = await tx.query<{ kept: string }>(
      `SELECT count(*) AS kept FROM saved_looks WHERE account_id = $1`,
      [accountId],
    );
    if (Number(rows[0]?.kept ?? 0) >= rules.mostSaved) throw new LookRefused('too_many_looks');
    const added = await tx.query<{ saved_at: Date }>(
      `INSERT INTO saved_looks (account_id, name, look) VALUES ($1, $2, $3) RETURNING saved_at`,
      [accountId, name, JSON.stringify(look)],
    );
    return { name, look, savedAt: added.rows[0]!.saved_at };
  });
}

/** Forgets the account's look kept as `name`. Whether there was one. */
export async function forgetLook(db: Database, accountId: string, name: string): Promise<boolean> {
  const { rowCount } = await db.query(
    `DELETE FROM saved_looks WHERE account_id = $1 AND name = $2`,
    [accountId, name],
  );
  return (rowCount ?? 0) > 0;
}

/** A saved look as the game reads it. */
export function publicLook(saved: SavedLook): Record<string, unknown> {
  return {
    name: saved.name,
    look: saved.look,
    savedAt: Math.floor(saved.savedAt.getTime() / 1000),
  };
}
