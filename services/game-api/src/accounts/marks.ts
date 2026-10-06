/**
 * What ties accounts to one player (decision 0044): the install of the game an account signs in
 * from, and the network it plays from. Players may not trade with their own other accounts, and
 * these are how the market tells.
 *
 * - **Kept as marks.** Each value is hashed with the server's mark key before it is stored, so the
 *   table holds no address or install id anyone could read back or guess, and nothing here is ever
 *   returned to a client. A mark is forgotten 180 days after it was last seen.
 * - **An install** is the random id the game keeps on the machine and sends with every request.
 *   Two accounts that signed in from one install are one player's.
 * - **An address** relates two accounts that both played or traded from it in the last 30 days,
 *   unless more than five accounts did: then it is a shared one (a mobile carrier, a university,
 *   a café) and says nothing about who anybody is. Addresses are noted only when an account
 *   starts a run or trades, which needs coin, an item or the entry holding, so empty accounts
 *   made for the purpose cannot crowd an address into saying nothing. An IPv6 address counts by
 *   its /64, the part one household keeps. A loopback address is the service talking to itself,
 *   or to a proxy it was not told to trust, and is never noted.
 *
 * None of this can tell a determined player's second computer on a second network from a
 * stranger. It stops the easy way, on the server, where the client has no say.
 */

import { createHmac } from 'node:crypto';
import { isIPv4, isIPv6 } from 'node:net';
import type { Database, Transaction } from '../db.js';

export type MarkKind = 'install' | 'address';

/** Why two accounts look like one player's. */
export type Relation = MarkKind;

/** How long a mark is kept after it was last seen. */
export const MARK_DAYS = 180;
/** How recently two accounts must both have used an address for it to relate them. */
export const ADDRESS_DAYS = 30;
/** An address used by more accounts than this in that time is a shared one. */
export const CROWDED_ADDRESS = 5;

/** The header the game sends its install id in. */
export const INSTALL_HEADER = 'x-install-id';

const INSTALL = /^[0-9a-f]{32}$/;

/** What a request says about where it came from. */
export interface Origin {
  readonly install: string | null;
  /** The network address, by the part that identifies a household, or null for none worth noting. */
  readonly address: string | null;
}

type Queryable = Database | Transaction;

/** The keyed hash a value is kept as. */
export function markOf(key: string, kind: MarkKind, value: string): string {
  return createHmac('sha256', key).update(`${kind}:${value}`).digest('hex');
}

/** The install id the game sent, if it is one; anything else is ignored. */
export function installOf(headers: Record<string, string | string[] | undefined>): string | null {
  const raw = headers[INSTALL_HEADER];
  const value = (Array.isArray(raw) ? raw[0] : raw)?.trim().toLowerCase() ?? '';
  return INSTALL.test(value) ? value : null;
}

/**
 * The part of an address that names a household: all of an IPv4 address, the first 64 bits of an
 * IPv6 one. Null for a loopback address or anything that is not an address.
 */
export function addressOf(ip: string): string | null {
  let value = ip.trim().toLowerCase();
  const zone = value.indexOf('%');
  if (zone >= 0) value = value.slice(0, zone);
  if (value.startsWith('::ffff:') && isIPv4(value.slice(7))) value = value.slice(7);
  if (isIPv4(value)) return value.startsWith('127.') ? null : value;
  if (!isIPv6(value) || value === '::1') return null;
  return `${expandIPv6(value).slice(0, 4).join(':')}::/64`;
}

/** The eight groups of an IPv6 address, each written in full. */
function expandIPv6(value: string): string[] {
  const [head = '', tail] = value.split('::');
  const left = head === '' ? [] : head.split(':');
  const right = tail === undefined || tail === '' ? [] : tail.split(':');
  const missing = 8 - left.length - right.length;
  return [...left, ...Array.from({ length: Math.max(0, missing) }, () => '0'), ...right].map(
    (group) => group.padStart(4, '0'),
  );
}

/** Where a request came from. An address is kept only when [noteAddress] says so. */
export function originOf(
  request: { headers: Record<string, string | string[] | undefined>; ip: string },
  noteAddress: boolean,
): Origin {
  return {
    install: installOf(request.headers),
    address: noteAddress ? addressOf(request.ip) : null,
  };
}

/** Notes what [origin] says about who is behind the account. */
export async function noteMarks(
  db: Queryable,
  key: string,
  accountId: string,
  origin: Origin,
): Promise<void> {
  const kinds: MarkKind[] = [];
  const marks: string[] = [];
  if (origin.install !== null) {
    kinds.push('install');
    marks.push(markOf(key, 'install', origin.install));
  }
  if (origin.address !== null) {
    kinds.push('address');
    marks.push(markOf(key, 'address', origin.address));
  }
  if (kinds.length === 0) return;
  await db.query(
    `INSERT INTO account_marks (account_id, kind, mark)
     SELECT $1, kind, mark FROM unnest($2::text[], $3::text[]) AS seen(kind, mark)
     ON CONFLICT (account_id, kind, mark)
     DO UPDATE SET last_seen = now(), seen = account_marks.seen + 1`,
    [accountId, kinds, marks],
  );
}

/**
 * Why [first] and [second] look like one player's accounts, or null when nothing says so: a shared
 * install at any time, or an address both used lately that only a few accounts have.
 */
export async function relation(
  db: Queryable,
  first: string,
  second: string,
): Promise<Relation | null> {
  const { rows } = await db.query<{ kind: Relation }>(
    `SELECT mine.kind
       FROM account_marks mine
       JOIN account_marks theirs ON theirs.kind = mine.kind AND theirs.mark = mine.mark
      WHERE mine.account_id = $1 AND theirs.account_id = $2
        AND (mine.kind = 'install'
             OR (mine.last_seen > now() - make_interval(days => $3)
                 AND theirs.last_seen > now() - make_interval(days => $3)
                 AND (SELECT count(*) FROM account_marks crowd
                       WHERE crowd.kind = 'address' AND crowd.mark = mine.mark
                         AND crowd.last_seen > now() - make_interval(days => $3)) <= $4))
      ORDER BY mine.kind = 'install' DESC
      LIMIT 1`,
    [first, second, ADDRESS_DAYS, CROWDED_ADDRESS],
  );
  return rows[0]?.kind ?? null;
}

/** Forgets marks not seen for [MARK_DAYS]. Answers how many. */
export async function forgetOldMarks(db: Queryable): Promise<number> {
  const result = await db.query(
    `DELETE FROM account_marks WHERE last_seen < now() - make_interval(days => $1)`,
    [MARK_DAYS],
  );
  return result.rowCount ?? 0;
}
