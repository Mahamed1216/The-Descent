/**
 * The ledger: the cap, the burn total, and the fact that both are arithmetic.
 *
 * Decision 0013 claims three properties. These prove them:
 *
 *   minted − burned = the sum of every balance
 *   minted ≤ max supply
 *   burned is a query, not an estimate
 */

import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { startHarness, registerDevice, truncateAll, type Harness } from './helpers.js';
import {
  InsufficientFunds,
  audit,
  balanceOf,
  isBaseUnits,
  purseFor,
  record,
  supplyOf,
  systemPurse,
} from '../src/economy/ledger.js';

let harness: Harness;
/** One whole token, in base units. */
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

/** A player with some currency, paid out of the treasury like a bounty would. */
async function funded(tokens: bigint): Promise<{ accountId: string; purseId: string }> {
  const device = await registerDevice(harness.app);
  const purseId = await purseFor(harness.db, device.accountId);
  const treasury = await systemPurse(harness.db, 'treasury');
  await record(harness.db, {
    from: { purseId: treasury },
    to: { purseId },
    amount: String(tokens * ONE),
    reason: 'bounty',
  });
  return { accountId: device.accountId, purseId };
}

describe('what genesis put in circulation', () => {
  it('minted a tenth of the cap to the treasury and nothing else', async () => {
    const supply = await supplyOf(harness.db);
    expect(supply.minted).toEqual(String(100_000_000n * ONE));
    expect(supply.burned).toEqual('0');
    expect(supply.circulating).toEqual(String(100_000_000n * ONE));
    expect(supply.maxSupply).toEqual(String(1_000_000_000n * ONE));
  });

  it('left nine tenths unminted, because supply that does not exist cannot be lost', async () => {
    const supply = await supplyOf(harness.db);
    expect(BigInt(supply.minted)).toBeLessThan(BigInt(supply.maxSupply ?? '0'));
  });

  it('cannot be applied twice', async () => {
    // The genesis entry carries an idempotency key, so a migration re-run or a
    // second instance booting cannot double the treasury.
    await expect(
      record(harness.db, {
        from: null,
        to: { purseId: await systemPurse(harness.db, 'treasury') },
        amount: String(ONE),
        reason: 'mint',
        idempotencyKey: 'genesis:DESCENT:treasury',
      }),
    ).resolves.toMatchObject({ wasDuplicate: true });

    const supply = await supplyOf(harness.db);
    expect(supply.minted).toEqual(String(100_000_000n * ONE));
  });
});

describe('the cap', () => {
  it('refuses a mint that would exceed it', async () => {
    const treasury = await systemPurse(harness.db, 'treasury');
    await expect(
      record(harness.db, {
        from: null,
        to: { purseId: treasury },
        amount: String(900_000_001n * ONE),
        reason: 'mint',
      }),
    ).rejects.toThrow(/past its cap/);
  });

  it('allows a mint that exactly reaches it', async () => {
    const treasury = await systemPurse(harness.db, 'treasury');
    await record(harness.db, {
      from: null,
      to: { purseId: treasury },
      amount: String(900_000_000n * ONE),
      reason: 'mint',
    });
    const supply = await supplyOf(harness.db);
    expect(supply.minted).toEqual(supply.maxSupply);
  });

  it('holds even after a burn has made room', async () => {
    // The cap is on what has ever been minted, not on what is circulating.
    // Burning and re-minting would otherwise be an unlimited supply with extra
    // steps, which is the whole thing a cap is supposed to prevent.
    const treasury = await systemPurse(harness.db, 'treasury');
    await record(harness.db, {
      from: { purseId: treasury },
      to: null,
      amount: String(50_000_000n * ONE),
      reason: 'burn',
    });

    await expect(
      record(harness.db, {
        from: null,
        to: { purseId: treasury },
        amount: String(900_000_001n * ONE),
        reason: 'mint',
      }),
    ).rejects.toThrow(/past its cap/);
  });
});

describe('burning', () => {
  it('takes supply out of circulation for good', async () => {
    const player = await funded(100n);
    const before = await supplyOf(harness.db);

    await record(harness.db, {
      from: { purseId: player.purseId },
      to: null,
      amount: String(40n * ONE),
      reason: 'reroll',
    });

    const after = await supplyOf(harness.db);
    expect(BigInt(after.burned)).toEqual(BigInt(before.burned) + 40n * ONE);
    expect(BigInt(after.circulating)).toEqual(BigInt(before.circulating) - 40n * ONE);
    // Minting is untouched: what was created is a historical fact.
    expect(after.minted).toEqual(before.minted);
  });

  it('is answerable as a number rather than an estimate', async () => {
    const player = await funded(100n);
    for (const amount of [1n, 2n, 3n]) {
      await record(harness.db, {
        from: { purseId: player.purseId },
        to: null,
        amount: String(amount * ONE),
        reason: 'reroll',
      });
    }
    expect((await supplyOf(harness.db)).burned).toEqual(String(6n * ONE));
  });
});

describe('a sink that splits between burn and treasury', () => {
  it('destroys one share and returns the other, and the books still balance', async () => {
    // The loop from decision 0013: sinks are what refill the treasury, so the
    // only faucet is not a countdown to zero.
    const player = await funded(100n);
    const treasury = await systemPurse(harness.db, 'treasury');
    const treasuryBefore = BigInt(await balanceOf(harness.db, treasury));

    await record(harness.db, {
      from: { purseId: player.purseId },
      to: null,
      amount: String(30n * ONE),
      reason: 'reroll',
      idempotencyKey: 'reroll:1:burn',
    });
    await record(harness.db, {
      from: { purseId: player.purseId },
      to: { purseId: treasury },
      amount: String(20n * ONE),
      reason: 'reroll',
      idempotencyKey: 'reroll:1:treasury',
    });

    expect(await balanceOf(harness.db, player.purseId)).toEqual(String(50n * ONE));
    expect(BigInt(await balanceOf(harness.db, treasury))).toEqual(treasuryBefore + 20n * ONE);
    expect(await audit(harness.db)).toBe(true);
  });
});

describe('spending more than you have', () => {
  it('is refused and changes nothing', async () => {
    const player = await funded(10n);
    const treasury = await systemPurse(harness.db, 'treasury');

    await expect(
      record(harness.db, {
        from: { purseId: player.purseId },
        to: { purseId: treasury },
        amount: String(11n * ONE),
        reason: 'repair',
      }),
    ).rejects.toBeInstanceOf(InsufficientFunds);

    expect(await balanceOf(harness.db, player.purseId)).toEqual(String(10n * ONE));
    expect(await audit(harness.db)).toBe(true);
  });

  it('cannot be forced negative by a burn either', async () => {
    const player = await funded(1n);
    await expect(
      record(harness.db, {
        from: { purseId: player.purseId },
        to: null,
        amount: String(2n * ONE),
        reason: 'reroll',
      }),
    ).rejects.toBeInstanceOf(InsufficientFunds);
  });
});

describe('asking twice', () => {
  it('settles once and reports the first outcome', async () => {
    const player = await funded(100n);
    const treasury = await systemPurse(harness.db, 'treasury');
    const movement = {
      from: { purseId: player.purseId },
      to: { purseId: treasury },
      amount: String(25n * ONE),
      reason: 'repair',
      idempotencyKey: 'repair:item-7:once',
    };

    const first = await record(harness.db, movement);
    const second = await record(harness.db, movement);

    expect(first.wasDuplicate).toBe(false);
    expect(second.wasDuplicate).toBe(true);
    expect(second.id).toEqual(first.id);
    expect(await balanceOf(harness.db, player.purseId)).toEqual(String(75n * ONE));
  });

  it('keeps unrelated movements apart', async () => {
    const player = await funded(100n);
    const treasury = await systemPurse(harness.db, 'treasury');
    for (const key of ['repair:a', 'repair:b']) {
      await record(harness.db, {
        from: { purseId: player.purseId },
        to: { purseId: treasury },
        amount: String(10n * ONE),
        reason: 'repair',
        idempotencyKey: key,
      });
    }
    expect(await balanceOf(harness.db, player.purseId)).toEqual(String(80n * ONE));
  });
});

describe('what the table will not accept', () => {
  it('refuses a movement with no source and no destination', async () => {
    await expect(
      record(harness.db, { from: null, to: null, amount: String(ONE), reason: 'nowhere' }),
    ).rejects.toThrow(/ledger_has_a_side/);
  });

  it('refuses a transfer from a purse to itself', async () => {
    const player = await funded(10n);
    await expect(
      record(harness.db, {
        from: { purseId: player.purseId },
        to: { purseId: player.purseId },
        amount: String(ONE),
        reason: 'repair',
      }),
    ).rejects.toThrow(/ledger_two_different_sides/);
  });

  it('refuses an amount that is not whole base units', async () => {
    const player = await funded(10n);
    for (const amount of ['1.5', '-1', '0', '', '1e18', 'all of it']) {
      await expect(
        record(harness.db, {
          from: { purseId: player.purseId },
          to: null,
          amount,
          reason: 'reroll',
        }),
        `amount ${JSON.stringify(amount)}`,
      ).rejects.toThrow();
    }
  });

  it('recognises base units when it sees them', () => {
    expect(isBaseUnits('1000000000000000000')).toBe(true);
    expect(isBaseUnits('0')).toBe(true);
    expect(isBaseUnits('1.0')).toBe(false);
    expect(isBaseUnits('-1')).toBe(false);
    expect(isBaseUnits('1e18')).toBe(false);
  });

  it('keeps a balance exact at a size no JavaScript number could hold', async () => {
    // The reason amounts are strings and numeric(78,0). A billion tokens with
    // 18 decimals is 10^27; Number stops being exact around 9 × 10^15.
    const treasury = await systemPurse(harness.db, 'treasury');
    const huge = 123_456_789n * ONE + 987_654_321n;
    await record(harness.db, {
      from: null,
      to: { purseId: treasury },
      amount: String(huge),
      reason: 'mint',
    });
    const balance = await balanceOf(harness.db, treasury);

    // Exact as a string, and exact as a BigInt.
    expect(BigInt(balance)).toEqual(100_000_000n * ONE + huge);
    // And demonstrably not exact as a Number: round-tripping through one loses
    // digits off the end, which is the bug this whole representation avoids.
    expect(BigInt(Number(balance)).toString()).not.toEqual(balance);
  });
});

describe('the audit', () => {
  it('holds across a session of moving currency about', async () => {
    const a = await funded(500n);
    const b = await funded(300n);
    const treasury = await systemPurse(harness.db, 'treasury');

    await record(harness.db, {
      from: { purseId: a.purseId },
      to: { purseId: b.purseId },
      amount: String(120n * ONE),
      reason: 'marketplace',
    });
    await record(harness.db, {
      from: { purseId: b.purseId },
      to: null,
      amount: String(45n * ONE),
      reason: 'reroll',
    });
    await record(harness.db, {
      from: { purseId: b.purseId },
      to: { purseId: treasury },
      amount: String(5n * ONE),
      reason: 'marketplace_fee',
    });

    expect(await audit(harness.db)).toBe(true);
    const supply = await supplyOf(harness.db);
    expect(supply.burned).toEqual(String(45n * ONE));
  });

  it('notices a balance that moved without an entry explaining it', async () => {
    // The failure the whole design exists to catch. Nothing in the service can
    // do this - purses are only written by `record` - so the test reaches past
    // it to prove the check is real rather than vacuous.
    const player = await funded(10n);
    expect(await audit(harness.db)).toBe(true);

    await harness.db.query('UPDATE purses SET balance = balance + 1 WHERE id = $1', [
      player.purseId,
    ]);
    expect(await audit(harness.db)).toBe(false);
  });
});

describe('the marketplace, which is the only way most currency moves', () => {
  it('creates nothing and destroys nothing', async () => {
    const seller = await funded(10n);
    const buyer = await funded(200n);
    const before = await supplyOf(harness.db);

    await record(harness.db, {
      from: { purseId: buyer.purseId },
      to: { purseId: seller.purseId },
      amount: String(150n * ONE),
      reason: 'marketplace',
      idempotencyKey: 'listing:99',
    });

    const after = await supplyOf(harness.db);
    expect(after.circulating).toEqual(before.circulating);
    expect(after.minted).toEqual(before.minted);
    expect(after.burned).toEqual(before.burned);
    expect(await audit(harness.db)).toBe(true);
  });
});

describe('what the application is allowed to do to history', () => {
  /** Runs `sql` as the role the service actually connects as. */
  async function asTheApp(sql: string): Promise<void> {
    const client = await harness.db.connect();
    try {
      await client.query('BEGIN');
      await client.query('SET LOCAL ROLE descent_app');
      await client.query(sql);
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  it('may write a new entry', async () => {
    const treasury = await systemPurse(harness.db, 'treasury');
    await expect(
      asTheApp(`INSERT INTO ledger_entries (asset, source_purse, destination_purse, amount, reason)
                VALUES ('DESCENT', '${treasury}', NULL, 1, 'burn')`),
    ).resolves.toBeUndefined();
  });

  it('may not change one that was already written', async () => {
    // The append-only claim, proved rather than asserted. Rewriting history is
    // a privilege the service does not hold, not a rule it is trusted to keep,
    // so a future migration that quietly granted UPDATE would fail here.
    await expect(asTheApp('UPDATE ledger_entries SET amount = 1')).rejects.toThrow(
      /permission denied/i,
    );
  });

  it('may not delete one', async () => {
    await expect(asTheApp('DELETE FROM ledger_entries')).rejects.toThrow(/permission denied/i);
  });

  it('may not quietly raise the cap', async () => {
    // The cap lives in a table the service can read and not write, so there is
    // no code path through the API that changes what the maximum supply is.
    await expect(
      asTheApp("UPDATE assets SET max_supply = max_supply * 2 WHERE code = 'DESCENT'"),
    ).rejects.toThrow(/permission denied/i);
  });
});
