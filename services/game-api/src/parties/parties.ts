/**
 * Parties, formed in the menu (decision 0056, milestone 11e of the Phase 11 plan).
 *
 * Up to three players who go down together: one invites another by name, and the other accepts or
 * declines. A party queues as one, so its members are seated in the same instance and come in at
 * the same entrance. Leaving is always allowed; a party of one is no party, and ends.
 *
 * Parties formed in the dark are the instance server's, for that instance alone. Skulls, which a
 * player carries whatever party they are in, are kept here too.
 */

import { inTransaction, type Database, type Transaction } from '../db.js';

/** How many go down together, as the bible has it and the owner chose. */
export const PARTY_SIZE = 3;
/** How long an invitation stands, in seconds. */
export const INVITE_SECONDS = 300;
/** How many games a red skull and a purple skull are shown for. */
export const RED_SKULL_GAMES = 3;
export const PURPLE_SKULL_GAMES = 10;
/**
 * How long a run must have lasted to count as a game for skulls, in seconds: five minutes, the
 * owner's placeholder, so a skull cannot be shed by going in and straight out again.
 */
export const GAME_COUNTS_AFTER_SECONDS = 300;

export type PartyRefusal =
  | 'no_such_player'
  | 'yourself'
  | 'already_together'
  | 'party_full'
  | 'already_invited'
  | 'no_such_invite'
  | 'not_in_a_party'
  | 'cannot_invite';

export class PartyRefused extends Error {
  constructor(readonly code: PartyRefusal) {
    super(code);
    this.name = 'PartyRefused';
  }
}

/** A skull's games still to show: nought for none. */
export interface Skulls {
  readonly red: number;
  readonly purple: number;
}

/** Somebody, as others see them: their name and their skulls. */
export interface Named extends Skulls {
  readonly accountId: string;
  readonly username: string | null;
}

export interface Party {
  readonly id: string;
  readonly leader: string;
  readonly members: readonly Named[];
}

export interface Invitation {
  readonly id: string;
  readonly partyId: string;
  readonly from: Named;
  readonly expiresAt: string;
}

/** [accountId]'s skulls. */
export async function skullsOf(db: Database | Transaction, accountId: string): Promise<Skulls> {
  const { rows } = await db.query<{ red: number; purple: number }>(
    `SELECT red_skull_games AS red, purple_skull_games AS purple FROM accounts WHERE id = $1`,
    [accountId],
  );
  return { red: rows[0]?.red ?? 0, purple: rows[0]?.purple ?? 0 };
}

/** The party [accountId] is in, with its members as others see them, or null. */
export async function partyOf(
  db: Database | Transaction,
  accountId: string,
): Promise<Party | null> {
  const { rows } = await db.query<{
    id: string;
    leader: string;
    account_id: string;
    username: string | null;
    red: number;
    purple: number;
  }>(
    `SELECT p.id, p.leader, m.account_id, a.username,
            a.red_skull_games AS red, a.purple_skull_games AS purple
       FROM party_members mine
       JOIN parties p ON p.id = mine.party_id
       JOIN party_members m ON m.party_id = p.id
       JOIN accounts a ON a.id = m.account_id
      WHERE mine.account_id = $1
      ORDER BY m.joined_at, m.account_id`,
    [accountId],
  );
  const first = rows[0];
  if (first === undefined) return null;
  return {
    id: first.id,
    leader: first.leader,
    members: rows.map((row) => ({
      accountId: row.account_id,
      username: row.username,
      red: row.red,
      purple: row.purple,
    })),
  };
}

/** What a seat in an instance is placed by: [accountId]'s party, or [accountId] alone. */
export async function partyKeyOf(db: Database | Transaction, accountId: string): Promise<string> {
  const { rows } = await db.query<{ party_id: string }>(
    'SELECT party_id FROM party_members WHERE account_id = $1',
    [accountId],
  );
  return rows[0]?.party_id ?? accountId;
}

/** The invitations waiting for [accountId]'s answer. */
export async function invitationsFor(db: Database, accountId: string): Promise<Invitation[]> {
  const { rows } = await db.query<{
    id: string;
    party_id: string;
    from_account: string;
    username: string | null;
    red: number;
    purple: number;
    expires_at: Date;
  }>(
    `SELECT i.id, i.party_id, i.from_account, a.username,
            a.red_skull_games AS red, a.purple_skull_games AS purple, i.expires_at
       FROM party_invites i JOIN accounts a ON a.id = i.from_account
      WHERE i.to_account = $1 AND i.answered_at IS NULL AND i.expires_at > now()
      ORDER BY i.created_at`,
    [accountId],
  );
  return rows.map((row) => ({
    id: row.id,
    partyId: row.party_id,
    from: { accountId: row.from_account, username: row.username, red: row.red, purple: row.purple },
    expiresAt: row.expires_at.toISOString(),
  }));
}

/**
 * [accountId] invites the player called [username] to their party, making one if they are in
 * none. The invitation's id.
 */
export async function invite(db: Database, accountId: string, username: string): Promise<string> {
  return inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{ id: string }>(
      'SELECT id FROM accounts WHERE lower(username) = lower($1)',
      [username],
    );
    const invited = rows[0]?.id;
    if (invited === undefined) throw new PartyRefused('no_such_player');
    if (invited === accountId) throw new PartyRefused('yourself');
    // Neither of two players where one has blocked the other may ask the other in (decision 0057);
    // which of them blocked is not said.
    const blocked = await tx.query(
      `SELECT 1 FROM account_blocks
        WHERE (blocker = $1 AND blocked = $2) OR (blocker = $2 AND blocked = $1)`,
      [accountId, invited],
    );
    if (blocked.rowCount !== 0) throw new PartyRefused('cannot_invite');
    let partyId = await partyIdOf(tx, accountId, true);
    if (partyId === null) {
      const { rows: made } = await tx.query<{ id: string }>(
        'INSERT INTO parties (leader) VALUES ($1) RETURNING id',
        [accountId],
      );
      partyId = made[0]!.id;
      await tx.query('INSERT INTO party_members (party_id, account_id) VALUES ($1, $2)', [
        partyId,
        accountId,
      ]);
    }
    const members = await memberCount(tx, partyId);
    if (members >= PARTY_SIZE) throw new PartyRefused('party_full');
    const together = await tx.query(
      'SELECT 1 FROM party_members WHERE party_id = $1 AND account_id = $2',
      [partyId, invited],
    );
    if (together.rowCount !== 0) throw new PartyRefused('already_together');
    // An invitation left unanswered past its time is let go, so it can be made again.
    await tx.query(
      `UPDATE party_invites SET answered_at = now(), answer = 'withdrawn'
        WHERE party_id = $1 AND to_account = $2 AND answered_at IS NULL AND expires_at <= now()`,
      [partyId, invited],
    );
    const { rows: made } = await tx
      .query<{ id: string }>(
        `INSERT INTO party_invites (party_id, from_account, to_account, expires_at)
         VALUES ($1, $2, $3, now() + make_interval(secs => $4))
         RETURNING id`,
        [partyId, accountId, invited, INVITE_SECONDS],
      )
      .catch((error: unknown) => {
        if (String(error).includes('party_invites_one_open')) {
          throw new PartyRefused('already_invited');
        }
        throw error;
      });
    return made[0]!.id;
  });
}

/**
 * [accountId] answers invitation [inviteId]. Accepted, they leave whatever party they were in and
 * join this one, if it still has room.
 */
export async function answer(
  db: Database,
  accountId: string,
  inviteId: string,
  accepted: boolean,
): Promise<Party | null> {
  return inTransaction(db, async (tx) => {
    const { rows } = await tx.query<{ party_id: string }>(
      `SELECT party_id FROM party_invites
        WHERE id = $1 AND to_account = $2 AND answered_at IS NULL AND expires_at > now()
          FOR UPDATE`,
      [inviteId, accountId],
    );
    const invitation = rows[0];
    if (invitation === undefined) throw new PartyRefused('no_such_invite');
    await tx.query(`UPDATE party_invites SET answered_at = now(), answer = $2 WHERE id = $1`, [
      inviteId,
      accepted ? 'accepted' : 'declined',
    ]);
    if (!accepted) return partyOf(tx, accountId);
    await tx.query('SELECT 1 FROM parties WHERE id = $1 FOR UPDATE', [invitation.party_id]);
    if ((await memberCount(tx, invitation.party_id)) >= PARTY_SIZE) {
      throw new PartyRefused('party_full');
    }
    await leaveIn(tx, accountId);
    await tx.query('INSERT INTO party_members (party_id, account_id) VALUES ($1, $2)', [
      invitation.party_id,
      accountId,
    ]);
    return partyOf(tx, accountId);
  });
}

/** [accountId] leaves their party. A party left with one member ends. */
export async function leave(db: Database, accountId: string): Promise<void> {
  await inTransaction(db, async (tx) => {
    if (!(await leaveIn(tx, accountId))) throw new PartyRefused('not_in_a_party');
  });
}

async function leaveIn(tx: Transaction, accountId: string): Promise<boolean> {
  const partyId = await partyIdOf(tx, accountId, true);
  if (partyId === null) return false;
  await tx.query('DELETE FROM party_members WHERE party_id = $1 AND account_id = $2', [
    partyId,
    accountId,
  ]);
  const { rows } = await tx.query<{ account_id: string }>(
    'SELECT account_id FROM party_members WHERE party_id = $1 ORDER BY joined_at',
    [partyId],
  );
  if (rows.length <= 1) {
    await tx.query('DELETE FROM parties WHERE id = $1', [partyId]);
  } else {
    // Whoever has been in it longest leads it now, if its leader went.
    await tx.query(
      `UPDATE parties SET leader = $2 WHERE id = $1 AND leader NOT IN
         (SELECT account_id FROM party_members WHERE party_id = $1)`,
      [partyId, rows[0]!.account_id],
    );
  }
  return true;
}

async function partyIdOf(
  tx: Transaction,
  accountId: string,
  lock: boolean,
): Promise<string | null> {
  const { rows } = await tx.query<{ party_id: string }>(
    `SELECT party_id FROM party_members WHERE account_id = $1 ${lock ? 'FOR UPDATE' : ''}`,
    [accountId],
  );
  return rows[0]?.party_id ?? null;
}

async function memberCount(tx: Transaction, partyId: string): Promise<number> {
  const { rows } = await tx.query<{ n: string }>(
    'SELECT count(*)::text AS n FROM party_members WHERE party_id = $1',
    [partyId],
  );
  return Number(rows[0]?.n ?? 0);
}

/**
 * Marks [killer] with the skulls a kill earned, from the run they earned them in: a new skull sets
 * its count again rather than adding to it.
 */
export async function markKiller(
  tx: Transaction,
  killer: string,
  killerRun: string | null,
  unprovoked: boolean,
  betrayal: boolean,
): Promise<void> {
  if (unprovoked) {
    await tx.query(`UPDATE accounts SET red_skull_games = $2, red_skull_run = $3 WHERE id = $1`, [
      killer,
      RED_SKULL_GAMES,
      killerRun,
    ]);
  }
  if (betrayal) {
    await tx.query(
      `UPDATE accounts SET purple_skull_games = $2, purple_skull_run = $3 WHERE id = $1`,
      [killer, PURPLE_SKULL_GAMES, killerRun],
    );
  }
}

/**
 * Counts [accountId]'s skulls down by a game, for [runId] ending after [seconds] in the dungeon:
 * only a game of five minutes or more counts, and never the game a skull was earned in.
 */
export async function countGame(
  tx: Transaction,
  accountId: string,
  runId: string,
  seconds: number,
): Promise<void> {
  if (seconds < GAME_COUNTS_AFTER_SECONDS) return;
  await tx.query(
    `UPDATE accounts
        SET red_skull_games = CASE WHEN red_skull_run IS DISTINCT FROM $2
                                   THEN GREATEST(red_skull_games - 1, 0) ELSE red_skull_games END,
            purple_skull_games = CASE WHEN purple_skull_run IS DISTINCT FROM $2
                                      THEN GREATEST(purple_skull_games - 1, 0)
                                      ELSE purple_skull_games END
      WHERE id = $1`,
    [accountId, runId],
  );
}
