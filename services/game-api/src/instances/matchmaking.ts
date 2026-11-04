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
 *
 * A new seat opens a run in the instance with it (decision 0055), carrying what the player packed,
 * in the same transaction: a seat never exists without its run, nor a run without its seat. A run
 * whose player never comes in is cancelled, its gear sent home, rather than abandoned.
 */

import { createHash, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import { livingCharacterOf } from '../characters/characters.js';
import { biomeForDepth, type Catalogue } from '../content/catalogue.js';
import { inTransaction, type Database, type Transaction } from '../db.js';
import { mintRunSeed } from '../runs/manifest.js';
import { SAFE_BOX_CELLS } from '../runs/safe_box.js';
import { settleRun } from '../runs/settlement.js';
import { activeRun, CarryRefused, startRunIn, type Run } from '../runs/store.js';
import type { Launcher, LaunchRequest } from './launcher.js';
import { cancelRun, sweepInstance } from './runs.js';
import { partyKeyOf } from '../parties/parties.js';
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

export type PlayRefusal =
  | 'needs_name'
  | 'needs_character'
  | 'unavailable'
  | 'cannot_carry'
  | 'safe_box_too_full';

/** What the player packed in the camp: carried out of the stash, and what of it is in the safe
 *  box. */
export interface Packed {
  readonly carry: readonly string[];
  readonly safeBox: readonly string[];
}

const NOTHING_PACKED: Packed = { carry: [], safeBox: [] };

export class PlayRefused extends Error {
  constructor(
    readonly code: PlayRefusal,
    readonly items: readonly string[] = [],
  ) {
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
  catalogue: Catalogue,
  packed: Packed = NOTHING_PACKED,
): Promise<Seat> {
  const { rows } = await db.query<{ username: string | null }>(
    'SELECT username FROM accounts WHERE id = $1',
    [accountId],
  );
  const username = rows[0]?.username ?? null;
  // Others see the name over a delver, so nobody comes in without one.
  if (username === null) throw new PlayRefused('needs_name');
  // Nor without a character, whose class the delver's body is (decision 0069): one is made in
  // the camp, where its kit lands in the stash.
  if ((await livingCharacterOf(db, accountId)) === null) throw new PlayRefused('needs_character');
  const carried = new Set(packed.carry);
  const boxed = [...new Set(packed.safeBox)];
  const stray = boxed.filter((id) => !carried.has(id));
  if (stray.length > 0) throw new PlayRefused('cannot_carry', stray);
  // Four cells never hold more than four things; the footprints are counted as the run opens.
  if (boxed.length > SAFE_BOX_CELLS) throw new PlayRefused('safe_box_too_full');
  await closeStaleRun(db, catalogue, accountId);

  const chosen = await inTransaction(db, (tx) =>
    choose(tx, launcher, rules, accountId, catalogue, packed),
  );
  if (chosen.launch !== null) {
    await start(db, catalogue, launcher, chosen.launch);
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

/**
 * Closes a run this account left open without a seat to go back to: one from before instances,
 * one whose instance ended without settling it, or one whose ticket ran out before its player
 * came in. A run that never began is cancelled and its gear goes home; any other is abandoned,
 * as walking away from the dark always is.
 */
async function closeStaleRun(db: Database, catalogue: Catalogue, accountId: string): Promise<void> {
  const run = await activeRun(db, accountId);
  if (run === null) return;
  if (run.instanceId === null) {
    await settleRun(db, catalogue, run, 'abandoned');
    return;
  }
  const { rows } = await db.query<{
    state: string;
    joined_at: Date | null;
    status: string;
    lapsed: boolean;
  }>(
    `SELECT s.state, s.joined_at, i.status,
            (s.state = 'assigned' AND s.assigned_at < now() - make_interval(secs => $3)) AS lapsed
       FROM instance_seats s JOIN instances i ON i.id = s.instance_id
      WHERE s.instance_id = $1 AND s.account_id = $2`,
    [run.instanceId, accountId, TICKET_SECONDS + 30],
  );
  const seat = rows[0];
  // Still seated: PLAY gives that instance back, and the run goes on in it. A seat whose ticket
  // ran out before its player came in is let go, as matchmaking lets it go.
  const seated = seat !== undefined && seat.state !== 'gone' && seat.status !== 'ended';
  if (seated && !seat.lapsed) return;
  if (seat === undefined || seat.joined_at === null) {
    await cancelRun(db, catalogue, run);
    if (seated) {
      await db.query(
        `UPDATE instance_seats SET state = 'gone', updated_at = now()
          WHERE instance_id = $1 AND account_id = $2 AND state = 'assigned'`,
        [run.instanceId, accountId],
      );
    }
    return;
  }
  // Its instance server left it open: lying on that floor while the instance runs, so cover
  // still pays when it ends; lost under the usual cover once it has ended.
  await settleRun(
    db,
    catalogue,
    run,
    'abandoned',
    null,
    new Date(),
    seat.status === 'ended' ? null : run.instanceId,
  );
}

async function choose(
  tx: Transaction,
  launcher: Launcher,
  rules: InstanceRules,
  accountId: string,
  catalogue: Catalogue,
  packed: Packed,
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

  // A party goes down together (decision 0056): wherever one of its members already is, the rest
  // follow, even once the window has shut. A player in no party is a party of one.
  const partyKey = await partyKeyOf(tx, accountId);
  const followed = await tx.query<{ id: string; host: string; port: number; status: string }>(
    `SELECT i.id, i.host, i.port, i.status
       FROM instance_seats s JOIN instances i ON i.id = s.instance_id
      WHERE s.party_key = $1 AND s.state <> 'gone' AND i.status IN ('starting', 'running')
      LIMIT 1 FOR UPDATE OF i`,
    [partyKey],
  );
  const open =
    followed.rows[0] !== undefined
      ? followed
      : await tx.query<{ id: string; host: string; port: number; status: string }>(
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
    // What its sources hold is rolled from a seed of its own that never leaves this service.
    const lootSeed = mintRunSeed();
    const created = await tx.query<{ id: string; host: string; port: number; status: string }>(
      `INSERT INTO instances (floor, seed, host, port, token_hash, open_until, loot_seed)
       VALUES ($1, $2, $3, $4, $5, now() + make_interval(secs => $6), $7)
       RETURNING id, host, port, status`,
      [
        rules.floor,
        seed,
        launcher.publicHost,
        port,
        hashToken(token),
        rules.windowSeconds,
        lootSeed.toString(),
      ],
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
        SET state = 'assigned', party_key = EXCLUDED.party_key, assigned_at = now(),
            updated_at = now(), joined_at = NULL`,
    [instance.id, accountId, partyKey],
  );
  await openRun(tx, catalogue, rules, accountId, instance.id, packed);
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

/**
 * Opens the run that goes with a new seat, carrying what was packed out of the stash. Refused,
 * with nothing written at all, when any of it is not this account's or not in its stash.
 */
async function openRun(
  tx: Transaction,
  catalogue: Catalogue,
  rules: InstanceRules,
  accountId: string,
  instanceId: string,
  packed: Packed,
): Promise<Run> {
  const found = biomeForDepth(catalogue, rules.floor);
  if (found === null) throw new PlayRefused('unavailable');
  const [biomeName, biome] = found;
  let run: Run;
  try {
    run = await startRunIn(tx, accountId, biomeName, biome, packed.carry, instanceId);
  } catch (error) {
    if (error instanceof CarryRefused) throw new PlayRefused('cannot_carry', error.itemIds);
    throw error;
  }
  const boxed = [...new Set(packed.safeBox)];
  if (boxed.length > 0) {
    const { rows } = await tx.query<{ definition: string }>(
      `SELECT definition FROM items WHERE id = ANY($1::uuid[]) AND run_id = $2`,
      [boxed, run.id],
    );
    let cells = 0;
    for (const row of rows) {
      const size = catalogue.items.get(row.definition)?.gridSize ?? [SAFE_BOX_CELLS, 1];
      cells += size[0] * size[1];
    }
    if (cells > SAFE_BOX_CELLS) throw new PlayRefused('safe_box_too_full');
    await tx.query(
      `UPDATE items SET in_safe_box = (id = ANY($2::uuid[])) WHERE run_id = $1 AND location = 'run'`,
      [run.id, boxed],
    );
  }
  return run;
}

/** Starts the instance `request` names; an instance that will not start is ended, its seats gone. */
async function start(
  db: Database,
  catalogue: Catalogue,
  launcher: Launcher,
  request: LaunchRequest,
): Promise<void> {
  try {
    await launcher.launch(request);
  } catch (error) {
    launcher.release(request.port);
    // Nobody came in, so every run in it is cancelled and its gear goes home.
    await endInstance(db, catalogue, request.instanceId);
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

/**
 * Marks an instance ended and every seat in it gone, and settles whatever it left open: runs still
 * active in it, and what lies on its floors (see [sweepInstance]).
 */
export async function endInstance(
  db: Database,
  catalogue: Catalogue,
  instanceId: string,
): Promise<void> {
  await db.query(
    `UPDATE instances SET status = 'ended', ended_at = COALESCE(ended_at, now()) WHERE id = $1`,
    [instanceId],
  );
  await db.query(
    `UPDATE instance_seats SET state = 'gone', updated_at = now()
      WHERE instance_id = $1 AND state <> 'gone'`,
    [instanceId],
  );
  await sweepInstance(db, catalogue, instanceId);
}

/**
 * Takes what an instance server reports, if `token` is its own credential. Whether it was.
 * A player's seat follows what happened to them: in, dropped, back in, or gone.
 */
export async function takeEvents(
  db: Database,
  catalogue: Catalogue,
  instanceId: string,
  token: string,
  events: readonly InstanceEvent[],
): Promise<boolean> {
  if ((await credentialOf(db, instanceId, token)) === 'unauthorised') return false;
  const states: Record<Exclude<InstanceEventKind, 'ended'>, string> = {
    joined: 'in',
    rejoined: 'in',
    dropped: 'dropped',
    gone: 'gone',
  };
  for (const event of events) {
    if (event.kind === 'ended') {
      await endInstance(db, catalogue, instanceId);
      continue;
    }
    if (event.accountId === undefined) continue;
    await db.query(
      `UPDATE instance_seats SET state = $3, updated_at = now(),
              joined_at = CASE WHEN $3 = 'in' THEN COALESCE(joined_at, now()) ELSE joined_at END
        WHERE instance_id = $1 AND account_id = $2 AND state <> 'gone'`,
      [instanceId, event.accountId, states[event.kind]],
    );
  }
  return true;
}

/**
 * Whether [token] is [instanceId]'s own credential: the random token its server was started with,
 * kept here only as a hash and compared in constant time. 'ended' for the right credential of an
 * instance that is over.
 */
export async function credentialOf(
  db: Database,
  instanceId: string,
  token: string,
): Promise<'running' | 'ended' | 'unauthorised'> {
  const { rows } = await db.query<{ token_hash: Buffer; status: string }>(
    'SELECT token_hash, status FROM instances WHERE id = $1',
    [instanceId],
  );
  const known = rows[0];
  if (known === undefined || !sameHash(known.token_hash, hashToken(token))) return 'unauthorised';
  return known.status === 'ended' ? 'ended' : 'running';
}

/** Ends every instance not yet ended, for a launcher that has just started and holds none. */
export async function endOrphanedInstances(db: Database, catalogue: Catalogue): Promise<number> {
  const { rows } = await db.query<{ id: string }>(
    `SELECT id FROM instances WHERE status <> 'ended'`,
  );
  for (const row of rows) await endInstance(db, catalogue, row.id);
  return rows.length;
}

export function hashToken(token: string): Buffer {
  return createHash('sha256').update(token).digest();
}

function sameHash(a: Buffer, b: Buffer): boolean {
  return a.length === b.length && timingSafeEqual(a, b);
}
