/**
 * The beta's operator, at the server (milestone B3, decision 0064): invite codes, reports, and
 * suspensions; and the crashes players chose to send (decision 0063).
 *
 *   npm run admin -- <command> [options]                          (in a checkout)
 *   docker compose exec api node dist/admin.js <command> [options]  (on the beta server)
 *
 * It reads DATABASE_URL and nothing else, and needs no network but the database: run on the
 * server, by somebody already trusted with it. Nothing here is reachable over HTTP.
 *
 * Commands:
 *   invites:create [--count 10] [--uses 1] [--days 30|none] [--note "who for"]
 *   invites:list
 *   invites:withdraw <invite id, or its first eight characters>
 *   reports:list [--days 7] [--all]
 *   reports:review <report id>
 *   account:find <username or account id>
 *   account:suspend <username or account id> --reason "why" [--days 7]
 *   account:restore <username or account id>
 *   crashes:list [--days 7]
 */

import { createPool, type Database } from './db.js';
import { mintInvites } from './beta/beta.js';

type Options = Record<string, string | true>;

function parse(args: string[]): { command: string; positional: string[]; options: Options } {
  const [command = 'help', ...rest] = args;
  const positional: string[] = [];
  const options: Options = {};
  for (let index = 0; index < rest.length; index += 1) {
    const arg = rest[index] ?? '';
    if (arg.startsWith('--')) {
      const next = rest[index + 1];
      if (next !== undefined && !next.startsWith('--')) {
        options[arg.slice(2)] = next;
        index += 1;
      } else {
        options[arg.slice(2)] = true;
      }
    } else {
      positional.push(arg);
    }
  }
  return { command, positional, options };
}

function whole(options: Options, name: string, fallback: number, most: number): number {
  const raw = options[name];
  if (raw === undefined) return fallback;
  const value = Number(raw);
  if (!Number.isInteger(value) || value < 1 || value > most) {
    throw new Error(`--${name} must be a whole number from 1 to ${most}.`);
  }
  return value;
}

function text(options: Options, name: string, most: number): string | null {
  const raw = options[name];
  if (raw === undefined || raw === true) return null;
  if (raw.length > most) throw new Error(`--${name} may be at most ${most} characters.`);
  return raw;
}

/** The account [who] names: a username, or an account id. */
async function accountNamed(db: Database, who: string | undefined): Promise<string> {
  if (who === undefined) throw new Error('Name the account: a username or an account id.');
  const { rows } = await db.query<{ id: string }>(
    `SELECT id FROM accounts WHERE id::text = $1 OR lower(username) = lower($1)`,
    [who],
  );
  const found = rows[0];
  if (found === undefined || rows.length > 1) throw new Error(`No one account is ${who}.`);
  return found.id;
}

function print(rows: Record<string, unknown>[]): void {
  if (rows.length === 0) {
    console.log('(none)');
    return;
  }
  console.table(rows);
}

export async function runAdmin(db: Database, args: string[]): Promise<void> {
  const { command, positional, options } = parse(args);
  switch (command) {
    case 'invites:create': {
      const count = whole(options, 'count', 1, 500);
      const uses = whole(options, 'uses', 1, 10_000);
      const days = options['days'] === 'none' ? null : whole(options, 'days', 30, 3650);
      const minted = await mintInvites(db, count, uses, days, text(options, 'note', 200));
      console.log(
        `${count} code(s), ${uses} use(s) each, ${minted.expiresAt === null ? 'never expiring' : `until ${minted.expiresAt.toISOString()}`}.`,
      );
      console.log('Shown now and never again: only their hashes are kept.');
      for (const code of minted.codes) console.log(code);
      return;
    }
    case 'invites:list': {
      const { rows } = await db.query(
        `SELECT left(i.id::text, 8) AS id, i.uses_left, i.expires_at, i.note, i.created_at,
                count(r.account_id)::int AS redeemed
           FROM beta_invites i LEFT JOIN beta_redemptions r ON r.invite_id = i.id
          GROUP BY i.id ORDER BY i.created_at DESC LIMIT 200`,
      );
      print(rows);
      return;
    }
    case 'invites:withdraw': {
      const prefix = positional[0] ?? '';
      if (!/^[0-9a-f-]{8,36}$/.test(prefix)) throw new Error('Name the invite by its id.');
      const result = await db.query(
        `UPDATE beta_invites SET uses_left = 0 WHERE id::text LIKE $1 || '%'`,
        [prefix],
      );
      console.log(`${result.rowCount ?? 0} invite(s) withdrawn.`);
      return;
    }
    case 'reports:list': {
      const days = whole(options, 'days', 7, 30);
      const { rows } = await db.query(
        `SELECT r.id, r.created_at, reporter.username AS reporter, reported.username AS reported,
                r.reason, r.lines, r.reviewed_at
           FROM chat_reports r
           JOIN accounts reporter ON reporter.id = r.reporter
           JOIN accounts reported ON reported.id = r.reported
          WHERE r.created_at > now() - make_interval(days => $1)
            AND ($2 OR r.reviewed_at IS NULL)
          ORDER BY r.created_at DESC LIMIT 200`,
        [days, options['all'] === true],
      );
      for (const row of rows as Record<string, unknown>[]) {
        console.log(
          `\n${String(row['id'])}  ${new Date(String(row['created_at'])).toISOString()}  ${String(row['reporter'])} reported ${String(row['reported'])}${row['reviewed_at'] ? '  (reviewed)' : ''}`,
        );
        if (row['reason']) console.log(`  reason: ${String(row['reason'])}`);
        for (const line of (row['lines'] as { text?: unknown }[] | null) ?? []) {
          console.log(`  > ${String(line.text ?? '')}`);
        }
      }
      if (rows.length === 0) console.log('(none)');
      return;
    }
    case 'reports:review': {
      const result = await db.query(
        `UPDATE chat_reports SET reviewed_at = now() WHERE id::text = $1 AND reviewed_at IS NULL`,
        [positional[0] ?? ''],
      );
      console.log(result.rowCount === 1 ? 'Marked reviewed.' : 'No unreviewed report has that id.');
      return;
    }
    case 'account:find': {
      const id = await accountNamed(db, positional[0]);
      const { rows } = await db.query(
        `SELECT id, username, status, suspended_until, suspension_reason, invited_at,
                terms_version, created_at
           FROM accounts WHERE id = $1`,
        [id],
      );
      print(rows);
      return;
    }
    case 'account:suspend': {
      const id = await accountNamed(db, positional[0]);
      const reason = text(options, 'reason', 200);
      if (reason === null) throw new Error('Say why, with --reason: the player will be told.');
      const days = options['days'] === undefined ? null : whole(options, 'days', 7, 3650);
      await db.query(
        `UPDATE accounts SET status = 'suspended', suspension_reason = $2,
                suspended_until = CASE WHEN $3::int IS NULL THEN NULL
                                       ELSE now() + make_interval(days => $3::int) END
          WHERE id = $1`,
        [id, reason, days],
      );
      console.log(
        `Suspended ${days === null ? 'until restored' : `for ${days} day(s)`}. Every request it makes is refused from now on.`,
      );
      return;
    }
    case 'account:restore': {
      const id = await accountNamed(db, positional[0]);
      await db.query(
        `UPDATE accounts SET status = 'active', suspended_until = NULL, suspension_reason = NULL
          WHERE id = $1`,
        [id],
      );
      console.log('Restored.');
      return;
    }
    case 'crashes:list': {
      const days = whole(options, 'days', 7, 90);
      const { rows } = await db.query(
        `SELECT id, received_at, build, platform, summary FROM crash_reports
          WHERE received_at > now() - make_interval(days => $1)
          ORDER BY received_at DESC LIMIT 100`,
        [days],
      );
      print(rows);
      return;
    }
    default:
      console.log(
        'Commands: invites:create, invites:list, invites:withdraw, reports:list, reports:review, account:find, account:suspend, account:restore, crashes:list. See src/admin.ts.',
      );
  }
}

async function main(): Promise<void> {
  try {
    process.loadEnvFile('.env');
  } catch {
    /* not every environment has one */
  }
  const url = process.env['DATABASE_URL']?.trim();
  if (url === undefined || url === '') throw new Error('DATABASE_URL is not set.');
  const db = createPool({ databaseUrl: url });
  try {
    await runAdmin(db, process.argv.slice(2));
  } finally {
    await db.end();
  }
}

// Run only as the command, never when a test imports it.
if (process.argv[1]?.replace(/\\/g, '/').match(/\/admin\.(ts|js)$/)) {
  main().catch((error: unknown) => {
    process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n`);
    process.exit(1);
  });
}
