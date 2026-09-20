/**
 * The migration runner.
 *
 * Worth its own tests because it runs at boot on every instance, and because
 * the two properties it guarantees - applied once, and never silently
 * different from the repository - are the kind that fail quietly.
 */

import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPool, type Database } from '../src/db.js';
import { migrate } from '../src/migrate.js';
import { testConfig } from './helpers.js';

let db: Database;

beforeAll(async () => {
  db = createPool(testConfig());
  await migrate(db);
});

afterAll(async () => {
  await db.end();
});

describe('applying migrations', () => {
  it('records each migration once', async () => {
    const { rows } = await db.query<{ name: string; count: string }>(
      'SELECT name, count(*) AS count FROM schema_migrations GROUP BY name',
    );
    expect(rows.length).toBeGreaterThan(0);
    for (const row of rows) expect(Number(row.count)).toBe(1);
  });

  it('is safe to run again', async () => {
    // Every instance runs this at boot, so "already done" has to be a normal
    // outcome rather than an error.
    const before = await db.query('SELECT name, checksum FROM schema_migrations ORDER BY name');
    const second = await migrate(db);
    const after = await db.query('SELECT name, checksum FROM schema_migrations ORDER BY name');

    expect(second.every((m) => m.alreadyApplied)).toBe(true);
    expect(after.rows).toEqual(before.rows);
  });

  it('refuses a migration that was edited after it was applied', async () => {
    // The database and the repository disagreeing about the schema is not
    // something to warn about and carry on past.
    const { rows } = await db.query<{ name: string; checksum: string }>(
      'SELECT name, checksum FROM schema_migrations ORDER BY name LIMIT 1',
    );
    const original = rows[0];
    expect(original).toBeDefined();

    await db.query('UPDATE schema_migrations SET checksum = $1 WHERE name = $2', [
      'tampered',
      original?.name,
    ]);
    try {
      await expect(migrate(db)).rejects.toThrow(/has been edited/);
    } finally {
      // The real checksum back, not a re-run. Deleting the row would ask the
      // runner to create tables that are already there.
      await db.query('UPDATE schema_migrations SET checksum = $1 WHERE name = $2', [
        original?.checksum,
        original?.name,
      ]);
    }
    expect(await migrate(db)).toSatisfy((applied: { alreadyApplied: boolean }[]) =>
      applied.every((m) => m.alreadyApplied),
    );
  });
});

describe('the schema it produces', () => {
  it('gives every account a generated id', async () => {
    const { rows } = await db.query<{ id: string }>(
      'INSERT INTO accounts DEFAULT VALUES RETURNING id',
    );
    expect(rows[0]?.id).toMatch(/^[0-9a-f-]{36}$/);
    await db.query('DELETE FROM accounts WHERE id = $1', [rows[0]?.id]);
  });

  it('refuses an account status nobody defined', async () => {
    await expect(db.query("INSERT INTO accounts (status) VALUES ('vip')")).rejects.toThrow(
      /accounts_status_known/,
    );
  });

  it('refuses two devices sharing a refresh token', async () => {
    const account = await db.query<{ id: string }>(
      'INSERT INTO accounts DEFAULT VALUES RETURNING id',
    );
    const id = account.rows[0]?.id;
    const insert = `INSERT INTO devices (account_id, refresh_token_hash, expires_at)
                    VALUES ($1, 'same-hash', now() + interval '1 day')`;
    await db.query(insert, [id]);

    await expect(db.query(insert, [id])).rejects.toThrow(/refresh_token_hash/);
    await db.query('DELETE FROM accounts WHERE id = $1', [id]);
  });

  it('takes a device with it when its account goes', async () => {
    const account = await db.query<{ id: string }>(
      'INSERT INTO accounts DEFAULT VALUES RETURNING id',
    );
    const id = account.rows[0]?.id;
    await db.query(
      `INSERT INTO devices (account_id, refresh_token_hash, expires_at)
       VALUES ($1, 'cascade-hash', now() + interval '1 day')`,
      [id],
    );

    await db.query('DELETE FROM accounts WHERE id = $1', [id]);
    const { rows } = await db.query('SELECT 1 FROM devices WHERE account_id = $1', [id]);
    expect(rows).toHaveLength(0);
  });
});
