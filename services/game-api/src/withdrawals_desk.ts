/**
 * The withdrawals desk (decision 0049): `npm run withdrawals -- <command>`, for the person who
 * looks after withdrawals.
 *
 *   list [status]          the newest fifty, or the newest fifty in one status
 *   approve <id>           approves a withdrawal that waited for review
 *   reject <id> <why…>     turns down one in review; its coin goes back to the player
 *   cancel <id> <why…>     returns an approved one with no release out; its coin goes back
 *   pause <why…>           pauses every withdrawal, the endpoint and the signer alike
 *   resume                 resumes them, once a person has looked
 *
 * It reads DATABASE_URL from .env, as the server does. With CHAIN_RPC_URL and
 * VAULT_CONTRACT_ADDRESS set, `cancel` first asks the vault whether the withdrawal was paid, and
 * refuses if it was. It holds no key and sends nothing to the chain.
 */

import { getAddress } from 'viem';
import { loadDeskConfig } from './config.js';
import { createPool, type Database } from './db.js';
import { connectChain } from './chain/client.js';
import { uuidOnChain, VAULT_ABI } from './chain/vault.js';
import { assetDecimals } from './economy/ledger.js';
import {
  approveReview,
  cancelWithdrawal,
  COLUMNS,
  pausedBecause,
  pauseWithdrawals,
  resumeWithdrawals,
  WithdrawalRefused,
  type WithdrawalRow,
} from './wallet/withdrawals.js';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const STATUSES = [
  'awaiting_signature',
  'review',
  'approved',
  'sent',
  'finished',
  'cancelled',
  'expired',
];

function usage(): never {
  console.error(
    'usage: npm run withdrawals -- list [status] | approve <id> | reject <id> <why> | ' +
      'cancel <id> <why> | pause <why> | resume',
  );
  process.exit(64);
}

function idFrom(raw: string | undefined): string {
  const id = (raw ?? '').toLowerCase();
  if (!UUID.test(id)) usage();
  return id;
}

function whyFrom(words: string[]): string {
  const why = words.join(' ').trim();
  if (why === '') usage();
  return why;
}

async function rowOf(db: Database, id: string): Promise<WithdrawalRow> {
  const { rows } = await db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals WHERE id = $1`,
    [id],
  );
  const row = rows[0];
  if (row === undefined) throw new WithdrawalRefused('no_such_withdrawal');
  return row;
}

async function list(db: Database, status: string | undefined): Promise<void> {
  if (status !== undefined && !STATUSES.includes(status)) usage();
  const { rows } = await db.query<WithdrawalRow>(
    `SELECT ${COLUMNS} FROM withdrawals
      WHERE ($1::text IS NULL OR status = $1)
      ORDER BY created_at DESC LIMIT 50`,
    [status ?? null],
  );
  const unit = 10n ** BigInt(await assetDecimals(db));
  const paused = await pausedBecause(db);
  if (paused !== null) console.log(`WITHDRAWALS ARE PAUSED: ${paused}\n`);
  for (const row of rows) {
    const tokens = (BigInt(row.amount) / unit).toString();
    console.log(
      [
        row.id,
        row.status.padEnd(18),
        `${tokens} tokens`.padEnd(16),
        row.wallet,
        row.review_reason ?? '',
        row.tx_hash ?? '',
        row.last_error ?? '',
      ]
        .join('  ')
        .trimEnd(),
    );
  }
  if (rows.length === 0) console.log('no withdrawals');
}

async function cancel(db: Database, id: string, why: string): Promise<void> {
  const row = await rowOf(db, id);
  if (row.status !== 'approved') {
    throw new Error(`withdrawal ${id} is ${row.status}; cancel takes an approved one`);
  }
  const config = loadDeskConfig();
  const chain = connectChain({ ...config, tokenAddress: null });
  if (chain === null || config.vaultAddress === null) {
    console.log('No chain is configured, so the vault was not asked whether it paid this.');
  } else {
    const paid = await chain.client.readContract({
      address: getAddress(config.vaultAddress),
      abi: VAULT_ABI,
      functionName: 'released',
      args: [uuidOnChain(id)],
    });
    if (paid) throw new Error(`the vault has paid withdrawal ${id}; it cannot be cancelled`);
  }
  await cancelWithdrawal(db, id, why);
  console.log(`cancelled ${id}; its coin is back with the player`);
}

async function main(): Promise<void> {
  try {
    process.loadEnvFile('.env');
  } catch {
    /* not every environment has one */
  }
  const [command, ...rest] = process.argv.slice(2);
  const db = createPool(loadDeskConfig());
  try {
    switch (command) {
      case 'list':
        await list(db, rest[0]);
        break;
      case 'approve': {
        const id = idFrom(rest[0]);
        await approveReview(db, id);
        console.log(`approved ${id}; the signer will send it`);
        break;
      }
      case 'reject': {
        const id = idFrom(rest[0]);
        const row = await rowOf(db, id);
        if (row.status !== 'review') {
          throw new Error(`withdrawal ${id} is ${row.status}; reject takes one in review`);
        }
        await cancelWithdrawal(db, id, whyFrom(rest.slice(1)));
        console.log(`rejected ${id}; its coin is back with the player`);
        break;
      }
      case 'cancel':
        await cancel(db, idFrom(rest[0]), whyFrom(rest.slice(1)));
        break;
      case 'pause':
        await pauseWithdrawals(db, whyFrom(rest));
        console.log(`withdrawals paused: ${(await pausedBecause(db)) ?? ''}`);
        break;
      case 'resume':
        await resumeWithdrawals(db);
        console.log('withdrawals resumed');
        break;
      default:
        usage();
    }
  } finally {
    await db.end();
  }
}

main().catch((error: unknown) => {
  console.error(error instanceof WithdrawalRefused ? `refused: ${error.code}` : String(error));
  process.exit(1);
});
