/**
 * Telemetry and crash reports (milestone 12c, decision 0063).
 *
 * What the owner chose on 2026-10-08: opt-in, to our own service, kept ninety days. So:
 * - **Only what a player agreed to.** The game sends nothing until its player says yes, and
 *   stops, and forgets what it held, the moment they say no.
 * - **Nobody in particular.** Each game makes a random id for this alone. It is not the
 *   account and not the install id the marks are made from, and no session goes with it, so
 *   nothing stored says who a player is or what they own.
 * - **Only what is listed.** Each kind of event has its fields named here, with their types and
 *   limits. A field nobody listed refuses the whole batch rather than being kept by accident.
 * - **Ninety days**, then forgotten; at once, when the game that sent it asks.
 */

import type { Database } from '../db.js';

/** How long anything sent is kept, in days, unless `TELEMETRY_KEEP_DAYS` says otherwise. */
export const TELEMETRY_KEEP_DAYS = 90;

/** The most events one batch may carry. */
export const BATCH_MOST = 50;

export type EventKind = 'session' | 'run' | 'performance' | 'error';

/** What one field may be: a choice of words, a bounded number, a short text, or yes or no. */
type Field =
  | { readonly words: readonly string[] }
  | { readonly whole: readonly [number, number] }
  | { readonly number: readonly [number, number] }
  | { readonly text: number }
  | { readonly flag: true };

/** Every field each kind of event may carry, and nothing else. */
export const EVENT_FIELDS: Readonly<Record<EventKind, Readonly<Record<string, Field>>>> = {
  session: {
    os: { words: ['windows', 'linux', 'macos', 'other'] },
    graphics: { words: ['integrated', 'discrete', 'virtual', 'cpu', 'other'] },
    quality: { words: ['low', 'medium', 'high'] },
    view: { words: ['2d', '3d'] },
    screen: { text: 12 },
  },
  run: {
    outcome: { words: ['extracted', 'died', 'abandoned'] },
    depth: { whole: [1, 99] },
    biome: { text: 40 },
    seconds: { whole: [0, 86_400] },
    online: { flag: true },
  },
  performance: {
    scene: { words: ['menu', 'camp', 'floor', 'online', 'other'] },
    fps_mean: { number: [0, 1000] },
    fps_low: { number: [0, 1000] },
    memory_mb: { whole: [0, 262_144] },
  },
  error: {
    message: { text: 300 },
    where: { text: 120 },
    count: { whole: [1, 1000] },
  },
};

export interface TelemetryEvent {
  readonly kind: EventKind;
  readonly at: string;
  readonly data: Record<string, unknown>;
}

/** Why [event] cannot be kept, or null when every field is listed and within its limits. */
export function eventProblem(event: TelemetryEvent): string | null {
  const fields = EVENT_FIELDS[event.kind];
  for (const [name, value] of Object.entries(event.data)) {
    const field = fields[name];
    if (field === undefined) return `${event.kind} carries no field ${name}`;
    if (!fits(field, value)) return `${event.kind}.${name} is out of its limits`;
  }
  return null;
}

function fits(field: Field, value: unknown): boolean {
  if ('words' in field) return typeof value === 'string' && field.words.includes(value);
  if ('whole' in field) {
    return Number.isInteger(value) && within(value as number, field.whole);
  }
  if ('number' in field) {
    return typeof value === 'number' && Number.isFinite(value) && within(value, field.number);
  }
  if ('text' in field) {
    // Plain printable text only: nothing that could carry a hidden instruction or break a log.
    return typeof value === 'string' && value.length <= field.text && /^[\x20-\x7e]*$/.test(value);
  }
  return typeof value === 'boolean';
}

function within(value: number, [least, most]: readonly [number, number]): boolean {
  return value >= least && value <= most;
}

/** When an event says it happened, or null for a time that is not one, or far from now. */
export function eventTime(at: string, now: Date = new Date()): Date | null {
  const time = new Date(at);
  if (Number.isNaN(time.getTime())) return null;
  // A game's clock may be off; one off by more than a week is not believed at all.
  const week = 7 * 24 * 60 * 60 * 1000;
  return Math.abs(time.getTime() - now.getTime()) > week ? null : time;
}

/** Keeps [events] sent by [install] on [build]. */
export async function keepEvents(
  db: Database,
  install: string,
  build: string,
  events: readonly { kind: EventKind; at: Date; data: Record<string, unknown> }[],
): Promise<void> {
  if (events.length === 0) return;
  const values: string[] = [];
  const params: unknown[] = [install, build];
  for (const event of events) {
    params.push(event.kind, event.at, JSON.stringify(event.data));
    const base = params.length - 2;
    values.push(`($1, $2, $${base}, $${base + 1}, $${base + 2}::jsonb)`);
  }
  await db.query(
    `INSERT INTO telemetry_events (install, build, kind, happened_at, data) VALUES ${values.join(', ')}`,
    params,
  );
}

export interface CrashReport {
  readonly install: string;
  readonly build: string;
  readonly platform: string;
  readonly at: Date;
  readonly summary: string;
  readonly logTail: string;
}

/** Keeps one crash report. */
export async function keepCrash(db: Database, crash: CrashReport): Promise<void> {
  await db.query(
    `INSERT INTO crash_reports (install, build, platform, happened_at, summary, log_tail)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [crash.install, crash.build, crash.platform, crash.at, crash.summary, crash.logTail],
  );
}

/** Forgets everything [install] sent. */
export async function forgetInstall(db: Database, install: string): Promise<void> {
  await db.query('DELETE FROM telemetry_events WHERE install = $1', [install]);
  await db.query('DELETE FROM crash_reports WHERE install = $1', [install]);
}

/** Forgets everything older than [days] days. How many rows went. */
export async function forgetOldTelemetry(
  db: Database,
  days: number = TELEMETRY_KEEP_DAYS,
): Promise<number> {
  const events = await db.query(
    `DELETE FROM telemetry_events WHERE received_at < now() - make_interval(days => $1)`,
    [days],
  );
  const crashes = await db.query(
    `DELETE FROM crash_reports WHERE received_at < now() - make_interval(days => $1)`,
    [days],
  );
  return (events.rowCount ?? 0) + (crashes.rowCount ?? 0);
}
