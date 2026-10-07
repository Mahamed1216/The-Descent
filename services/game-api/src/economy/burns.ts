/**
 * Where the sinks' burnt share goes (decision 0050).
 *
 * With no vault, the ledger is the token's only record, and a burn is a burn: the supply falls at
 * once. With a vault, every token the game holds is on chain, in the vault, and the ledger cannot
 * destroy one alone. The burnt share then waits in `burn_pending` until the signer burns it from
 * the vault with `settleBurn`, and the indexer, seeing that happen, burns it from the ledger too.
 * Until then it still counts as supply, as it still does on chain.
 *
 * Every sink burns through `burnDestination`: repairs and the other premium acts, the crucible's
 * fee and the Night Market's fee. Set once at boot, from whether a vault is configured, so the
 * suites and a local server with no chain keep burning at once.
 */

import type { Transaction } from '../db.js';
import { systemPurseIn, type Endpoint } from './ledger.js';

let settlesOnChain = false;

/** Whether burns wait for the chain: true when the server has a vault. */
export function settleBurnsOnChain(settle: boolean): void {
  settlesOnChain = settle;
}

export function burnsSettleOnChain(): boolean {
  return settlesOnChain;
}

/** Where a sink's burnt share goes: nowhere at once, or `burn_pending` to wait for the chain. */
export async function burnDestination(tx: Transaction): Promise<Endpoint> {
  return settlesOnChain ? { purseId: await systemPurseIn(tx, 'burn_pending') } : null;
}
