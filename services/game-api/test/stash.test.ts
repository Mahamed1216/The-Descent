/**
 * Where an item may sit, and what a finished run does with it.
 *
 * The server does not place items - that is a user interface problem the client
 * already solves well. What it does is refuse a placement that is not real, and
 * the half worth testing is the half a client gets wrong on purpose: a
 * footprint declared smaller than it is, an item hanging off the edge, two
 * items in one square.
 *
 * Settlement is tested through `decide`, which is a pure function over rows, so
 * the rule order can be checked without a run, a stash or a connection - the
 * property `run_settlement.gd` gets from being pure and the one worth keeping
 * in the port.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { asDevice, registerDevice, startHarness, truncateAll, type Harness } from './helpers.js';
import { loadCatalogue, type Catalogue } from '../src/content/catalogue.js';
import { firstFreeCell, footprintOf, STASH_HEIGHT, STASH_WIDTH } from '../src/runs/stash.js';
import { decide, isLoss } from '../src/runs/settlement.js';

let harness: Harness;
let catalogue: Catalogue;

beforeAll(async () => {
  harness = await startHarness();
  catalogue = await loadCatalogue();
});
afterAll(async () => harness.close());
beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

/** The widest item the catalogue has, which is the one a client lies about. */
function biggest(): { id: string; width: number; height: number } {
  let best = { id: '', width: 0, height: 0 };
  for (const [id, item] of catalogue.items) {
    const [width, height] = item.gridSize;
    if (width * height > best.width * best.height) best = { id, width, height };
  }
  if (best.id === '') throw new Error('the catalogue has no items');
  return best;
}

function oneByOne(): string {
  for (const [id, item] of catalogue.items) {
    if (item.gridSize[0] === 1 && item.gridSize[1] === 1) return id;
  }
  throw new Error('the catalogue has no single-cell item');
}

async function give(accountId: string, definition: string, x: number, y: number): Promise<string> {
  const { rows } = await harness.db.query<{ id: string }>(
    `INSERT INTO items (account_id, definition, rarity, quality, condition,
                        location, stash_x, stash_y, minted_from)
     VALUES ($1, $2, 1, 0.5, 1.0, 'stash', $3, $4, 'test') RETURNING id`,
    [accountId, definition, x, y],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('could not give the item');
  return id;
}

async function place(
  device: { accessToken: string },
  placements: { itemId: string; x: number; y: number; rotated?: boolean }[],
): Promise<{ status: number; body: Record<string, unknown> }> {
  const response = await harness.app.inject({
    method: 'PUT',
    url: '/v1/stash/placements',
    headers: asDevice(device as never),
    payload: { placements },
  });
  return { status: response.statusCode, body: response.json() as Record<string, unknown> };
}

describe('placing things in the stash', () => {
  it('accepts a move to an empty square', async () => {
    const device = await registerDevice(harness.app);
    const item = await give(device.accountId, oneByOne(), 0, 0);

    const result = await place(device, [{ itemId: item, x: 3, y: 4 }]);
    expect(result.status).toBe(200);

    const { rows } = await harness.db.query<{ stash_x: number; stash_y: number }>(
      'SELECT stash_x, stash_y FROM items WHERE id = $1',
      [item],
    );
    expect(rows[0]).toEqual({ stash_x: 3, stash_y: 4 });
  });

  it('refuses a footprint hanging off the edge', async () => {
    // The case an origin check misses. A three-wide item whose corner is inside
    // the grid still has two cells outside it.
    const big = biggest();
    if (big.width < 2 && big.height < 2) return;

    const device = await registerDevice(harness.app);
    const item = await give(device.accountId, big.id, 0, 0);

    const result = await place(device, [{ itemId: item, x: STASH_WIDTH - 1, y: STASH_HEIGHT - 1 }]);
    expect(result.status).toBe(409);
    expect(result.body['reason']).toBe('out_of_bounds');
  });

  it('refuses two items in one square', async () => {
    const device = await registerDevice(harness.app);
    const first = await give(device.accountId, oneByOne(), 0, 0);
    const second = await give(device.accountId, oneByOne(), 5, 5);

    const result = await place(device, [{ itemId: second, x: 0, y: 0 }]);
    expect(result.status).toBe(409);
    expect(result.body['reason']).toBe('overlaps');

    const { rows } = await harness.db.query<{ stash_x: number }>(
      'SELECT stash_x FROM items WHERE id = $1',
      [first],
    );
    expect(rows[0]?.stash_x).toBe(0);
  });

  it('refuses two placements in one request that collide with each other', async () => {
    const device = await registerDevice(harness.app);
    const first = await give(device.accountId, oneByOne(), 0, 0);
    const second = await give(device.accountId, oneByOne(), 1, 0);

    const result = await place(device, [
      { itemId: first, x: 4, y: 4 },
      { itemId: second, x: 4, y: 4 },
    ]);
    expect(result.status).toBe(409);
  });

  it('lets an item move into the space it is leaving', async () => {
    // A swap must not be refused for overlapping itself.
    const device = await registerDevice(harness.app);
    const first = await give(device.accountId, oneByOne(), 0, 0);
    const second = await give(device.accountId, oneByOne(), 1, 0);

    const result = await place(device, [
      { itemId: first, x: 1, y: 0 },
      { itemId: second, x: 0, y: 0 },
    ]);
    expect(result.status).toBe(200);
  });

  it('refuses to place another player s item', async () => {
    const owner = await registerDevice(harness.app);
    const thief = await registerDevice(harness.app);
    const item = await give(owner.accountId, oneByOne(), 0, 0);

    const result = await place(thief, [{ itemId: item, x: 2, y: 2 }]);
    expect(result.status).toBe(409);
    expect(result.body['reason']).toBe('not_yours');
  });

  it('refuses to place a player s own item that is not in the stash', async () => {
    // It was never moved, but the placement was accepted and counted as done: an item at the
    // market, on a run or fitted in the body has no place in the stash to be given.
    const device = await registerDevice(harness.app);
    for (const location of ['market', 'body', 'lost', 'sold']) {
      const item = await give(device.accountId, oneByOne(), 0, 0);
      await harness.db.query(
        `UPDATE items SET location = $2, stash_x = NULL, stash_y = NULL WHERE id = $1`,
        [item, location],
      );
      const result = await place(device, [{ itemId: item, x: 3, y: 3 }]);
      expect(result.status).toBe(409);
      expect(result.body['reason']).toBe('not_yours');
      const { rows } = await harness.db.query<{ location: string }>(
        'SELECT location FROM items WHERE id = $1',
        [item],
      );
      expect(rows[0]?.location).toBe(location);
    }
  });

  it('takes the footprint from the definition, not the request', async () => {
    // The whole point. A client cannot declare a breastplate to be one cell and
    // fit forty of them in.
    const big = biggest();
    if (big.width * big.height < 2) return;

    const device = await registerDevice(harness.app);
    const first = await give(device.accountId, big.id, 0, 0);
    const second = await give(device.accountId, oneByOne(), 8, 8);

    // A cell the big item covers but does not have its corner on.
    const inside = big.width > 1 ? { x: 1, y: 0 } : { x: 0, y: 1 };
    const result = await place(device, [{ itemId: second, ...inside }]);

    expect(result.status).toBe(409);
    expect(result.body['reason']).toBe('overlaps');
    expect(first).toBeDefined();
  });

  it('refuses a coordinate off the grid before it reads anything', async () => {
    const device = await registerDevice(harness.app);
    const item = await give(device.accountId, oneByOne(), 0, 0);
    const response = await harness.app.inject({
      method: 'PUT',
      url: '/v1/stash/placements',
      headers: asDevice(device),
      payload: { placements: [{ itemId: item, x: STASH_WIDTH, y: 0 }] },
    });
    expect(response.statusCode).toBe(400);
  });
});

describe('finding a free cell', () => {
  it('fills from the top left, the way the game does', () => {
    expect(firstFreeCell([], 1, 1)).toEqual({ x: 0, y: 0 });
  });

  it('skips what is occupied', () => {
    const taken = [{ itemId: 'a', x: 0, y: 0, width: 2, height: 1 }];
    expect(firstFreeCell(taken, 1, 1)).toEqual({ x: 2, y: 0 });
  });

  it('says so when nothing fits', () => {
    const full = [{ itemId: 'a', x: 0, y: 0, width: STASH_WIDTH, height: STASH_HEIGHT }];
    expect(firstFreeCell(full, 1, 1)).toBeNull();
  });

  it('turns a footprint when it is rotated', () => {
    const big = biggest();
    const upright = footprintOf(catalogue, big.id, false);
    const turned = footprintOf(catalogue, big.id, true);
    expect(turned).toEqual({ width: upright.height, height: upright.width });
  });
});

describe('settling a run', () => {
  const sword = { id: 'sword', definition: 'x', charges_remaining: -1, rotated: false };
  /** Read when a test runs, not when the suite is built: `beforeAll` has not
   *  loaded the catalogue yet at describe time. */
  function protectingRelic(): string {
    for (const [id, item] of catalogue.items) {
      if (item.protectsGearOnDeath === true) return id;
    }
    throw new Error('no relic in the catalogue protects gear');
  }

  function carried(
    banked: boolean,
    definition = 'nothing',
  ): {
    id: string;
    definition: string;
    charges_remaining: number;
    rotated: boolean;
    banked: boolean;
  } {
    return { ...sword, id: `${definition}:${String(banked)}`, definition, banked };
  }

  it('treats abandoning as a loss, and extracting as not one', () => {
    // A run that could be escaped by closing the window would make death
    // optional, which takes the tension out of the only decision in the game.
    expect(isLoss('extracted')).toBe(false);
    expect(isLoss('died')).toBe(true);
    expect(isLoss('abandoned')).toBe(true);
  });

  it('brings everything home on extraction', () => {
    const result = decide(catalogue, [carried(false), carried(true)], [], 'extracted');
    expect(result.toStash).toHaveLength(2);
    expect(result.lost).toHaveLength(0);
  });

  it('forfeits what was at risk on a death and keeps the safe box', () => {
    const result = decide(catalogue, [carried(false), carried(true)], [], 'died');
    expect(result.toStash).toEqual([carried(true).id]);
    expect(result.lost).toEqual([carried(false).id]);
  });

  it('lets a relic spend one charge to save the lot', () => {
    const relicId = protectingRelic();
    const relic = { ...carried(false, relicId), charges_remaining: 5 };
    const result = decide(catalogue, [relic, carried(false)], [], 'died');

    expect(result.protectedByRelic).toBe(true);
    expect(result.chargesSpent).toBe(1);
    expect(result.lost).toHaveLength(0);
  });

  it('does not let a spent relic protect anything', () => {
    const relicId = protectingRelic();
    const relic = { ...carried(false, relicId), charges_remaining: 0 };
    const result = decide(catalogue, [relic], [], 'died');

    expect(result.protectedByRelic).toBe(false);
    expect(result.lost).toHaveLength(1);
  });

  it('lets a relic in the safe box protect the body', () => {
    // A relic banked for safekeeping is still on the body and still works.
    const relicId = protectingRelic();
    const relic = { ...carried(true, relicId), charges_remaining: 2 };
    const result = decide(catalogue, [relic, carried(false)], [], 'died');
    expect(result.protectedByRelic).toBe(true);
  });

  it('returns an insured item and spends the policy', () => {
    const item = carried(false);
    const result = decide(
      catalogue,
      [item],
      [{ id: 'policy', item_id: item.id, looted_by_another: false }],
      'died',
    );
    expect(result.returnedByInsurance).toEqual([item.id]);
    expect(result.policiesUsed).toEqual(['policy']);
    expect(result.lost).toHaveLength(0);
  });

  it('spends a policy that pays nothing, because a rival took the item', () => {
    // The whole reason this is a policy rather than a refund. Nothing can set
    // the flag until Phase 11 puts rivals in the dungeon, so the single-player
    // behaviour is a consequence of the rule rather than a stand-in for one.
    const item = carried(false);
    const result = decide(
      catalogue,
      [item],
      [{ id: 'policy', item_id: item.id, looted_by_another: true }],
      'died',
    );
    expect(result.lost).toEqual([item.id]);
    expect(result.policiesUsed).toEqual(['policy']);
    expect(result.returnedByInsurance).toHaveLength(0);
  });

  it('does not let one item s policy cover another', () => {
    const insured = carried(false, 'a');
    const bare = carried(false, 'b');
    const result = decide(
      catalogue,
      [insured, bare],
      [{ id: 'policy', item_id: insured.id, looted_by_another: false }],
      'died',
    );
    expect(result.lost).toEqual([bare.id]);
  });

  it('does nothing at all with an empty run', () => {
    const result = decide(catalogue, [], [], 'died');
    expect(result.toStash).toHaveLength(0);
    expect(result.lost).toHaveLength(0);
    expect(result.chargesSpent).toBe(0);
  });
});
