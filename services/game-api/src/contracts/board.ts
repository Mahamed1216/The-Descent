/**
 * Which contracts are on the board, and when it turns over.
 *
 * The board is the same for every player and is chosen from the date alone, so it is never
 * stored and two servers always agree on it. Days and weeks are UTC; a week is an ISO week,
 * turning over at midnight between Sunday and Monday.
 *
 * Knowing tomorrow's board in advance buys nothing: a contract is counted only from runs
 * settled while it is on the board.
 */

import { Rng } from '../content/rng.js';
import type { Cadence, Contract, ContractBook, Tier } from './book.js';

const DAY_MS = 24 * 60 * 60 * 1000;

/** '2026-10-04': the daily board's period. */
export function dayOf(now: Date): string {
  return now.toISOString().slice(0, 10);
}

/** '2026-W40': the weekly board's period, by ISO week numbering. */
export function weekOf(now: Date): string {
  const day = startOfDay(now);
  // The ISO week belongs to the year its Thursday falls in.
  const weekday = (day.getUTCDay() + 6) % 7;
  const thursday = new Date(day.getTime() + (3 - weekday) * DAY_MS);
  const yearStart = Date.UTC(thursday.getUTCFullYear(), 0, 1);
  const week = Math.floor((thursday.getTime() - yearStart) / DAY_MS / 7) + 1;
  return `${thursday.getUTCFullYear()}-W${String(week).padStart(2, '0')}`;
}

export function periodOf(cadence: Cadence, now: Date): string {
  return cadence === 'daily' ? dayOf(now) : weekOf(now);
}

/** When the board for `cadence` next turns over. */
export function turnsOver(cadence: Cadence, now: Date): Date {
  const day = startOfDay(now);
  if (cadence === 'daily') return new Date(day.getTime() + DAY_MS);
  const weekday = (day.getUTCDay() + 6) % 7;
  return new Date(day.getTime() + (7 - weekday) * DAY_MS);
}

/** When a period's board turned over, or null for a string that names no period. */
export function endOfPeriod(period: string): Date | null {
  const daily = /^(\d{4})-(\d{2})-(\d{2})$/.exec(period);
  if (daily !== null) {
    const start = new Date(`${period}T00:00:00.000Z`);
    return Number.isNaN(start.getTime()) || dayOf(start) !== period
      ? null
      : new Date(start.getTime() + DAY_MS);
  }
  const weekly = /^(\d{4})-W(\d{2})$/.exec(period);
  if (weekly === null) return null;
  const year = Number(weekly[1]);
  const week = Number(weekly[2]);
  // The Monday of ISO week 1 is the Monday on or before the 4th of January.
  const fourth = Date.UTC(year, 0, 4);
  const mondayOfWeekOne = fourth - ((new Date(fourth).getUTCDay() + 6) % 7) * DAY_MS;
  const end = new Date(mondayOfWeekOne + week * 7 * DAY_MS);
  return weekOf(new Date(end.getTime() - DAY_MS)) === period ? end : null;
}

/** The cadence a period belongs to, read from its shape. */
export function cadenceOfPeriod(period: string): Cadence {
  return period.includes('W') ? 'weekly' : 'daily';
}

/** The contracts on the `cadence` board for `period`, routine ones first. */
export function boardFor(book: ContractBook, cadence: Cadence, period: string): Contract[] {
  const rng = new Rng(0).derive(`board:${cadence}:${period}`);
  const chosen: Contract[] = [];
  for (const tier of ['routine', 'hard'] as Tier[]) {
    const pool = [...book.contracts.values()]
      .filter((contract) => contract.cadence === cadence && contract.tier === tier)
      .sort((a, b) => (a.id < b.id ? -1 : 1));
    chosen.push(...rng.shuffle(pool).slice(0, book.board[cadence][tier]));
  }
  return chosen;
}

function startOfDay(now: Date): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
}
