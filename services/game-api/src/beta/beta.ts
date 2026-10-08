/**
 * The closed beta's door (milestone B3, decision 0064): invite codes, accepting the terms, and
 * suspensions that end.
 *
 * A code is sixteen characters from an alphabet with nothing that reads as something else (no I,
 * L, O or U), eighty bits, written in fours: 7KQ2-M9PX-4TRB-HW8C. Only its SHA-256 is stored, so
 * the table lets nobody in, and the same code typed in lower case, with spaces or without its
 * dashes is the same code.
 */

import { createHash, randomInt } from 'node:crypto';
import type { Database } from '../db.js';
import { inTransaction } from '../db.js';

/** Crockford's base 32: no I, L, O or U to misread. */
const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const CODE_LENGTH = 16;

/** [code] as it is compared: upper case, letters and digits only. */
export function normalizeCode(code: string): string {
  return code.toUpperCase().replace(/[^0-9A-Z]/g, '');
}

/** What is stored of [code]. */
export function hashCode(code: string): string {
  return createHash('sha256').update(normalizeCode(code)).digest('hex');
}

/** A fresh code, in fours. */
export function mintCode(): string {
  let code = '';
  for (let index = 0; index < CODE_LENGTH; index += 1) {
    code += ALPHABET[randomInt(ALPHABET.length)];
  }
  return code.match(/.{4}/g)?.join('-') ?? code;
}

export interface MintedInvites {
  readonly codes: string[];
  readonly expiresAt: Date | null;
}

/**
 * [count] codes, each good for [uses] accounts, for [days] days (or until withdrawn, with none).
 * The codes are shown once, here, and never again: only their hashes are kept.
 */
export async function mintInvites(
  db: Database,
  count: number,
  uses: number,
  days: number | null,
  note: string | null,
): Promise<MintedInvites> {
  const expiresAt = days === null ? null : new Date(Date.now() + days * 24 * 60 * 60 * 1000);
  const codes: string[] = [];
  for (let index = 0; index < count; index += 1) {
    const code = mintCode();
    await db.query(
      `INSERT INTO beta_invites (code_hash, uses_left, expires_at, note) VALUES ($1, $2, $3, $4)`,
      [hashCode(code), uses, expiresAt, note],
    );
    codes.push(code);
  }
  return { codes, expiresAt };
}

export type Redemption = 'redeemed' | 'already' | 'invalid';

/**
 * Lets [accountId] in with [code], once. One answer for a code unknown, used up or expired: which
 * of those it was is not worth handing to somebody guessing.
 */
export async function redeemInvite(
  db: Database,
  accountId: string,
  code: string,
): Promise<Redemption> {
  return inTransaction(db, async (tx) => {
    const account = await tx.query<{ invited_at: Date | null }>(
      'SELECT invited_at FROM accounts WHERE id = $1 FOR UPDATE',
      [accountId],
    );
    if (account.rows[0]?.invited_at != null) return 'already';
    // Locked, so two accounts racing for a code's last use cannot both have it.
    const invite = await tx.query<{ id: string }>(
      `SELECT id FROM beta_invites
        WHERE code_hash = $1 AND uses_left > 0 AND (expires_at IS NULL OR expires_at > now())
        FOR UPDATE`,
      [hashCode(code)],
    );
    const found = invite.rows[0];
    if (found === undefined) return 'invalid';
    await tx.query('UPDATE beta_invites SET uses_left = uses_left - 1 WHERE id = $1', [found.id]);
    await tx.query('INSERT INTO beta_redemptions (invite_id, account_id) VALUES ($1, $2)', [
      found.id,
      accountId,
    ]);
    await tx.query('UPDATE accounts SET invited_at = now() WHERE id = $1', [accountId]);
    return 'redeemed';
  });
}

/** Records that [accountId] accepted the terms [version], and said they were old enough. */
export async function acceptTerms(db: Database, accountId: string, version: string): Promise<void> {
  await db.query(
    'UPDATE accounts SET terms_version = $2, terms_accepted_at = now() WHERE id = $1',
    [accountId, version],
  );
}

export interface DoorState {
  readonly invited: boolean;
  readonly termsVersion: string | null;
}

/** What [accountId] has done at the door. */
export async function doorState(db: Database, accountId: string): Promise<DoorState> {
  const { rows } = await db.query<{ invited_at: Date | null; terms_version: string | null }>(
    'SELECT invited_at, terms_version FROM accounts WHERE id = $1',
    [accountId],
  );
  return { invited: rows[0]?.invited_at != null, termsVersion: rows[0]?.terms_version ?? null };
}

/** Ends every suspension whose end has passed. How many accounts came back. */
export async function endExpiredSuspensions(db: Database): Promise<number> {
  const result = await db.query(
    `UPDATE accounts SET status = 'active', suspended_until = NULL, suspension_reason = NULL
      WHERE status = 'suspended' AND suspended_until IS NOT NULL AND suspended_until <= now()`,
  );
  return result.rowCount ?? 0;
}
