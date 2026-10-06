/**
 * The balance a player reads, and the one they cannot write.
 *
 * Phase 9's acceptance criterion is that the client cannot alter its own
 * balance. These are the tests that say so: there is no verb here that changes
 * a number, and no parameter through which one account can read another's.
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, truncateAll, type Harness } from './helpers.js';
import { purseFor, record, systemPurse } from '../src/economy/ledger.js';
import {
  DEFAULT_SINK_POLICY,
  insurancePremium,
  marketValue,
  repairCost,
  splitCharge,
  toBaseUnits,
} from '../src/economy/pricing.js';

let harness: Harness;
const ONE = 10n ** 18n;

beforeAll(async () => {
  harness = await startHarness();
});

afterAll(async () => {
  await harness.close();
});

beforeEach(async () => {
  await truncateAll(harness.db);
  await harness.cache.flushdb();
});

async function fundedDevice(tokens: bigint) {
  const device = await registerDevice(harness.app);
  const purseId = await purseFor(harness.db, device.accountId);
  if (tokens > 0n) {
    await record(harness.db, {
      from: { purseId: await systemPurse(harness.db, 'treasury') },
      to: { purseId },
      amount: String(tokens * ONE),
      reason: 'bounty',
    });
  }
  return { device, purseId };
}

describe('reading your own balance', () => {
  it('reports what the ledger says, as a string', async () => {
    const { device } = await fundedDevice(1_234n);

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/economy/balance',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });

    expect(response.statusCode).toBe(200);
    const body = response.json() as { balance: string };
    // A string, not a JSON number. 1,234 tokens at 18 decimals is already past
    // what a double holds exactly.
    expect(body.balance).toEqual(String(1_234n * ONE));
    expect(typeof body.balance).toBe('string');
  });

  it('opens a purse for an account that has never had one', async () => {
    const device = await registerDevice(harness.app);
    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/economy/balance',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });
    expect(response.json()).toMatchObject({ balance: '0' });
  });

  it('refuses to answer without a session', async () => {
    const response = await harness.app.inject({ method: 'GET', url: '/v1/economy/balance' });
    expect(response.statusCode).toBe(401);
  });

  it('answers for the asker and not for whoever they name', async () => {
    // The acceptance criterion, on the endpoint that would matter most.
    const mine = await fundedDevice(10n);
    const theirs = await fundedDevice(9_999n);

    const response = await harness.app.inject({
      method: 'GET',
      url: `/v1/economy/balance?account_id=${theirs.device.accountId}`,
      headers: { authorization: `Bearer ${mine.device.accessToken}` },
    });

    // The query string is refused outright rather than ignored, because the
    // schema does not admit unknown fields.
    expect(response.statusCode).toBe(400);
  });

  it('has no verb that would let a client change it', async () => {
    const { device } = await fundedDevice(10n);
    for (const method of ['POST', 'PUT', 'PATCH', 'DELETE'] as const) {
      const response = await harness.app.inject({
        method,
        url: '/v1/economy/balance',
        headers: { authorization: `Bearer ${device.accessToken}` },
        payload: { balance: String(999_999n * ONE) },
      });
      expect(response.statusCode, `${method} should not exist`).toBe(404);
    }
  });
});

describe('the statement', () => {
  it('shows only this account, newest first, with direction', async () => {
    const { device, purseId } = await fundedDevice(100n);
    await record(harness.db, {
      from: { purseId },
      to: null,
      amount: String(5n * ONE),
      reason: 'reroll',
    });

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/economy/statement',
      headers: { authorization: `Bearer ${device.accessToken}` },
    });

    const body = response.json() as { entries: { reason: string; direction: string }[] };
    expect(body.entries).toHaveLength(2);
    expect(body.entries[0]).toMatchObject({ reason: 'reroll', direction: 'out' });
    expect(body.entries[1]).toMatchObject({ reason: 'bounty', direction: 'in' });
  });

  it('shows nothing that happened to somebody else', async () => {
    const mine = await fundedDevice(0n);
    await fundedDevice(500n);

    const response = await harness.app.inject({
      method: 'GET',
      url: '/v1/economy/statement',
      headers: { authorization: `Bearer ${mine.device.accessToken}` },
    });

    expect((response.json() as { entries: unknown[] }).entries).toHaveLength(0);
  });

  it('shows a transfer to both sides of it and to nobody else', async () => {
    const seller = await fundedDevice(0n);
    const buyer = await fundedDevice(200n);
    const bystander = await fundedDevice(0n);

    await record(harness.db, {
      from: { purseId: buyer.purseId },
      to: { purseId: seller.purseId },
      amount: String(50n * ONE),
      reason: 'marketplace',
    });

    const seen = async (token: string) => {
      const response = await harness.app.inject({
        method: 'GET',
        url: '/v1/economy/statement',
        headers: { authorization: `Bearer ${token}` },
      });
      return (response.json() as { entries: { reason: string }[] }).entries.filter(
        (e) => e.reason === 'marketplace',
      );
    };

    expect(await seen(buyer.device.accessToken)).toHaveLength(1);
    expect(await seen(seller.device.accessToken)).toHaveLength(1);
    expect(await seen(bystander.device.accessToken)).toHaveLength(0);
  });

  it('pages back through older entries, newest first by number', async () => {
    // Two faults, found together. A query string is text and the service converts nothing, so
    // `before`, declared a number, refused every page after the first. And the entries were sorted
    // by their id as selected, which is text, so "9" came before "54" and a page cut across the
    // statement at random.
    const { device, purseId } = await fundedDevice(1_000n);
    for (let index = 0; index < 52; index += 1) {
      await record(harness.db, {
        from: { purseId },
        to: null,
        amount: String(ONE),
        reason: 'reroll',
      });
    }
    const read = async (query: string) => {
      const response = await harness.app.inject({
        method: 'GET',
        url: `/v1/economy/statement${query}`,
        headers: { authorization: `Bearer ${device.accessToken}` },
      });
      return {
        status: response.statusCode,
        body: response.json() as { entries: { id: string }[] },
      };
    };
    const first = await read('');
    expect(first.body.entries).toHaveLength(50);
    const ids = first.body.entries.map((entry) => BigInt(entry.id));
    expect(ids.every((id, index) => index === 0 || id < (ids[index - 1] ?? 0n))).toBe(true);
    const last = first.body.entries.at(-1)?.id ?? '';
    const next = await read(`?before=${last}`);
    expect(next.status).toBe(200);
    expect(next.body.entries).toHaveLength(3);
    expect(next.body.entries.every((entry) => BigInt(entry.id) < BigInt(last))).toBe(true);
    expect((await read('?before=abc')).status).toBe(400);
  });
});

describe('supply, which anybody may check', () => {
  it('reports minted, burned and circulating without a session', async () => {
    // A fact about the token rather than about an account. "How much has been
    // burned" is the number a holder is most entitled to check.
    const response = await harness.app.inject({ method: 'GET', url: '/v1/economy/supply' });

    expect(response.statusCode).toBe(200);
    expect(response.json()).toMatchObject({
      minted: String(100_000_000n * ONE),
      burned: '0',
      circulating: String(100_000_000n * ONE),
      max_supply: String(1_000_000_000n * ONE),
    });
  });

  it('moves when something is burned', async () => {
    const { purseId } = await fundedDevice(100n);
    await record(harness.db, {
      from: { purseId },
      to: null,
      amount: String(7n * ONE),
      reason: 'reroll',
    });

    const response = await harness.app.inject({ method: 'GET', url: '/v1/economy/supply' });
    expect(response.json()).toMatchObject({ burned: String(7n * ONE) });
  });

  it('says the books balance, and actually runs the check', async () => {
    // `audit()` was written in Phase 8 and had no production caller at all: the
    // integrity check that justified the ledger was never run outside its own
    // test. It is a gauge and an endpoint now, and this is what says so.
    const response = await harness.app.inject({ method: 'GET', url: '/v1/economy/audit' });
    expect(response.statusCode).toBe(200);
    expect(response.json()).toEqual({ consistent: true });
  });

  it('notices a balance that was moved without an entry to explain it', async () => {
    // The one failure a ledger exists to make impossible. Forced here by going
    // round the ledger entirely, which only a test can do - the application
    // role has no path to it.
    const { purseId } = await fundedDevice(100n);
    await harness.db.query('UPDATE purses SET balance = balance + $1::numeric WHERE id = $2', [
      String(5n * ONE),
      purseId,
    ]);

    const response = await harness.app.inject({ method: 'GET', url: '/v1/economy/audit' });
    expect(response.json()).toEqual({ consistent: false });
  });

  it('publishes the audit and the circulating supply as metrics', async () => {
    const response = await harness.app.inject({ method: 'GET', url: '/metrics' });
    expect(response.statusCode).toBe(200);
    expect(response.body).toContain('descent_ledger_intact 1');
    expect(response.body).toContain('descent_tokens_circulating');
  });
});

describe('what anybody may ask without a session', () => {
  // The audit sums every purse, one an account. Unthrottled and asked afresh on every request,
  // it let anybody, signed in or not, have the database add up every balance as fast as they
  // could ask.
  it('answers the audit from one sum for a while, however often it is asked', async () => {
    const cached = await startHarness({ auditCacheMs: 60_000 });
    try {
      const ask = async () =>
        (await cached.app.inject({ method: 'GET', url: '/v1/economy/audit' })).json();
      expect(await ask()).toEqual({ consistent: true });
      const { purseId } = await fundedDevice(100n);
      await cached.db.query('UPDATE purses SET balance = balance + 1 WHERE id = $1', [purseId]);
      // Still the answer it worked out a moment ago: nothing was summed again.
      expect(await ask()).toEqual({ consistent: true });
    } finally {
      await cached.close();
    }
  });

  it('slows down a flood of audits', async () => {
    const statuses: number[] = [];
    for (let index = 0; index < 31; index += 1) {
      statuses.push(
        (await harness.app.inject({ method: 'GET', url: '/v1/economy/audit' })).statusCode,
      );
    }
    expect(statuses.slice(0, 30).every((status) => status === 200)).toBe(true);
    expect(statuses[30]).toBe(429);
  });

  it('keeps the metrics behind their token when one is set', async () => {
    const token = 'a-metrics-token-for-the-tests-only';
    const guarded = await startHarness({ config: { metricsToken: token } });
    try {
      const scrape = async (authorization?: string) =>
        (
          await guarded.app.inject({
            method: 'GET',
            url: '/metrics',
            headers: authorization === undefined ? {} : { authorization },
          })
        ).statusCode;
      expect(await scrape()).toBe(401);
      expect(await scrape('Bearer not-the-token')).toBe(401);
      expect(await scrape(`Bearer ${token}`)).toBe(200);
    } finally {
      await guarded.close();
    }
  });

  it('serves no metrics on a testnet server that was given no token', async () => {
    const testnet = await startHarness({ config: { environment: 'testnet' } });
    try {
      expect((await testnet.app.inject({ method: 'GET', url: '/metrics' })).statusCode).toBe(404);
    } finally {
      await testnet.close();
    }
  });
});

describe('pricing, ported from the game', () => {
  // The numbers these produce are checked against the GDScript originals in
  // item_value.gd, condition.gd and repair.gd. Two implementations of a price
  // that disagree is an arbitrage.

  it('values an item by rarity, roll and wear', () => {
    // A Rare at an average roll and full condition: 90 * 1.0 * 1.0.
    expect(marketValue({ rarity: 3, quality: 0.5, condition: 1 })).toBe(90);
    // The same item ruined: the condition floor keeps it worth something.
    expect(marketValue({ rarity: 3, quality: 0.5, condition: 0 })).toBe(50);
  });

  it('orders value strictly by rarity, unlike performance', () => {
    // Worth knowing and easy to assume otherwise. The design bible's "a high
    // roll Rare can outperform a poor Legendary" is about what an item *does*:
    // the quality band is +/-30% while each rarity tier more than doubles the
    // base, so in *value* the bands never overlap and a poor Epic is always
    // worth more than a superb Rare. Marketplace pricing can rely on that;
    // anything reasoning about power cannot.
    const superbRare = marketValue({ rarity: 3, quality: 1, condition: 1 });
    const poorEpic = marketValue({ rarity: 4, quality: 0, condition: 1 });
    expect(superbRare).toBeLessThan(poorEpic);

    for (let tier = 1; tier < 10; tier += 1) {
      const bestOfLower = marketValue({ rarity: tier - 1, quality: 1, condition: 1 });
      const worstOfHigher = marketValue({ rarity: tier, quality: 0, condition: 1 });
      expect(bestOfLower, `tier ${tier}`).toBeLessThan(worstOfHigher);
    }
  });

  it('charges a premium with a floor under it', () => {
    expect(insurancePremium({ rarity: 3, quality: 0.5, condition: 1 })).toBe(20);
    // Below the floor the bookkeeping costs more than the cover.
    expect(insurancePremium({ rarity: 0, quality: 0, condition: 1 })).toBe(4);
  });

  it('will not sell a repair on a nearly pristine item', () => {
    expect(repairCost({ rarity: 3, quality: 0.5, condition: 0.95 })).toBe(0);
  });

  it('charges more the more worn a thing is', () => {
    const battered = repairCost({ rarity: 5, quality: 0.5, condition: 0.2 });
    const scuffed = repairCost({ rarity: 5, quality: 0.5, condition: 0.7 });
    expect(battered).toBeGreaterThan(scuffed);
  });
});

describe('how a sink divides what it takes', () => {
  it('burns half and returns half by default', () => {
    const split = splitCharge(String(100n * ONE));
    expect(split.burn).toEqual(String(50n * ONE));
    expect(split.treasury).toEqual(String(50n * ONE));
  });

  it('never destroys more than was charged', () => {
    for (const share of [0, 0.01, 0.333, 0.5, 0.999, 1]) {
      const charge = 12_345_678_901_234_567_890n;
      const split = splitCharge(String(charge), { burnShare: share });
      expect(BigInt(split.burn) + BigInt(split.treasury), `share ${share}`).toEqual(charge);
    }
  });

  it('rounds in favour of the treasury, because burning cannot be undone', () => {
    // An odd amount at an even split: the extra base unit survives rather than
    // being destroyed. A rounding error that burns is one nobody can reverse.
    const split = splitCharge('3', DEFAULT_SINK_POLICY);
    expect(split.burn).toEqual('1');
    expect(split.treasury).toEqual('2');
  });

  it('can burn everything, or nothing', () => {
    expect(splitCharge('1000', { burnShare: 1 })).toEqual({ burn: '1000', treasury: '0' });
    expect(splitCharge('1000', { burnShare: 0 })).toEqual({ burn: '0', treasury: '1000' });
  });

  it('converts whole tokens to base units exactly', () => {
    expect(toBaseUnits(5_000, 18)).toEqual(String(5_000n * ONE));
    expect(() => toBaseUnits(1.5, 18)).toThrow();
    expect(() => toBaseUnits(-1, 18)).toThrow();
  });
});
