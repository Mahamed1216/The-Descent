/**
 * The only code in this service that moves currency.
 *
 * Everything that costs or pays goes through `record`, which writes the ledger
 * entry and moves the purse balances in one transaction. Nothing else may
 * update a purse: a balance that moved without an entry explaining it is the
 * one failure a ledger exists to make impossible, and the way to keep that true
 * is to have exactly one door.
 *
 * Amounts are base units as decimal strings, never JavaScript numbers. A
 * billion tokens with 18 decimals is 10^27, and `Number` stops being exact at
 * about 9 × 10^15. See decision 0013.
 */

import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';

/** The one asset, until Phase 10 says otherwise. */
export const ASSET = 'DESCENT';

/** Where a movement came from or went. `null` at the source means minted; at
 *  the destination it means burned. */
export type Endpoint = { purseId: string } | null;

export interface Movement {
  readonly asset?: string;
  readonly from: Endpoint;
  readonly to: Endpoint;
  /** Base units, as a decimal string of digits. */
  readonly amount: string;
  readonly reason: string;
  /** Present for anything a client can ask for twice. */
  readonly idempotencyKey?: string;
  readonly detail?: Record<string, unknown>;
}

export interface RecordedEntry {
  readonly id: string;
  readonly amount: string;
  readonly reason: string;
  readonly createdAt: string;
  /** True when this call found the movement already settled and changed
   *  nothing. The caller is told what happened the first time rather than only
   *  that it was refused. */
  readonly wasDuplicate: boolean;
}

export class InsufficientFunds extends Error {
  constructor(readonly purseId: string) {
    super('insufficient_funds');
    this.name = 'InsufficientFunds';
  }
}

/** Rejects anything that is not a plain non-negative integer in base units. */
export function isBaseUnits(amount: string): boolean {
  return /^[0-9]{1,78}$/.test(amount);
}

function assertAmount(amount: string): void {
  if (!isBaseUnits(amount)) {
    throw new Error(`amount must be a decimal string of base units, got ${JSON.stringify(amount)}`);
  }
  if (/^0+$/.test(amount)) throw new Error('amount must be greater than zero');
}

/**
 * Writes one movement.
 *
 * Purses are locked in a stable order, which is what stops two transfers
 * between the same two purses deadlocking when they happen to run in opposite
 * directions at the same moment.
 */
export async function record(db: Database, movement: Movement): Promise<RecordedEntry> {
  return inTransaction(db, (tx) => recordIn(tx, movement));
}

/**
 * The same movement, written inside a transaction somebody else opened.
 *
 * Sinks need this. Charging for a repair and mending the item are one act: a
 * charge that lands without the repair takes a player's money for nothing, and
 * a repair that lands without the charge is free. Two separate transactions
 * cannot promise that, however carefully they are ordered, so the sink opens
 * one and both writes go inside it.
 */
export async function recordIn(tx: Transaction, movement: Movement): Promise<RecordedEntry> {
  assertAmount(movement.amount);
  const asset = movement.asset ?? ASSET;

  {
    if (movement.idempotencyKey !== undefined) {
      const existing = await findByKey(tx, movement.idempotencyKey);
      if (existing !== null) return { ...existing, wasDuplicate: true };
    }

    const touched = [movement.from?.purseId, movement.to?.purseId]
      .filter((id): id is string => id !== undefined)
      .sort();
    if (touched.length > 0) {
      await tx.query('SELECT id FROM purses WHERE id = ANY($1::uuid[]) ORDER BY id FOR UPDATE', [
        touched,
      ]);
    }

    if (movement.from !== null) {
      const debited = await tx.query(
        `UPDATE purses SET balance = balance - $1::numeric
          WHERE id = $2 AND balance >= $1::numeric
          RETURNING id`,
        [movement.amount, movement.from.purseId],
      );
      // The row count is the check. A CHECK constraint would also catch this,
      // but as a constraint violation rather than as an answer the caller can
      // turn into "you cannot afford that".
      if (debited.rowCount === 0) throw new InsufficientFunds(movement.from.purseId);
    }

    if (movement.to !== null) {
      await tx.query('UPDATE purses SET balance = balance + $1::numeric WHERE id = $2', [
        movement.amount,
        movement.to.purseId,
      ]);
    }

    const { rows } = await tx.query<{
      id: string;
      amount: string;
      reason: string;
      created_at: Date;
    }>(
      `INSERT INTO ledger_entries
           (asset, source_purse, destination_purse, amount, reason, idempotency_key, detail)
       VALUES ($1, $2, $3, $4::numeric, $5, $6, $7::jsonb)
       RETURNING id::text, amount::text, reason, created_at`,
      [
        asset,
        movement.from?.purseId ?? null,
        movement.to?.purseId ?? null,
        movement.amount,
        movement.reason,
        movement.idempotencyKey ?? null,
        JSON.stringify(movement.detail ?? {}),
      ],
    );

    const entry = rows[0];
    if (entry === undefined) throw new Error('ledger insert returned nothing');
    return {
      id: entry.id,
      amount: entry.amount,
      reason: entry.reason,
      createdAt: entry.created_at.toISOString(),
      wasDuplicate: false,
    };
  }
}

async function findByKey(
  tx: Transaction,
  key: string,
): Promise<Omit<RecordedEntry, 'wasDuplicate'> | null> {
  const { rows } = await tx.query<{
    id: string;
    amount: string;
    reason: string;
    created_at: Date;
  }>(
    `SELECT id::text, amount::text, reason, created_at
       FROM ledger_entries WHERE idempotency_key = $1`,
    [key],
  );
  const found = rows[0];
  if (found === undefined) return null;
  return {
    id: found.id,
    amount: found.amount,
    reason: found.reason,
    createdAt: found.created_at.toISOString(),
  };
}

/**
 * The purse a player spends from, opened on first use.
 *
 * Insert first and fall back to a read, rather than read-then-insert: two
 * requests arriving together would both find nothing and both try to create
 * one, and the unique index is what decides between them.
 */
export async function purseFor(db: Database, accountId: string, asset = ASSET): Promise<string> {
  const created = await db.query<{ id: string }>(
    `INSERT INTO purses (asset, kind, account_id) VALUES ($1, 'player', $2)
     ON CONFLICT DO NOTHING RETURNING id`,
    [asset, accountId],
  );
  const fresh = created.rows[0]?.id;
  if (fresh !== undefined) return fresh;

  const { rows } = await db.query<{ id: string }>(
    'SELECT id FROM purses WHERE asset = $1 AND account_id = $2',
    [asset, accountId],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('could not open a purse');
  return id;
}

/** A system purse: the treasury, or the one fees land in. */
export async function systemPurse(
  db: Database,
  kind: 'treasury' | 'fee',
  asset = ASSET,
): Promise<string> {
  const { rows } = await db.query<{ id: string }>(
    'SELECT id FROM purses WHERE asset = $1 AND kind = $2 AND account_id IS NULL',
    [asset, kind],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error(`no ${kind} purse for ${asset}`);
  return id;
}

/**
 * A player's purse, inside a transaction somebody else opened, opened on first use.
 */
export async function playerPurseIn(
  tx: Transaction,
  accountId: string,
  asset = ASSET,
): Promise<string> {
  await tx.query(
    `INSERT INTO purses (asset, kind, account_id) VALUES ($1, 'player', $2) ON CONFLICT DO NOTHING`,
    [asset, accountId],
  );
  const { rows } = await tx.query<{ id: string }>(
    'SELECT id FROM purses WHERE asset = $1 AND account_id = $2',
    [asset, accountId],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error('could not open a purse');
  return id;
}

/**
 * The system purses genesis does not make, opened on first use: the escrow that holds tokens bid
 * at the Night Market (decision 0043), and the four that mirror the chain (decision 0048): what is
 * on chain outside the vault, withdrawals on their way out, burns waiting to be settled on chain,
 * and tokens that reached the vault from nobody's wallet.
 */
const OPENED_ON_USE = new Set(['escrow', 'outside', 'outbound', 'burn_pending', 'suspense']);

export type SystemPurseKind =
  'treasury' | 'escrow' | 'outside' | 'outbound' | 'burn_pending' | 'suspense';

/** A system purse inside a transaction, opened on first use when genesis does not make it. */
export async function systemPurseIn(
  tx: Transaction,
  kind: SystemPurseKind,
  asset = ASSET,
): Promise<string> {
  if (OPENED_ON_USE.has(kind)) {
    await tx.query(`INSERT INTO purses (asset, kind) VALUES ($1, $2) ON CONFLICT DO NOTHING`, [
      asset,
      kind,
    ]);
  }
  const { rows } = await tx.query<{ id: string }>(
    'SELECT id FROM purses WHERE asset = $1 AND kind = $2 AND account_id IS NULL',
    [asset, kind],
  );
  const id = rows[0]?.id;
  if (id === undefined) throw new Error(`no ${kind} purse for ${asset}`);
  return id;
}

export async function balanceOf(db: Database, purseId: string): Promise<string> {
  const { rows } = await db.query<{ balance: string }>(
    'SELECT balance::text FROM purses WHERE id = $1',
    [purseId],
  );
  return rows[0]?.balance ?? '0';
}

export interface Supply {
  readonly minted: string;
  readonly burned: string;
  readonly circulating: string;
  readonly maxSupply: string | null;
}

export async function supplyOf(db: Database, asset = ASSET): Promise<Supply> {
  const { rows } = await db.query<{
    minted: string;
    burned: string;
    circulating: string;
    max_supply: string | null;
  }>(
    `SELECT minted::text, burned::text, circulating::text, max_supply::text
       FROM asset_supply WHERE code = $1`,
    [asset],
  );
  const row = rows[0];
  if (row === undefined) throw new Error(`no such asset ${asset}`);
  return {
    minted: row.minted,
    burned: row.burned,
    circulating: row.circulating,
    maxSupply: row.max_supply,
  };
}

/**
 * Whether every balance still adds up to what the entries say was created.
 *
 * `minted − burned` must equal the sum of every purse. This is the check the
 * whole design exists to make possible, and the worker runs it on a schedule:
 * currency that moved without being written down cannot be detected any other
 * way, and by the time it shows up as a wrong balance the cause is long gone.
 */
export async function audit(db: Database, asset = ASSET): Promise<boolean> {
  const { rows } = await db.query<{ drift: string }>(
    `SELECT ((s.minted - s.burned) - COALESCE(SUM(p.balance), 0))::text AS drift
       FROM asset_supply s
       LEFT JOIN purses p ON p.asset = s.code
      WHERE s.code = $1
      GROUP BY s.minted, s.burned`,
    [asset],
  );
  return rows[0]?.drift === '0';
}

/**
 * How many decimal places this asset has.
 *
 * Read from the asset row rather than configured, because the ledger's own
 * amounts are already in base units against that number: a service configured
 * with 18 while the table says 8 would price every sink ten orders of magnitude
 * out, and nothing else would notice.
 */
export async function assetDecimals(db: Database, asset = ASSET): Promise<number> {
  const { rows } = await db.query<{ decimals: number }>(
    'SELECT decimals FROM assets WHERE code = $1',
    [asset],
  );
  const decimals = rows[0]?.decimals;
  if (decimals === undefined) throw new Error(`no asset named ${asset}`);
  return decimals;
}
