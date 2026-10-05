/**
 * Contracts and bounties (decision 0037): the board, progress from settled runs, and
 * collecting, with the token paid from the treasury inside the daily caps.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  asDevice,
  declareTypicalFloor,
  registerDevice,
  startHarness,
  testCatalogue,
  truncateAll,
  type Harness,
  type RegisteredDevice,
} from './helpers.js';
import { linkWallet, recordHolding } from '../src/economy/entry.js';
import { audit, balanceOf, purseFor, systemPurse } from '../src/economy/ledger.js';
import { goldOf } from '../src/economy/gold.js';
import { loadContractBook, readContractBook, type ContractBook } from '../src/contracts/book.js';
import {
  boardFor,
  dayOf,
  endOfPeriod,
  periodOf,
  turnsOver,
  weekOf,
} from '../src/contracts/board.js';
import { advanceOf, factsOf, type RunFacts } from '../src/contracts/progress.js';
import { inTransaction } from '../src/db.js';
import { allowanceFor, collect, ContractRefused } from '../src/contracts/payout.js';

const ONE = 10n ** 18n;
const BIOME = 'forgotten_catacombs';
/** The typical catacomb floor: twenty urns, then its bodies from index 20 (rattler, warrior,
 *  hulk, in turn), then two piles of gold. */
const FIRST_BODY = 20;

/** A board where every contract is always on it, so a test knows what it is playing for. */
function smallBookDocument(): Record<string, unknown> {
  return {
    schema_version: 1,
    board: { daily: { routine: 1, hard: 1 }, weekly: { routine: 1, hard: 1 } },
    grace_days: 3,
    contracts: [
      {
        id: 'two_rattlers',
        cadence: 'daily',
        tier: 'routine',
        title: 'Two Rattlers',
        text: 'Two skeleton rattlers.',
        goal: { kind: 'slay', creatures: ['skeleton_rattler'], count: 2, single_run: true },
        reward: { gold: 50 },
      },
      {
        id: 'come_home',
        cadence: 'daily',
        tier: 'hard',
        title: 'Come Home',
        text: 'Extract once.',
        goal: { kind: 'extract', count: 1 },
        reward: { token: '10' },
      },
      {
        id: 'search_three',
        cadence: 'weekly',
        tier: 'routine',
        title: 'Search Three',
        text: 'Search three containers.',
        goal: { kind: 'open', count: 3 },
        reward: { gold: 100 },
      },
      {
        id: 'first_floor',
        cadence: 'weekly',
        tier: 'hard',
        title: 'First Floor',
        text: 'Reach the first floor.',
        goal: { kind: 'reach', depth: 1 },
        reward: { token: '60' },
      },
    ],
  };
}

let harness: Harness;
let book: ContractBook;

beforeAll(async () => {
  book = readContractBook(smallBookDocument(), await testCatalogue());
  harness = await startHarness({ contracts: book });
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

async function player(): Promise<RegisteredDevice> {
  const device = await registerDevice(harness.app);
  const wallet = `0x${device.accountId.replace(/-/g, '').padEnd(40, '0')}`;
  await linkWallet(harness.db, device.accountId, wallet);
  await recordHolding(harness.db, wallet, String(100_000n * ONE), 'chain');
  return device;
}

async function post(
  device: RegisteredDevice,
  url: string,
  payload: Record<string, unknown> = {},
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'POST',
    url,
    headers: asDevice(device),
    payload,
  });
  return { status: response.statusCode, body: response.json() };
}

/** Plays a run: searches the given sources of a typical floor, then ends it `how`. */
async function play(
  device: RegisteredDevice,
  claims: number[],
  how: 'extract' | 'die' | 'abandon' = 'extract',
): Promise<Record<string, unknown>> {
  const started = await post(device, '/v1/runs', { biome: BIOME });
  const runId = (started.body['run'] as { id: string }).id;
  await declareTypicalFloor(harness.app, device, runId, BIOME);
  for (const index of claims) {
    const claim = await post(device, `/v1/runs/${runId}/claims`, { index });
    expect(claim.status).toBeLessThan(300);
  }
  const ended = await post(device, `/v1/runs/${runId}/${how}`);
  expect(ended.status).toBe(200);
  return ended.body['settlement'] as Record<string, unknown>;
}

interface BoardView {
  daily: { period: string; contracts: ContractView[] };
  weekly: { period: string; contracts: ContractView[] };
  owed: ContractView[];
  tokens: { funded: boolean; accountLeft: string | null; totalLeft: string | null };
}

interface ContractView {
  id: string;
  period: string;
  progress: number;
  target: number;
  completed: boolean;
  collected: boolean;
}

async function boardOf(device: RegisteredDevice): Promise<BoardView> {
  const response = await harness.app.inject({
    method: 'GET',
    url: '/v1/contracts',
    headers: asDevice(device),
  });
  expect(response.statusCode).toBe(200);
  return response.json() as BoardView;
}

function find(board: BoardView, id: string): ContractView {
  const all = [...board.daily.contracts, ...board.weekly.contracts, ...board.owed];
  const found = all.find((contract) => contract.id === id);
  if (found === undefined) throw new Error(`${id} is not on the board`);
  return found;
}

const DAILY = (): string => periodOf('daily', new Date());
const WEEKLY = (): string => periodOf('weekly', new Date());

describe('the board', () => {
  it('numbers days and ISO weeks as the calendar does', () => {
    expect(dayOf(new Date('2026-10-04T23:59:59Z'))).toBe('2026-10-04');
    expect(weekOf(new Date('2026-10-04T12:00:00Z'))).toBe('2026-W40');
    expect(weekOf(new Date('2026-10-05T00:00:00Z'))).toBe('2026-W41');
    expect(weekOf(new Date('2026-01-01T00:00:00Z'))).toBe('2026-W01');
    expect(weekOf(new Date('2027-01-01T00:00:00Z'))).toBe('2026-W53');
    expect(weekOf(new Date('2024-12-30T00:00:00Z'))).toBe('2025-W01');
  });

  it('turns over at midnight, and weekly between Sunday and Monday', () => {
    const sunday = new Date('2026-10-04T15:00:00Z');
    expect(turnsOver('daily', sunday).toISOString()).toBe('2026-10-05T00:00:00.000Z');
    expect(turnsOver('weekly', sunday).toISOString()).toBe('2026-10-05T00:00:00.000Z');
    const monday = new Date('2026-10-05T00:00:00Z');
    expect(turnsOver('weekly', monday).toISOString()).toBe('2026-10-12T00:00:00.000Z');
    expect(endOfPeriod('2026-W40')?.toISOString()).toBe('2026-10-05T00:00:00.000Z');
    expect(endOfPeriod('2026-10-04')?.toISOString()).toBe('2026-10-05T00:00:00.000Z');
    expect(endOfPeriod('2026-W60')).toBeNull();
    expect(endOfPeriod('2026-02-30')).toBeNull();
  });

  it('is the same for everyone on a day, and changes from day to day', async () => {
    const real = await loadContractBook(await testCatalogue());
    const ids = (period: string) => boardFor(real, 'daily', period).map((c) => c.id);
    expect(ids('2026-10-04')).toEqual(ids('2026-10-04'));
    expect(ids('2026-10-04')).toHaveLength(4);
    const days = ['2026-10-04', '2026-10-05', '2026-10-06', '2026-10-07', '2026-10-08'];
    expect(new Set(days.map((day) => ids(day).join())).size).toBeGreaterThan(1);
    const weekly = boardFor(real, 'weekly', '2026-W40');
    expect(weekly.filter((c) => c.tier === 'routine')).toHaveLength(2);
    expect(weekly.filter((c) => c.tier === 'hard')).toHaveLength(2);
  });

  it('refuses a contract the game could never finish, or one that pays the wrong coin', async () => {
    const catalogue = await testCatalogue();
    const broken = (change: (contract: Record<string, unknown>) => void) => {
      const document = smallBookDocument();
      change((document['contracts'] as Record<string, unknown>[])[0] as Record<string, unknown>);
      return () => readContractBook(document, catalogue);
    };
    expect(broken((c) => (c['goal'] = { kind: 'slay', creatures: ['dragon'], count: 1 }))).toThrow(
      /no biome has a creature/,
    );
    expect(broken((c) => (c['reward'] = { token: '5' }))).toThrow(/routine pays gold/);
    expect(broken((c) => (c['goal'] = { kind: 'explore', biome: 'moon', count: 1 }))).toThrow(
      /no biome called/,
    );
    expect(broken((c) => (c['goal'] = { kind: 'reach', depth: 0 }))).toThrow(/depth/);
  });

  it('reads the shipped contracts without complaint', async () => {
    const real = await loadContractBook(await testCatalogue());
    expect(real.contracts.size).toBeGreaterThanOrEqual(20);
  });
});

describe('progress', () => {
  const facts: RunFacts = {
    depth: 4,
    biomes: new Set(['forgotten_catacombs', 'plague_warrens']),
    slain: new Map([
      ['skeleton_rattler', 3],
      ['bone_hulk', 1],
    ]),
    opened: 7,
    finds: [0, 2, 3, 5],
  };

  it('counts each kind of goal from what the run did', () => {
    expect(
      advanceOf({ kind: 'slay', creatures: ['skeleton_rattler', 'bone_hulk'], count: 9 }, facts),
    ).toBe(4);
    expect(advanceOf({ kind: 'reach', depth: 4 }, facts)).toBe(1);
    expect(advanceOf({ kind: 'reach', depth: 5 }, facts)).toBe(0);
    expect(advanceOf({ kind: 'explore', biome: 'plague_warrens', count: 1 }, facts)).toBe(1);
    expect(advanceOf({ kind: 'open', count: 20 }, facts)).toBe(7);
    expect(advanceOf({ kind: 'extract', count: 2 }, facts)).toBe(1);
    expect(advanceOf({ kind: 'find', rarity: 3, count: 5 }, facts)).toBe(2);
  });

  it('counts nothing from a run shallower than a contract asks', () => {
    expect(advanceOf({ kind: 'open', count: 20, min_depth: 4 }, facts)).toBe(7);
    expect(advanceOf({ kind: 'open', count: 20, min_depth: 5 }, facts)).toBe(0);
    expect(advanceOf({ kind: 'extract', count: 3, min_depth: 5 }, facts)).toBe(0);
  });

  it('keeps the best run, rather than adding runs, for a goal met in one descent', async () => {
    const device = await player();
    await play(device, [FIRST_BODY]);
    await play(device, [FIRST_BODY]);
    expect(find(await boardOf(device), 'two_rattlers')).toMatchObject({
      progress: 1,
      completed: false,
    });
    await play(device, [FIRST_BODY, FIRST_BODY + 3]);
    expect(find(await boardOf(device), 'two_rattlers')).toMatchObject({
      progress: 2,
      completed: true,
    });
  });

  it('moves with an extraction, from the bodies searched and containers opened', async () => {
    const device = await player();
    const settlement = await play(device, [0, 1, FIRST_BODY, FIRST_BODY + 3]);
    const board = await boardOf(device);
    expect(find(board, 'two_rattlers')).toMatchObject({ progress: 2, completed: true });
    expect(find(board, 'search_three')).toMatchObject({ progress: 2, completed: false });
    expect(find(board, 'come_home')).toMatchObject({ completed: true });
    expect(find(board, 'first_floor')).toMatchObject({ completed: true });
    const moved = settlement['contracts'] as { id: string; completed: boolean }[];
    expect(moved.map((c) => c.id).sort()).toEqual(
      ['come_home', 'first_floor', 'search_three', 'two_rattlers'].sort(),
    );
  });

  it('does not move for a death or for walking away', async () => {
    const device = await player();
    await play(device, [0, 1, 2, FIRST_BODY, FIRST_BODY + 3], 'die');
    await play(device, [0, 1, 2, FIRST_BODY, FIRST_BODY + 3], 'abandon');
    const board = await boardOf(device);
    for (const id of ['two_rattlers', 'search_three', 'come_home', 'first_floor']) {
      expect(find(board, id)).toMatchObject({ progress: 0, completed: false });
    }
  });

  it('counts a run once, however often it is settled', async () => {
    const device = await player();
    const started = await post(device, '/v1/runs', { biome: BIOME });
    const runId = (started.body['run'] as { id: string }).id;
    await declareTypicalFloor(harness.app, device, runId, BIOME);
    await post(device, `/v1/runs/${runId}/claims`, { index: 0 });
    for (let attempt = 0; attempt < 3; attempt += 1) {
      await post(device, `/v1/runs/${runId}/extract`);
    }
    expect(find(await boardOf(device), 'search_three').progress).toBe(1);
  });

  it('adds up across runs, and stops at the target', async () => {
    const device = await player();
    await play(device, [0, 1]);
    await play(device, [0, 1]);
    expect(find(await boardOf(device), 'search_three')).toMatchObject({
      progress: 3,
      target: 3,
      completed: true,
    });
  });
});

describe('finds', () => {
  it('counts what a run found and banked, never what it carried in', async () => {
    const device = await player();
    // The first bone hulk always gives up its jawbone; the urns before it may hold nothing.
    const first = await play(device, [0, 1, 2, 3, 4, 5, FIRST_BODY + 2]);
    const found = first['toStash'] as string[];
    expect(found.length).toBeGreaterThan(0);

    const started = await post(device, '/v1/runs', { biome: BIOME, carry: [found[0]] });
    const runId = (started.body['run'] as { id: string }).id;
    await declareTypicalFloor(harness.app, device, runId, BIOME);
    const second = (await post(device, `/v1/runs/${runId}/extract`)).body['settlement'] as {
      toStash: string[];
    };
    expect(second.toStash).toEqual([found[0]]);
    const facts = await inTransaction(harness.db, (tx) => factsOf(tx, runId, second.toStash));
    expect(facts.finds).toEqual([]);
  });
});

describe('collecting', () => {
  it('pays a routine contract in gold, once', async () => {
    const device = await player();
    await play(device, [FIRST_BODY, FIRST_BODY + 3]);
    const before = await goldOf(harness.db, device.accountId);
    const first = await post(device, '/v1/contracts/collect', {
      contract: 'two_rattlers',
      period: DAILY(),
    });
    expect(first.status).toBe(201);
    const again = await post(device, '/v1/contracts/collect', {
      contract: 'two_rattlers',
      period: DAILY(),
    });
    expect(again.status).toBe(200);
    expect(again.body['duplicate']).toBe(true);
    expect(await goldOf(harness.db, device.accountId)).toBe(before + 50);
    expect(find(await boardOf(device), 'two_rattlers').collected).toBe(true);
  });

  it('refuses what is not finished, or not on any board', async () => {
    const device = await player();
    await play(device, [0]);
    const unfinished = await post(device, '/v1/contracts/collect', {
      contract: 'search_three',
      period: WEEKLY(),
    });
    expect(unfinished).toMatchObject({ status: 409, body: { error: 'not_complete' } });
    const unknown = await post(device, '/v1/contracts/collect', {
      contract: 'no_such_thing',
      period: DAILY(),
    });
    expect(unknown.status).toBe(404);
    const wrongBoard = await post(device, '/v1/contracts/collect', {
      contract: 'search_three',
      period: DAILY(),
    });
    expect(wrongBoard.status).toBe(404);
  });

  it('pays a hard contract in tokens from the treasury, and the ledger still adds up', async () => {
    const device = await player();
    await play(device, []);
    const treasury = await systemPurse(harness.db, 'treasury');
    const treasuryBefore = BigInt(await balanceOf(harness.db, treasury));
    const paid = await post(device, '/v1/contracts/collect', {
      contract: 'come_home',
      period: DAILY(),
    });
    expect(paid.status).toBe(201);
    const purse = await purseFor(harness.db, device.accountId);
    expect(BigInt(await balanceOf(harness.db, purse))).toBe(10n * ONE);
    expect(BigInt(await balanceOf(harness.db, treasury))).toBe(treasuryBefore - 10n * ONE);
    expect(await audit(harness.db)).toBe(true);
    const { rows } = await harness.db.query<{ reason: string }>(
      `SELECT reason FROM ledger_entries WHERE destination_purse = $1`,
      [purse],
    );
    expect(rows).toEqual([{ reason: 'contract' }]);
  });

  it('holds every token payout to the per-account cap', async () => {
    const device = await player();
    await play(device, []);
    const caps = { perAccount: '65', total: '1000' };
    await collect(harness.db, book, caps, 18, device.accountId, 'come_home', DAILY());
    await expect(
      collect(harness.db, book, caps, 18, device.accountId, 'first_floor', WEEKLY()),
    ).rejects.toMatchObject({ refusal: 'account_cap' });
    const allowance = await allowanceFor(harness.db, caps, 18, device.accountId);
    expect(allowance).toEqual({ funded: true, accountLeft: '55', totalLeft: '990' });
    // Still waiting at the board, and collectable once the cap allows.
    expect(find(await boardOf(device), 'first_floor')).toMatchObject({
      completed: true,
      collected: false,
    });
  });

  it('holds every token payout to the cap for all accounts together', async () => {
    const first = await player();
    const second = await player();
    await play(first, []);
    await play(second, []);
    const caps = { perAccount: '100', total: '15' };
    await collect(harness.db, book, caps, 18, first.accountId, 'come_home', DAILY());
    await expect(
      collect(harness.db, book, caps, 18, second.accountId, 'come_home', DAILY()),
    ).rejects.toMatchObject({ refusal: 'treasury_cap' });
  });

  it('never passes a cap when collections race', async () => {
    const devices = await Promise.all([player(), player(), player(), player(), player()]);
    for (const device of devices) await play(device, []);
    const caps = { perAccount: '100', total: '25' };
    const results = await Promise.allSettled(
      devices.map((device) =>
        collect(harness.db, book, caps, 18, device.accountId, 'come_home', DAILY()),
      ),
    );
    expect(results.filter((result) => result.status === 'fulfilled')).toHaveLength(2);
    const { rows } = await harness.db.query<{ total: string }>(
      `SELECT COALESCE(SUM(amount), 0)::text AS total FROM ledger_entries WHERE reason = 'contract'`,
    );
    expect(BigInt(rows[0]?.total ?? '0')).toBe(20n * ONE);
  });

  it('pays no token at all while no cap is set, and says so', async () => {
    const device = await player();
    await play(device, []);
    const unset = { perAccount: null, total: null };
    await expect(
      collect(harness.db, book, unset, 18, device.accountId, 'come_home', DAILY()),
    ).rejects.toMatchObject({ refusal: 'unfunded' });
    expect(await allowanceFor(harness.db, unset, 18, device.accountId)).toEqual({
      funded: false,
      accountLeft: null,
      totalLeft: null,
    });
    // Gold contracts do not depend on the cap.
    await play(device, [FIRST_BODY, FIRST_BODY + 3]);
    await collect(harness.db, book, unset, 18, device.accountId, 'two_rattlers', DAILY());
  });

  it('keeps a finished contract for the grace days after its board turns over, and no longer', async () => {
    const device = await player();
    await play(device, []);
    const period = DAILY();
    const end = endOfPeriod(period);
    if (end === null) throw new Error('no end');
    const caps = { perAccount: '100', total: '1000' };
    const late = new Date(end.getTime() + 4 * 24 * 60 * 60 * 1000);
    const error = await collect(
      harness.db,
      book,
      caps,
      18,
      device.accountId,
      'come_home',
      period,
      late,
    ).catch((caught: unknown) => caught);
    expect(error).toBeInstanceOf(ContractRefused);
    expect((error as ContractRefused).refusal).toBe('expired');
    const inTime = new Date(end.getTime() + 2 * 24 * 60 * 60 * 1000);
    await collect(harness.db, book, caps, 18, device.accountId, 'come_home', period, inTime);
  });

  it('lists what was finished on an earlier board and not yet collected', async () => {
    const device = await player();
    await harness.db.query(
      `INSERT INTO contract_progress (account_id, contract, period, progress, target, completed_at)
       VALUES ($1, 'come_home', $2, 1, 1, now())`,
      [device.accountId, dayOf(new Date(Date.now() - 24 * 60 * 60 * 1000))],
    );
    const board = await boardOf(device);
    expect(board.owed.map((contract) => contract.id)).toEqual(['come_home']);
    expect(board.tokens.funded).toBe(true);
  });
});
