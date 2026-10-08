/**
 * Usernames (decision 0052, milestone 11a of the Phase 11 plan): the name other players see on
 * nameplates, the party's health bars, invites and chat.
 *
 * **The rules.**
 * - **Shape:** 3 to 16 letters, digits or underscores, starting with a letter.
 * - **Unique, ignoring case:** the database's index decides between two players asking at once.
 * - **Nobody passes for anybody:**
 *   - a word reserved for the game's staff and partners may not begin or end a name;
 *   - nothing that reads as a wallet address is allowed;
 *   - a name given up stays held for 30 days, so it cannot be taken the moment its owner moves on.
 * - **Nothing offensive:** words in `content/names.json`, read with digits standing in for the
 *   letters they imitate.
 * - **Changes:** the first name is free, and so is one change of it; after that a name may change
 *   once every 30 days. These are the owner's placeholders.
 *
 * A name is the player's own: it is never taken from a request unchecked, and it is never a
 * wallet address or anything that could be mistaken for one.
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { inTransaction, type Database } from '../db.js';

export const USERNAME_RULES = {
  /** Days between changes, after the first free change. */
  changeEveryDays: 30,
  /** Days a name stays held after its owner gives it up. */
  heldForDays: 30,
} as const;

/** Letters, digits and underscores; a letter first; 3 to 16 in all. */
const SHAPE = /^[A-Za-z][A-Za-z0-9_]{2,15}$/;

/** Reads as a wallet address: a letter O standing in for the zero, an x, then hex digits. */
const ADDRESS_LIKE = /^ox[0-9a-f]{4,}/i;

export type UsernameRefusal =
  | 'bad_shape'
  | 'reserved'
  | 'offensive'
  | 'looks_like_address'
  | 'taken'
  | 'recently_used'
  | 'too_soon';

export class UsernameRefused extends Error {
  constructor(
    readonly code: UsernameRefusal,
    readonly until: Date | null = null,
  ) {
    super(code);
  }
}

interface NameLists {
  readonly reserved: readonly string[];
  readonly reservedWhole: readonly string[];
  readonly offensive: readonly string[];
  readonly offensiveWhole: readonly string[];
}

const LISTS_PATH = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  '..',
  'content',
  'names.json',
);

function loadLists(): NameLists {
  const parsed = JSON.parse(readFileSync(LISTS_PATH, 'utf8')) as Record<string, unknown>;
  const words = (key: string): string[] => {
    const value = parsed[key];
    if (!Array.isArray(value) || value.some((word) => typeof word !== 'string')) {
      throw new Error(`names.json: ${key} must be a list of words`);
    }
    return value.map((word) => normalised(word as string));
  };
  return {
    reserved: words('reserved'),
    reservedWhole: words('reserved_whole'),
    offensive: words('offensive'),
    offensiveWhole: words('offensive_whole'),
  };
}

/** Lower case, with the digits that stand in for letters read as those letters. */
function normalised(text: string): string {
  const stands: Record<string, string> = {
    '0': 'o',
    '1': 'i',
    '3': 'e',
    '4': 'a',
    '5': 's',
    '7': 't',
    '8': 'b',
    '9': 'g',
  };
  return text.toLowerCase().replace(/[01345789]/g, (digit) => stands[digit] ?? digit);
}

let lists: NameLists | null = null;

/**
 * The words no name may hold anywhere, and those it may not hold as a whole word, normalised: what
 * chat filters too (decision 0057).
 */
export function offensiveWords(): {
  offensive: readonly string[];
  offensiveWhole: readonly string[];
} {
  lists ??= loadLists();
  return { offensive: lists.offensive, offensiveWhole: lists.offensiveWhole };
}

/** Why `name` may not be anybody's, or null when it may. Does not ask who holds it. */
export function refusalOf(name: string): UsernameRefusal | null {
  if (!SHAPE.test(name)) return 'bad_shape';
  if (ADDRESS_LIKE.test(name)) return 'looks_like_address';
  lists ??= loadLists();
  const read = normalised(name);
  const joined = read.replace(/_/g, '');
  const words = read.split('_').filter((word) => word !== '');
  const whole = (list: readonly string[]) =>
    list.some((word) => joined === word || words.includes(word));
  if (lists.offensive.some((word) => joined.includes(word)) || whole(lists.offensiveWhole)) {
    return 'offensive';
  }
  const reserved = lists.reserved.some(
    (word) => joined.startsWith(word) || joined.endsWith(word) || words.includes(word),
  );
  if (reserved || whole(lists.reservedWhole)) return 'reserved';
  return null;
}

function addDays(at: Date, days: number): Date {
  return new Date(at.getTime() + days * 86_400_000);
}

/**
 * Gives the account `name`. Asked again with the name it already has, it changes nothing.
 * Answers the name now held.
 */
export async function chooseUsername(
  db: Database,
  accountId: string,
  name: string,
): Promise<{ username: string; changed: boolean }> {
  const refusal = refusalOf(name);
  if (refusal !== null) throw new UsernameRefused(refusal);

  return inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{ username: string | null; username_changed_at: Date | null }>(
      'SELECT username, username_changed_at FROM accounts WHERE id = $1 FOR UPDATE',
      [accountId],
    );
    const account = rows[0];
    if (account === undefined) throw new Error(`no such account ${accountId}`);
    if (account.username === name) return { username: name, changed: false };

    if (account.username !== null && account.username_changed_at !== null) {
      const { rows: had } = await tx.query<{ n: number }>(
        'SELECT count(*)::int AS n FROM username_history WHERE account_id = $1',
        [accountId],
      );
      // The first name and one change of it are free; after that, once every 30 days.
      const until = addDays(account.username_changed_at, USERNAME_RULES.changeEveryDays);
      if ((had[0]?.n ?? 0) >= 2 && until.getTime() > Date.now()) {
        throw new UsernameRefused('too_soon', until);
      }
    }

    const { rows: held } = await tx.query<{ released_at: Date }>(
      `SELECT released_at FROM username_history
        WHERE lower(username) = lower($1) AND account_id <> $2
          AND released_at > now() - make_interval(days => $3)
        ORDER BY released_at DESC LIMIT 1`,
      [name, accountId, USERNAME_RULES.heldForDays],
    );
    if (held[0] !== undefined) {
      throw new UsernameRefused(
        'recently_used',
        addDays(held[0].released_at, USERNAME_RULES.heldForDays),
      );
    }

    try {
      await tx.query(
        'UPDATE accounts SET username = $1, username_changed_at = now() WHERE id = $2',
        [name, accountId],
      );
    } catch (error) {
      // The unique index decides between two accounts asking for one name at once.
      if ((error as { code?: string }).code === '23505') throw new UsernameRefused('taken');
      throw error;
    }
    await tx.query(
      `UPDATE username_history SET released_at = now()
        WHERE account_id = $1 AND released_at IS NULL`,
      [accountId],
    );
    await tx.query('INSERT INTO username_history (account_id, username) VALUES ($1, $2)', [
      accountId,
      name,
    ]);
    return { username: name, changed: true };
  });
}
