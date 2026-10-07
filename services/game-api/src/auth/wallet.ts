/**
 * Wallet sign-in: the device grant of RFC 8628, approved by a Sign-In with Ethereum (EIP-4361)
 * signature. Decision 0047, the Phase 10 plan.
 *
 * The game never holds a wallet, a key or a signing library:
 * 1. It asks for a sign-in and is given two codes: a long device code it keeps to itself, and a
 *    short code it shows.
 * 2. It opens the player's browser at the sign-in page, which shows the short code too.
 * 3. The player's wallet signs a message this service wrote. The message names this service's
 *    own address, the chain, the short code and a single-use nonce, and lasts five minutes.
 * 4. The game, polling with its device code, sees which wallet signed and asks the player to
 *    confirm it.
 * 5. Only then is it given a session, or the wallet linked to the account it is signed in as.
 *
 * Why the game confirms: the short code is the one thing the page and the game share, so anyone
 * holding a live code could approve it with their own wallet. Confirming in the game, which only
 * the player can see, means a stranger's wallet is never linked to anyone's account.
 */

import { randomInt } from 'node:crypto';
import { getAddress, isAddress, type Hex } from 'viem';
import { createSiweMessage, generateSiweNonce, parseSiweMessage } from 'viem/siwe';
import { inTransaction, type Database, type Transaction } from '../db.js';
import { signedBy, type ChainAccess } from '../chain/client.js';
import { hashToken, mintToken } from './tokens.js';

/** How long a sign-in lasts, from the game asking to the game collecting its session. */
export const SIGN_IN_SECONDS = 600;

/** How long one message may wait to be signed. */
export const MESSAGE_SECONDS = 300;

/** How often the game asks whether the wallet has signed. */
export const POLL_SECONDS = 3;

/** Messages issued and signatures refused, together, before a sign-in is refused for good. */
export const MAX_ATTEMPTS = 6;

/** Twenty consonants: no vowels, so a code never spells a word, and nothing mistaken for a digit. */
const CODE_LETTERS = 'BCDFGHJKLMNPQRSTVWXZ';

/** What the wallet shows the player above the message's details. */
export const STATEMENT = 'Sign in to The Descent. Signing costs nothing and moves no tokens.';

/** Why a sign-in step was refused; each has its own words in the game and on the page. */
export type WalletRefusal =
  | 'no_such_sign_in'
  | 'expired'
  | 'refused'
  | 'too_many_tries'
  | 'not_challenged'
  | 'already_signed'
  | 'not_approved'
  | 'already_finished'
  | 'bad_address'
  | 'wrong_domain'
  | 'wrong_chain'
  | 'wrong_nonce'
  | 'wrong_address'
  | 'not_the_message'
  | 'bad_signature'
  | 'wallet_taken'
  | 'account_has_wallet'
  | 'account_suspended';

export class WalletRefused extends Error {
  constructor(readonly code: WalletRefusal) {
    super(code);
  }
}

/** Where the sign-in page is served and the chain it binds wallets to. */
export interface SignInSettings {
  readonly origin: string;
  readonly chainId: number;
}

export interface StartedSignIn {
  readonly deviceCode: string;
  readonly userCode: string;
  readonly expiresIn: number;
  readonly interval: number;
}

export type PollAnswer =
  | { readonly status: 'pending' | 'slow_down' | 'expired' | 'refused' | 'finished' }
  | { readonly status: 'approved'; readonly address: string; readonly linking: boolean };

export interface FinishedSignIn {
  readonly accountId: string;
  readonly wallet: string;
  readonly linked: boolean;
  /** For a sign-in, the new device's refresh token; a link keeps the game's own session. */
  readonly refreshToken: string | null;
}

interface SignInRow {
  readonly id: string;
  readonly user_code: string;
  readonly link_account_id: string | null;
  readonly status: string;
  readonly address: string | null;
  readonly message: string | null;
  readonly nonce: string | null;
  readonly attempts: number;
  readonly expires_at: Date;
  readonly expired: boolean;
  readonly message_expired: boolean | null;
}

type Outcome<T> = { readonly ok: T } | { readonly refused: WalletRefusal };

function settle<T>(outcome: Outcome<T>): T {
  if ('refused' in outcome) throw new WalletRefused(outcome.refused);
  return outcome.ok;
}

/** The host and port a message names: what a wallet compares with the page it is signing on. */
export function domainOf(origin: string): string {
  return new URL(origin).host;
}

/** A short code, four letters and four more, read off the game and checked on the page. */
export function mintUserCode(): string {
  let code = '';
  for (let index = 0; index < 8; index += 1) {
    if (index === 4) code += '-';
    code += CODE_LETTERS[randomInt(CODE_LETTERS.length)];
  }
  return code;
}

function isUniqueViolation(error: unknown): boolean {
  return (error as { code?: string }).code === '23505';
}

const ROW = `id, user_code, link_account_id, status, address, message, nonce, attempts, expires_at,
             expires_at <= now() AS expired, message_expires_at <= now() AS message_expired`;

async function lockByUserCode(tx: Transaction, userCode: string): Promise<SignInRow | undefined> {
  const { rows } = await tx.query<SignInRow>(
    `SELECT ${ROW} FROM wallet_sign_ins WHERE user_code = $1 FOR UPDATE`,
    [userCode],
  );
  return rows[0];
}

async function lockByDeviceCode(
  tx: Transaction,
  deviceCode: string,
): Promise<SignInRow | undefined> {
  const { rows } = await tx.query<SignInRow>(
    `SELECT ${ROW} FROM wallet_sign_ins WHERE device_code_hash = $1 FOR UPDATE`,
    [hashToken(deviceCode)],
  );
  return rows[0];
}

/** Why a sign-in that is not where a step needs it cannot take that step, if it cannot. */
function stateRefusal(row: SignInRow | undefined): WalletRefusal | null {
  if (row === undefined) return 'no_such_sign_in';
  if (row.expired) return 'expired';
  if (row.status === 'refused') return 'refused';
  if (row.status === 'finished') return 'already_finished';
  return null;
}

/**
 * Begins a sign-in, or a link when `linkAccountId` names the signed-in account asking. Sign-ins
 * more than a day old are swept first, so the table holds only the last day's.
 */
export async function startSignIn(
  db: Database,
  linkAccountId: string | null,
): Promise<StartedSignIn> {
  await db.query(`DELETE FROM wallet_sign_ins WHERE created_at < now() - interval '1 day'`);
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const deviceCode = mintToken();
    const userCode = mintUserCode();
    try {
      await db.query(
        `INSERT INTO wallet_sign_ins (device_code_hash, user_code, link_account_id, expires_at)
         VALUES ($1, $2, $3, now() + make_interval(secs => $4))`,
        [hashToken(deviceCode), userCode, linkAccountId, SIGN_IN_SECONDS],
      );
      return { deviceCode, userCode, expiresIn: SIGN_IN_SECONDS, interval: POLL_SECONDS };
    } catch (error) {
      // Two live codes alike, about once in billions; draw another.
      if (!isUniqueViolation(error)) throw error;
    }
  }
  throw new Error('could not draw a free sign-in code');
}

/**
 * Writes the message `address` is to sign for the sign-in showing `userCode`. A player who picks
 * another wallet is given a new message, with a new nonce, and the last one stops counting.
 */
export async function issueChallenge(
  db: Database,
  settings: SignInSettings,
  userCode: string,
  address: string,
): Promise<{ message: string; linking: boolean }> {
  if (!isAddress(address, { strict: false })) throw new WalletRefused('bad_address');
  const wallet = getAddress(address);
  return settle(
    await inTransaction(db, async (tx): Promise<Outcome<{ message: string; linking: boolean }>> => {
      const row = await lockByUserCode(tx, userCode);
      const refusal = stateRefusal(row);
      if (refusal !== null || row === undefined) return { refused: refusal ?? 'no_such_sign_in' };
      if (row.status === 'approved') return { refused: 'already_signed' };
      if (row.attempts >= MAX_ATTEMPTS) {
        await tx.query(`UPDATE wallet_sign_ins SET status = 'refused' WHERE id = $1`, [row.id]);
        return { refused: 'too_many_tries' };
      }

      const nonce = generateSiweNonce();
      const issuedAt = new Date();
      const expirationTime = new Date(
        Math.min(issuedAt.getTime() + MESSAGE_SECONDS * 1000, row.expires_at.getTime()),
      );
      const message = createSiweMessage({
        address: wallet,
        chainId: settings.chainId,
        domain: domainOf(settings.origin),
        nonce,
        uri: settings.origin,
        version: '1',
        statement: STATEMENT,
        issuedAt,
        expirationTime,
        requestId: row.user_code,
      });
      await tx.query(
        `UPDATE wallet_sign_ins
            SET status = 'challenged', address = $2, message = $3, nonce = $4,
                message_expires_at = $5, attempts = attempts + 1
          WHERE id = $1`,
        [row.id, wallet.toLowerCase(), message, nonce, expirationTime],
      );
      return { ok: { message, linking: row.link_account_id !== null } };
    }),
  );
}

/** Why `message` is not the one issued for `row`, or null when it is. */
function messageRefusal(
  row: SignInRow,
  settings: SignInSettings,
  message: string,
): WalletRefusal | null {
  if (row.message_expired === true) return 'expired';
  const parsed = parseSiweMessage(message);
  if (parsed.domain !== domainOf(settings.origin)) return 'wrong_domain';
  if (parsed.chainId !== settings.chainId) return 'wrong_chain';
  if (parsed.nonce !== row.nonce) return 'wrong_nonce';
  if (parsed.address?.toLowerCase() !== row.address) return 'wrong_address';
  if (message !== row.message) return 'not_the_message';
  return null;
}

/**
 * Approves the sign-in showing `userCode` if `signature` is its wallet's signature of the message
 * issued for it, and nothing else. Every refusal here counts towards the sign-in's limit.
 */
export async function approveSignIn(
  db: Database,
  chain: ChainAccess | null,
  settings: SignInSettings,
  userCode: string,
  message: string,
  signature: string,
): Promise<{ address: string; linking: boolean }> {
  return settle(
    await inTransaction(db, async (tx): Promise<Outcome<{ address: string; linking: boolean }>> => {
      const row = await lockByUserCode(tx, userCode);
      const refusal = stateRefusal(row);
      if (refusal !== null || row === undefined) return { refused: refusal ?? 'no_such_sign_in' };
      if (row.status !== 'challenged' || row.address === null) return { refused: 'not_challenged' };

      const wrong = messageRefusal(row, settings, message);
      const signed =
        wrong === null &&
        (await signedBy(chain, getAddress(row.address), message, signature as Hex));
      if (!signed) {
        await tx.query(
          `UPDATE wallet_sign_ins
              SET attempts = attempts + 1,
                  status = CASE WHEN attempts + 1 >= $2 THEN 'refused' ELSE status END
            WHERE id = $1`,
          [row.id, MAX_ATTEMPTS],
        );
        return { refused: wrong ?? 'bad_signature' };
      }
      await tx.query(
        `UPDATE wallet_sign_ins SET status = 'approved', approved_at = now() WHERE id = $1`,
        [row.id],
      );
      return { ok: { address: row.address, linking: row.link_account_id !== null } };
    }),
  );
}

/**
 * What the game holding `deviceCode` is told: still waiting, slow down, which wallet signed, or
 * that it is over. A game asking again within two seconds is told to slow down.
 */
export async function pollSignIn(db: Database, deviceCode: string): Promise<PollAnswer> {
  const { rows } = await db.query<{
    status: string;
    address: string | null;
    linking: boolean;
    expired: boolean;
    too_soon: boolean | null;
  }>(
    `WITH before AS (
       SELECT id, polled_at FROM wallet_sign_ins WHERE device_code_hash = $1 FOR UPDATE
     )
     UPDATE wallet_sign_ins s
        SET polled_at = now()
       FROM before
      WHERE s.id = before.id
     RETURNING s.status, s.address, s.link_account_id IS NOT NULL AS linking,
               s.expires_at <= now() AS expired,
               before.polled_at > now() - make_interval(secs => $2) AS too_soon`,
    [hashToken(deviceCode), POLL_SECONDS - 1],
  );
  const row = rows[0];
  if (row === undefined) throw new WalletRefused('no_such_sign_in');
  if (row.status === 'finished' || row.status === 'refused') return { status: row.status };
  if (row.expired) return { status: 'expired' };
  if (row.too_soon === true) return { status: 'slow_down' };
  if (row.status === 'approved' && row.address !== null) {
    return { status: 'approved', address: row.address, linking: row.linking };
  }
  return { status: 'pending' };
}

/** Links the approved wallet to the account that asked to link it. */
async function finishLink(
  tx: Transaction,
  row: SignInRow,
  linkAccountId: string,
  wallet: string,
): Promise<Outcome<FinishedSignIn>> {
  const { rows } = await tx.query<{ status: string; wallet_address: string | null }>(
    'SELECT status, wallet_address FROM accounts WHERE id = $1 FOR UPDATE',
    [linkAccountId],
  );
  const account = rows[0];
  if (account === undefined || account.status !== 'active') return { refused: 'account_suspended' };
  if (account.wallet_address !== null && account.wallet_address !== wallet) {
    return { refused: 'account_has_wallet' };
  }
  const owner = await tx.query<{ id: string }>(
    'SELECT id FROM accounts WHERE wallet_address = $1',
    [wallet],
  );
  const ownerId = owner.rows[0]?.id;
  if (ownerId !== undefined && ownerId !== linkAccountId) return { refused: 'wallet_taken' };

  // Withdrawals wait 72 hours after a link (decision 0049).
  await tx.query(
    `UPDATE accounts
        SET wallet_linked_at = CASE WHEN wallet_address IS DISTINCT FROM $1
                               THEN now() ELSE wallet_linked_at END,
            wallet_address = $1
      WHERE id = $2`,
    [wallet, linkAccountId],
  );
  await markFinished(tx, row.id, linkAccountId);
  return { ok: { accountId: linkAccountId, wallet, linked: true, refreshToken: null } };
}

/** Signs the approved wallet in: to the account it already has, or to a new one. */
async function finishSignInAs(
  tx: Transaction,
  row: SignInRow,
  wallet: string,
  refreshTokenDays: number,
  userAgent: string | null,
): Promise<Outcome<FinishedSignIn>> {
  const created = await tx.query<{ id: string }>(
    `INSERT INTO accounts (wallet_address) VALUES ($1)
     ON CONFLICT (wallet_address) DO NOTHING
     RETURNING id`,
    [wallet],
  );
  let accountId = created.rows[0]?.id;
  if (accountId === undefined) {
    const existing = await tx.query<{ id: string; status: string }>(
      'SELECT id, status FROM accounts WHERE wallet_address = $1',
      [wallet],
    );
    const account = existing.rows[0];
    if (account === undefined) throw new Error('a wallet with an account had none');
    if (account.status !== 'active') return { refused: 'account_suspended' };
    accountId = account.id;
  }

  const refreshToken = mintToken();
  await tx.query(
    `INSERT INTO devices (account_id, refresh_token_hash, expires_at, user_agent)
     VALUES ($1, $2, now() + make_interval(days => $3), $4)`,
    [accountId, hashToken(refreshToken), refreshTokenDays, userAgent],
  );
  await markFinished(tx, row.id, accountId);
  return { ok: { accountId, wallet, linked: false, refreshToken } };
}

async function markFinished(tx: Transaction, id: string, accountId: string): Promise<void> {
  await tx.query(
    `UPDATE wallet_sign_ins SET status = 'finished', finished_at = now(), account_id = $2
      WHERE id = $1`,
    [id, accountId],
  );
}

/**
 * Finishes the approved sign-in held by `deviceCode`, once the game has shown its player the
 * wallet and the player confirmed it: links the wallet, or signs it in with a new device.
 */
export async function finishSignIn(
  db: Database,
  deviceCode: string,
  refreshTokenDays: number,
  userAgent: string | null,
): Promise<FinishedSignIn> {
  return settle(
    await inTransaction(db, async (tx): Promise<Outcome<FinishedSignIn>> => {
      const row = await lockByDeviceCode(tx, deviceCode);
      const refusal = stateRefusal(row);
      if (refusal !== null || row === undefined) return { refused: refusal ?? 'no_such_sign_in' };
      if (row.status !== 'approved' || row.address === null) return { refused: 'not_approved' };
      return row.link_account_id === null
        ? finishSignInAs(tx, row, row.address, refreshTokenDays, userAgent)
        : finishLink(tx, row, row.link_account_id, row.address);
    }),
  );
}

/**
 * Ends the sign-in held by `deviceCode` unfinished: the player did not know the wallet the game
 * showed, or changed their mind. Whether there was one to end.
 */
export async function cancelSignIn(db: Database, deviceCode: string): Promise<boolean> {
  const { rowCount } = await db.query(
    `UPDATE wallet_sign_ins SET status = 'refused'
      WHERE device_code_hash = $1 AND status IN ('pending', 'challenged', 'approved')`,
    [hashToken(deviceCode)],
  );
  return (rowCount ?? 0) > 0;
}
