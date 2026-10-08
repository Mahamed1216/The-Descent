/**
 * Talking in the dark (decision 0057, milestone 11f of the Phase 11 plan): blocks, reports, and
 * the words chat filters.
 *
 * What is said travels only through instance servers, which decide who hears it. The service
 * keeps what must outlast an instance:
 * - who has blocked whom, so a blocked player is never heard or read again;
 * - reports, with the lines the reporter was actually shown, for a person to review, deleted after
 *   thirty days;
 * - the word lists: the slurs every instance server filters (the 'offensive' words usernames
 *   refuse) and the milder words a player may choose to hide as well.
 */

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { Database } from '../db.js';
import { offensiveWords } from '../accounts/usernames.js';

/** How long a report is kept, in days, before it is deleted. */
export const REPORT_DAYS = 30;
/** The most lines a report keeps, and the longest a line may be. */
export const REPORT_LINES = 50;
export const LINE_LENGTH = 120;

export type ChatRefusal = 'no_such_player' | 'yourself' | 'not_met';

export class ChatRefused extends Error {
  constructor(readonly code: ChatRefusal) {
    super(code);
    this.name = 'ChatRefused';
  }
}

/** A line as a report keeps it. */
export interface ReportedLine {
  readonly text: string;
  /** When it was said, as the instance server's clock saw it, in seconds. */
  readonly at: number;
  /** How it reached the reporter: near, or the party's. */
  readonly channel: 'near' | 'party';
}

/** Somebody as a block list shows them. */
export interface Blocked {
  readonly accountId: string;
  readonly username: string | null;
}

/** Whom [accountId] has blocked. */
export async function blocksOf(db: Database, accountId: string): Promise<Blocked[]> {
  const { rows } = await db.query<{ blocked: string; username: string | null }>(
    `SELECT b.blocked, a.username FROM account_blocks b JOIN accounts a ON a.id = b.blocked
      WHERE b.blocker = $1 ORDER BY b.created_at`,
    [accountId],
  );
  return rows.map((row) => ({ accountId: row.blocked, username: row.username }));
}

/** [blocker] blocks the account [blocked]. Blocking twice is blocking once. */
export async function block(db: Database, blocker: string, blocked: string): Promise<void> {
  if (blocker === blocked) throw new ChatRefused('yourself');
  const known = await db.query('SELECT 1 FROM accounts WHERE id = $1', [blocked]);
  if (known.rowCount === 0) throw new ChatRefused('no_such_player');
  await db.query(
    `INSERT INTO account_blocks (blocker, blocked) VALUES ($1, $2) ON CONFLICT DO NOTHING`,
    [blocker, blocked],
  );
}

/** [blocker] blocks the player called [username]. */
export async function blockByName(
  db: Database,
  blocker: string,
  username: string,
): Promise<string> {
  const { rows } = await db.query<{ id: string }>(
    'SELECT id FROM accounts WHERE lower(username) = lower($1)',
    [username],
  );
  const blocked = rows[0]?.id;
  if (blocked === undefined) throw new ChatRefused('no_such_player');
  await block(db, blocker, blocked);
  return blocked;
}

/** [blocker] stops blocking [blocked]. */
export async function unblock(db: Database, blocker: string, blocked: string): Promise<void> {
  await db.query('DELETE FROM account_blocks WHERE blocker = $1 AND blocked = $2', [
    blocker,
    blocked,
  ]);
}

/**
 * Keeps a report of [reported] by [reporter], with the lines the reporter was shown, and lets go of
 * every report older than thirty days. The report's id.
 */
export async function report(
  db: Database,
  reporter: string,
  reported: string,
  instanceId: string | null,
  lines: readonly ReportedLine[],
  reason: string | null,
): Promise<string> {
  if (reporter === reported) throw new ChatRefused('yourself');
  const kept = lines.slice(-REPORT_LINES).map((line) => ({
    text: line.text.slice(0, LINE_LENGTH),
    at: line.at,
    channel: line.channel,
  }));
  const { rows } = await db.query<{ id: string }>(
    `INSERT INTO chat_reports (reporter, reported, instance_id, lines, reason)
     VALUES ($1, $2, $3, $4::jsonb, $5) RETURNING id`,
    [reporter, reported, instanceId, JSON.stringify(kept), reason],
  );
  await forgetOldReports(db);
  return rows[0]!.id;
}

/**
 * Whether [one] and [other] both held seats in the instance [instanceId]: an instance server
 * speaks only of players who met in it.
 */
export async function metIn(
  db: Database,
  instanceId: string,
  one: string,
  other: string,
): Promise<boolean> {
  const { rows } = await db.query<{ seated: string }>(
    `SELECT count(DISTINCT account_id) AS seated FROM instance_seats
      WHERE instance_id = $1 AND account_id = ANY($2::uuid[])`,
    [instanceId, [one, other]],
  );
  return one !== other && Number(rows[0]?.seated ?? 0) === 2;
}

/** Deletes every report older than thirty days. How many. */
export async function forgetOldReports(db: Database): Promise<number> {
  const deleted = await db.query(
    `DELETE FROM chat_reports WHERE created_at < now() - make_interval(days => $1)`,
    [REPORT_DAYS],
  );
  return deleted.rowCount ?? 0;
}

const STRONG_PATH = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  '..',
  'content',
  'chat_words.json',
);

/** Words to hide wherever they appear in a word, and words to hide only standing whole. */
export interface Words {
  readonly anywhere: readonly string[];
  readonly whole: readonly string[];
}

let strong: Words | null = null;

/** The milder words a player may choose to hide as well, from `content/chat_words.json`. */
export function strongWords(): Words {
  if (strong === null) {
    const parsed = JSON.parse(readFileSync(STRONG_PATH, 'utf8')) as Record<string, unknown>;
    const words = (key: string): string[] => {
      const value = parsed[key];
      if (!Array.isArray(value) || value.some((word) => typeof word !== 'string')) {
        throw new Error(`chat_words.json: ${key} must be a list of words`);
      }
      return (value as string[]).map((word) => word.toLowerCase());
    };
    strong = { anywhere: words('strong'), whole: words('strong_whole') };
  }
  return strong;
}

/** The slurs every instance server filters: the words a username may not hold. */
export function filteredWords(): Words {
  const words = offensiveWords();
  return { anywhere: words.offensive, whole: words.offensiveWhole };
}
