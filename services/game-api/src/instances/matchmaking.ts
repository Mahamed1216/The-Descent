/**
 * Matchmaking (decision 0054, milestone 11c of the Phase 11 plan): rolling instances, as the owner
 * chose on 7 October 2026.
 *
 * - **PLAY seats the player at once.** In the instance still taking parties that holds the most of
 *   them, so instances fill; or, when none is taking parties, in a new one started for them. Nobody
 *   ever waits for anybody, beyond the moment a new instance takes to start.
 * - **An instance takes parties** for its first minutes (the window) and up to six of them. After
 *   that it takes nobody new, and runs until its last player is gone.
 * - **Players who press PLAY close together** land in the same instance: the first starts it, and
 *   the next joins it while it is still starting.
 * - **A dropped player finds their delver again.** An account holds one live seat; PLAY while it
 *   has one answers with that instance and a fresh ticket.
 * - **Nobody is told how many are inside.** That uncertainty is the point.
 *
 * The decision is made under a database lock, so two players asking at once can never start two
 * instances where one would do, nor overfill one.
 */

import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import { inTransaction, type Database, type Transaction } from '../db.js';
import type { Launcher, LaunchRequest } from './launcher.js';
import { mintTicket, TICKET_SECONDS } from './tickets.js';

export interface InstanceRules {
  /** How long a new instance takes parties, in seconds. */
  readonly windowSeconds: number;
  /** The most parties an instance takes. */
  readonly maxParties: number;
  /** The floor instances start on. */
  readonly floor: number;
  /** The secret tickets are signed with. */
  readonly ticketSecret: string;
  /** How long a player waits for an instance someone else is starting, in milliseconds. */
  readonly startWaitMs?: number;
}

export type PlayRefusal = 'needs_name' | 'unavailable';

export class PlayRefused extends Error {
  constructor(readonly code: PlayRefusal) {
    super(code);
  }
}

/** Where a player is seated, and the ticket that lets them in. */
export interface Seat {
  readonly instanceId: string;
  readonly host: string;
  readonly port: number;
  readonly ticket: string;
  /** Whether it is the instance their delver was already in. */
  readonly rejoining: boolean;
}

/** What an instance server reports about its players. */
export type InstanceEventKind = 'joined' | 'dropped' | 'rejoined' | 'gone' | 'ended';

export interface InstanceEvent {
  readonly kind: InstanceEventKind;
  readonly accountId?: string;
}

interface Chosen {
  readonly instanceId: string;
  readonly host: string;
  readonly port: number;
  readonly status: string;
  readonly partyKey: string;
  readonly rejoining: boolean;
  readonly launch: LaunchRequest | null;
}

/** Seats `accountId` in an instance, starting one if none is taking parties. */
export async function play(
  db: Database,
  launcher: Launcher,
  rules: InstanceRules,
  accountId: string,
): Promise<Seat> {
  const { rows } = await db.query<{ username: string | null }>(
    'SELECT username FROM accounts WHERE id = $1',
    [accountId],
  );
  const username = rows[0]?.username ?? null;
  // Others see the name over a delver, so nobody comes in without one.
  if (username === null) throw new PlayRefused('needs_name');

  const chosen = await inTransaction(db, (tx) => choose(tx, launcher, rules, accountId));
  if (chosen.launch !== null) {
    await start(db, launcher, chosen.launch);
  } else if (chosen.status === 'starting') {
    await waitUntilRunning(db, chosen.instanceId, rules.startWaitMs ?? 30_000);
  }
  return {
    instanceId: chosen.instanceId,
    host: chosen.host,
    port: chosen.port,
    ticket: mintTicket(
      { accountId, username, partyKey: chosen.partyKey, instanceId: chosen.instanceId },
      rules.ticketSecret,
    ),
    rejoining: chosen.rejoining,
  };
}

async function choose(
  tx: Transaction,
  launcher: Launcher,
  rules: InstanceRules,
  accountId: string,
): Promise<Chosen> {
  await tx.query("SELECT pg_advisory_xact_lock(hashtext('instance_matchmaking'))");
  // A seat given out and never taken is let go once its ticket can no longer be used.
  await tx.query(
    `UPDATE instance_seats SET state = 'gone', updated_at = now()
      WHERE state = 'assigned' AND assigned_at < now() - make_interval(secs => $1)`,
    [TICKET_SECONDS + 30],
  );
  // Seats in instances that have ended are gone, whatever was last heard.
  await tx.query(
    `UPDATE instance_seats s SET state = 'gone', updated_at = now()
       FROM instances i
      WHERE i.id = s.instance_id AND s.account_id = $1 AND s.state <> 'gone' AND i.status = 'ended'`,
    [accountId],
  );

  const held = await tx.query<{
    id: string;
    host: string;
    port: number;
    status: string;
    party_key: string;
  }>(
    `SELECT i.id, i.host, i.port, i.status, s.party_key
       FROM instance_seats s JOIN instances i ON i.id = s.instance_id
      WHERE s.account_id = $1 AND s.state <> 'gone'`,
    [accountId],
  );
  const seat = held.rows[0];
  if (seat !== undefined) {
    // The instance their delver is in; a seat given out again starts its clock again.
    await tx.query(
      `UPDATE instance_seats SET assigned_at = now(), updated_at = now()
        WHERE instance_id = $1 AND account_id = $2 AND state = 'assigned'`,
      [seat.id, accountId],
    );
    return {
      instanceId: seat.id,
      host: seat.host,
      port: seat.port,
      status: seat.status,
      partyKey: seat.party_key,
      rejoining: true,
      launch: null,
    };
  }

  // Alone until parties exist (milestone 11e): a player's party is themselves.
  const partyKey = accountId;
  const open = await tx.query<{ id: string; host: string; port: number; status: string }>(
    `SELECT id, host, port, status FROM instances
      WHERE status IN ('starting', 'running') AND open_until > now() AND parties < $1
      ORDER BY parties DESC, created_at ASC
      LIMIT 1 FOR UPDATE`,
    [rules.maxParties],
  );
  let instance = open.rows[0];
  let launch: LaunchRequest | null = null;
  if (instance === undefined) {
    const port = launcher.reserve();
    if (port === null) throw new PlayRefused('unavailable');
    const token = randomBytes(32).toString('hex');
    const seed = randomInt(1, 2 ** 31 - 1);
    const created = await tx.query<{ id: string; host: string; port: number; status: string }>(
      `INSERT INTO instances (floor, seed, host, port, token_hash, open_until)
       VALUES ($1, $2, $3, $4, $5, now() + make_interval(secs => $6))
       RETURNING id, host, port, status`,
      [rules.floor, seed, launcher.publicHost, port, hashToken(token), rules.windowSeconds],
    );
    instance = created.rows[0];
    if (instance === undefined) throw new Error('an instance was not created');
    launch = {
      instanceId: instance.id,
      seed,
      floor: rules.floor,
      port,
      token,
      windowSeconds: rules.windowSeconds,
    };
  }
  // A party new to the instance takes one of its places.
  const party = await tx.query(
    `SELECT 1 FROM instance_seats WHERE instance_id = $1 AND party_key = $2 AND state <> 'gone' LIMIT 1`,
    [instance.id, partyKey],
  );
  if (party.rows.length === 0) {
    await tx.query('UPDATE instances SET parties = parties + 1 WHERE id = $1', [instance.id]);
  }
  await tx.query(
    `INSERT INTO instance_seats (instance_id, account_id, party_key) VALUES ($1, $2, $3)
     ON CONFLICT (instance_id, account_id) DO UPDATE
        SET state = 'assigned', party_key = EXCLUDED.party_key, assigned_at = now(), updated_at = now()`,
    [instance.id, accountId, partyKey],
  );
  return {
    instanceId: instance.id,
    host: instance.host,
    port: instance.port,
    status: instance.status,
    partyKey,
    rejoining: false,
    launch,
  };
}

/** Starts the instance `request` names; an instance that will not start is ended, its seats gone. */
async function start(db: Database, launcher: Launcher, request: LaunchRequest): Promise<void> {
  try {
    await launcher.launch(request);
  } catch (error) {
    launcher.release(request.port);
    await endInstance(db, request.instanceId);
    throw new PlayRefused('unavailable');
  }
  await db.query(`UPDATE instances SET status = 'running' WHERE id = $1 AND status = 'starting'`, [
    request.instanceId,
  ]);
}

async function waitUntilRunning(db: Database, instanceId: string, waitMs: number): Promise<void> {
  const until = Date.now() + waitMs;
  while (Date.now() < until) {
    const { rows } = await db.query<{ status: string }>(
      'SELECT status FROM instances WHERE id = $1',
      [instanceId],
    );
    if (rows[0]?.status === 'running') return;
    if (rows[0]?.status !== 'starting') break;
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
  throw new PlayRefused('unavailable');
}

/** Marks an instance ended, and every seat in it gone. */
export async function endInstance(db: Database, instanceId: string): Promise<void> {
  await db.query(
    `UPDATE instances SET status = 'ended', ended_at = COALESCE(ended_at, now()) WHERE id = $1`,
    [instanceId],
  );
  await db.query(
    `UPDATE instance_seats SET state = 'gone', updated_at = now()
      WHERE instance_id = $1 AND state <> 'gone'`,
    [instanceId],
  );
}

/**
 * Takes what an instance server reports, if `token` is its own credential. Whether it was.
 * A player's seat follows what happened to them: in, dropped, back in, or gone.
 */
export async function takeEvents(
  db: Database,
  instanceId: string,
  token: string,
  events: readonly InstanceEvent[],
): Promise<boolean> {
  const { rows } = await db.query<{ token_hash: Buffer; status: string }>(
    'SELECT token_hash, status FROM instances WHERE id = $1',
    [instanceId],
  );
  const known = rows[0];
  if (known === undefined || !sameHash(known.token_hash, hashToken(token))) return false;
  const states: Record<Exclude<InstanceEventKind, 'ended'>, string> = {
    joined: 'in',
    rejoined: 'in',
    dropped: 'dropped',
    gone: 'gone',
  };
  for (const event of events) {
    if (event.kind === 'ended') {
      await endInstance(db, instanceId);
      continue;
    }
    if (event.accountId === undefined) continue;
    await db.query(
      `UPDATE instance_seats SET state = $3, updated_at = now()
        WHERE instance_id = $1 AND account_id = $2 AND state <> 'gone'`,
      [instanceId, event.accountId, states[event.kind]],
    );
  }
  return true;
}

/** Ends every instance not yet ended, for a launcher that has just started and holds none. */
export async function endOrphanedInstances(db: Database): Promise<number> {
  const { rows } = await db.query<{ id: string }>(
    `SELECT id FROM instances WHERE status <> 'ended'`,
  );
  for (const row of rows) await endInstance(db, row.id);
  return rows.length;
}

export function hashToken(token: string): Buffer {
  return createHash('sha256').update(token).digest();
}

function sameHash(a: Buffer, b: Buffer): boolean {
  return a.length === b.length && timingSafeEqual(a, b);
}
