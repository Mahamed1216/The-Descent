/**
 * What a finished run is worth, decided by the server.
 *
 * Ported from `run_settlement.gd`, rule for rule and in the same order. The
 * client keeps its copy: it still has to show the player what a death cost
 * them, and it still has to work with no network at all, which `CLAUDE.md`
 * requires. But the copy that *counts* is this one, because the other one runs
 * on the player's machine.
 *
 * The order is fixed so the outcome can never depend on which row came back
 * first:
 *
 * ```
 * 1. the safe box comes home, whatever happened
 * 2. a relic with charges left protects the rest, and spends exactly one
 * 3. otherwise a loss forfeits everything carried and worn
 * 4. insurance returns forfeited items nobody else looted
 * 5. extraction returns everything
 * ```
 *
 * In an instance (decision 0055) a loss does not destroy what it forfeits: it lies where the
 * player fell, for anybody to take, and an insured item with it. What nobody took is settled when
 * the instance ends: insured items go home, the rest are lost.
 *
 * Nothing here pays currency. A run pays out in loot: decision 0013 took the
 * faucet out of play entirely, because a hard-capped supply cannot fund one.
 */

import { endCharacterIn } from '../characters/characters.js';
import type { Catalogue } from '../content/catalogue.js';
import type { Database, Transaction } from '../db.js';
import { inTransaction } from '../db.js';
import { firstFreeCell, footprintOf, type Occupant } from './stash.js';
import { changeGold } from '../economy/gold.js';
import type { Run } from './store.js';
import type { ContractBook } from '../contracts/book.js';
import { creditRun, factsOf, type ContractAdvance } from '../contracts/progress.js';
import { bankRunReagents } from '../crafting/reagents.js';

/** How a run ended, matching `RunOutcome.Kind`. */
export type Outcome = 'extracted' | 'died' | 'abandoned';

/**
 * Whether the items at risk are forfeit, before protections are considered.
 *
 * Abandoning counts as dying. A run that could be escaped by closing the window
 * would make death optional, which would take the tension out of the only
 * decision the game is built around.
 */
export function isLoss(outcome: Outcome): boolean {
  return outcome !== 'extracted';
}

export interface SettlementResult {
  readonly toStash: readonly string[];
  readonly lost: readonly string[];
  readonly returnedByInsurance: readonly string[];
  readonly policiesUsed: readonly string[];
  readonly chargesSpent: number;
  readonly protectedByRelic: boolean;
  /** Items that came home to a stash with no room for them. They stay 'run'
   *  rather than being destroyed, and the player is told. */
  readonly noRoom: readonly string[];
  /** Gold the run carried that was banked. Nought when a death took it. */
  readonly goldBanked: number;
  /** Reagents the run carried that were banked, by id. Empty when a death took them. */
  readonly reagentsBanked: Readonly<Record<string, number>>;
  /** Contracts on the board this extraction moved. Empty for anything but an extraction. */
  readonly contracts: readonly ContractAdvance[];
  /** In an instance, what the loss left lying where the player fell, insured or not. */
  readonly dropped: readonly string[];
}

interface CarriedRow {
  id: string;
  definition: string;
  charges_remaining: number;
  rotated: boolean;
  /** True for the safe box, which comes home whatever happened. */
  banked: boolean;
  /** Bound to its owner: never forfeit, sent home broken. Decision 0040. */
  bound?: boolean;
}

interface PolicyRow {
  id: string;
  item_id: string;
  looted_by_another: boolean;
}

/**
 * Settles a run and writes the result.
 *
 * One transaction: the run's state, every item's location, the stash placement
 * and the policies it consumed all land together or none of them do. A run that
 * half-settled would be a stash that half-contains somebody's sword.
 *
 * Idempotent through the run's own state. A run that is no longer active has
 * already been settled, and this returns without writing anything, so a client
 * retrying an extraction after a dropped connection banks its loot once.
 */
export async function settleRun(
  db: Database,
  catalogue: Catalogue,
  run: Run,
  outcome: Outcome,
  contracts: ContractBook | null = null,
  now: Date = new Date(),
  dropIn: string | null = null,
): Promise<SettlementResult> {
  return inTransaction(db, (tx) =>
    settleRunIn(tx, catalogue, run, outcome, contracts, now, dropIn),
  );
}

/**
 * Settles [run] inside [tx]: everything [settleRun] promises. With [dropIn], the instance the run
 * was in, a loss leaves what it forfeits lying on that instance's floor rather than lost, insured
 * items with it; see the top of this file.
 */
export async function settleRunIn(
  tx: Transaction,
  catalogue: Catalogue,
  run: Run,
  outcome: Outcome,
  contracts: ContractBook | null,
  now: Date,
  dropIn: string | null,
): Promise<SettlementResult> {
  // Locked before anything is read. Two requests settling one run is exactly
  // the race that duplicates loot, and the run row is the thing they both
  // have to go through.
  const { rows: locked } = await tx.query<{ state: string; gold: number }>(
    `SELECT state, gold FROM runs WHERE id = $1 AND account_id = $2 FOR UPDATE`,
    [run.id, run.accountId],
  );
  const current = locked[0];
  if (current === undefined || current.state !== 'active') {
    return EMPTY;
  }

  const carried = await carriedItems(tx, run.id);
  const policies = await livePolicies(tx, run.accountId);
  const decided = decide(catalogue, carried, policies, outcome);
  // In an instance, cover pays out only once the instance ends and nobody took the item, so
  // until then it lies on the floor with everything else the loss forfeited.
  let dropped = dropIn === null ? [] : [...decided.lost, ...decided.returnedByInsurance];
  // A dying character's kit is lost with it rather than left lying for somebody else to carry
  // home; `endCharacterIn` below takes it out of the run. Decision 0069.
  if (dropped.length > 0 && isLoss(outcome)) {
    const kit = await tx.query<{ id: string }>(
      `SELECT id FROM items WHERE id = ANY($1::uuid[]) AND kit_of IS NOT NULL`,
      [dropped],
    );
    const kitIds = new Set(kit.rows.map((row) => row.id));
    dropped = dropped.filter((id) => !kitIds.has(id));
  }
  if (dropIn !== null) {
    const insured = new Set(decided.returnedByInsurance);
    decided.toStash = decided.toStash.filter((id) => !insured.has(id));
    decided.lost = [];
    decided.returnedByInsurance = [];
  }

  await tx.query(`UPDATE runs SET state = $2, ended_at = now() WHERE id = $1`, [run.id, outcome]);

  if (decided.chargesSpent > 0 && decided.relicId !== null) {
    // Spent whether or not anything was actually at risk to save, matching
    // the client: the relic answers for the death, not for the inventory.
    await tx.query(
      `UPDATE items SET charges_remaining = charges_remaining - 1, updated_at = now()
          WHERE id = $1 AND charges_remaining > 0`,
      [decided.relicId],
    );
  }

  for (const policyId of decided.policiesUsed) {
    await tx.query(
      `UPDATE insurance_policies SET consumed_at = now(), consumed_by_run = $2
          WHERE id = $1 AND consumed_at IS NULL`,
      [policyId, run.id],
    );
  }

  if (decided.lost.length > 0) {
    await tx.query(
      `UPDATE items SET location = 'lost', run_id = NULL, stash_x = NULL, stash_y = NULL,
                          in_safe_box = false, updated_at = now()
          WHERE id = ANY($1::uuid[])`,
      [decided.lost],
    );
  }

  if (dropped.length > 0) {
    await tx.query(
      `UPDATE items SET location = 'floor', run_id = NULL, stash_x = NULL, stash_y = NULL,
                          in_safe_box = false, dropped_in = $2, dropped_from_run = $3,
                          updated_at = now()
          WHERE id = ANY($1::uuid[])`,
      [dropped, dropIn, run.id],
    );
  }

  // What binding saved from a death comes home broken; see `decide`.
  if (decided.returnedByBinding.length > 0) {
    await tx.query(
      `UPDATE items SET condition = 0, updated_at = now() WHERE id = ANY($1::uuid[])`,
      [decided.returnedByBinding],
    );
  }

  const noRoom = await bankIntoStash(tx, catalogue, run.accountId, decided.toStash);
  const banked = decided.toStash.filter((id) => !noRoom.includes(id));

  // The run's purse comes home through the gate, or under a relic that saved the run, and a
  // death takes it: no policy covers gold. Keyed by the run, so it banks once.
  let goldBanked = 0;
  if ((!isLoss(outcome) || decided.protectedByRelic) && current.gold > 0) {
    await changeGold(tx, run.accountId, current.gold, 'run', `run:${run.id}`, { runId: run.id });
    goldBanked = current.gold;
  }

  // Reagents come home the way gold does: through the gate, or under a relic that saved the
  // run. A death takes them. Keyed by the run, so they bank once. Decision 0039.
  const reagentsBanked =
    !isLoss(outcome) || decided.protectedByRelic
      ? await bankRunReagents(tx, run.accountId, run.id)
      : {};

  // The character dies with its delver, however much a relic or a policy brought home, and
  // after it: a kit piece kept in the safe box crumbles with the rest. Decision 0069.
  if (isLoss(outcome)) {
    await endCharacterIn(tx, run.accountId, run.id);
  }

  // Contracts pay for proof brought home, so only an extraction moves them, and only here,
  // where the run's state has just changed: settling it again returns before this.
  const advances =
    outcome === 'extracted' && contracts !== null
      ? await creditRun(tx, contracts, run.accountId, await factsOf(tx, run.id, banked), now)
      : [];

  return {
    toStash: banked,
    lost: decided.lost,
    returnedByInsurance: decided.returnedByInsurance.filter((id) => !noRoom.includes(id)),
    policiesUsed: decided.policiesUsed,
    chargesSpent: decided.chargesSpent,
    protectedByRelic: decided.protectedByRelic,
    noRoom,
    goldBanked,
    reagentsBanked,
    contracts: advances,
    dropped,
  };
}

const EMPTY: SettlementResult = {
  toStash: [],
  lost: [],
  returnedByInsurance: [],
  policiesUsed: [],
  chargesSpent: 0,
  protectedByRelic: false,
  noRoom: [],
  goldBanked: 0,
  reagentsBanked: {},
  contracts: [],
  dropped: [],
};

/**
 * The rules themselves, over rows rather than over a database.
 *
 * Separated so the order can be tested without a run, a stash or a connection,
 * which is what `run_settlement.gd` gets from being a pure function and is the
 * property worth keeping in the port.
 */
export function decide(
  catalogue: Catalogue,
  carried: readonly CarriedRow[],
  policies: readonly PolicyRow[],
  outcome: Outcome,
): {
  toStash: string[];
  lost: string[];
  returnedByInsurance: string[];
  policiesUsed: string[];
  chargesSpent: number;
  protectedByRelic: boolean;
  relicId: string | null;
  returnedByBinding: string[];
} {
  const result = {
    toStash: [] as string[],
    lost: [] as string[],
    returnedByInsurance: [] as string[],
    returnedByBinding: [] as string[],
    policiesUsed: [] as string[],
    chargesSpent: 0,
    protectedByRelic: false,
    relicId: null as string | null,
  };

  // 1. The safe box is the one promise that does not depend on anything.
  for (const item of carried) {
    if (item.banked) result.toStash.push(item.id);
  }
  const atRisk = carried.filter((item) => !item.banked);

  if (!isLoss(outcome)) {
    // 5. Extraction. Everything comes home.
    result.toStash.push(...atRisk.map((item) => item.id));
    return result;
  }

  // 2. A relic spends one charge to save the lot. Searched across everything
  // carried, safe box included: a relic banked for safekeeping is still on the
  // body and still works.
  const relic = carried.find((item) => {
    const definition = catalogue.items.get(item.definition);
    return (
      definition?.protectsGearOnDeath === true &&
      item.charges_remaining > 0 &&
      (definition.charges ?? 0) > 0
    );
  });
  if (relic !== undefined) {
    result.relicId = relic.id;
    result.chargesSpent = 1;
    result.protectedByRelic = true;
    result.toStash.push(...atRisk.map((item) => item.id));
    return result;
  }

  // 3 and 4. Everything at risk is forfeit, then insurance buys some of it back.
  const byItem = new Map(policies.map((policy) => [policy.item_id, policy]));
  for (const item of atRisk) {
    // A bound item is never forfeit: it comes home broken, and no policy is spent on it.
    if (item.bound === true) {
      result.toStash.push(item.id);
      result.returnedByBinding.push(item.id);
      continue;
    }
    const policy = byItem.get(item.id);
    if (policy === undefined) {
      result.lost.push(item.id);
      continue;
    }

    // Used whether or not it pays out. Cover is spent on the run it was bought
    // for, which is what makes it insurance rather than a refund.
    result.policiesUsed.push(policy.id);
    if (policy.looted_by_another) {
      result.lost.push(item.id);
    } else {
      result.toStash.push(item.id);
      result.returnedByInsurance.push(item.id);
    }
  }

  return result;
}

async function carriedItems(tx: Transaction, runId: string): Promise<CarriedRow[]> {
  const { rows } = await tx.query<CarriedRow>(
    `SELECT id, definition, charges_remaining, rotated, in_safe_box AS banked, bound
       FROM items
      WHERE run_id = $1 AND location = 'run'
      ORDER BY minted_at, id
        FOR UPDATE`,
    [runId],
  );
  return rows;
}

async function livePolicies(tx: Transaction, accountId: string): Promise<PolicyRow[]> {
  const { rows } = await tx.query<PolicyRow>(
    `SELECT id, item_id, looted_by_another FROM insurance_policies
      WHERE account_id = $1 AND consumed_at IS NULL
        FOR UPDATE`,
    [accountId],
  );
  return rows;
}

/**
 * Puts what survived into the stash, and says what did not fit.
 *
 * A full stash is refused rather than worked around. Destroying loot a player
 * earned because there was no room would be the worst possible way to lose it,
 * and silently overwriting something already there would be worse still. The
 * items stay attached to the run and the response names them, so the client can
 * say "your stash is full" and mean it.
 */
export async function bankIntoStash(
  tx: Transaction,
  catalogue: Catalogue,
  accountId: string,
  itemIds: readonly string[],
): Promise<string[]> {
  if (itemIds.length === 0) return [];

  const { rows: existing } = await tx.query<{
    id: string;
    definition: string;
    stash_x: number;
    stash_y: number;
    rotated: boolean;
  }>(
    `SELECT id, definition, stash_x, stash_y, rotated FROM items
      WHERE account_id = $1 AND location = 'stash' FOR UPDATE`,
    [accountId],
  );

  const occupied: Occupant[] = existing.map((row) => ({
    itemId: row.id,
    x: row.stash_x,
    y: row.stash_y,
    ...footprintOf(catalogue, row.definition, row.rotated),
  }));

  const { rows: incoming } = await tx.query<{ id: string; definition: string }>(
    `SELECT id, definition FROM items WHERE id = ANY($1::uuid[]) ORDER BY minted_at, id`,
    [itemIds],
  );

  const noRoom: string[] = [];
  for (const item of incoming) {
    const size = footprintOf(catalogue, item.definition, false);
    const cell = firstFreeCell(occupied, size.width, size.height);
    if (cell === null) {
      noRoom.push(item.id);
      continue;
    }

    await tx.query(
      `UPDATE items SET location = 'stash', run_id = NULL, stash_x = $2, stash_y = $3,
                        rotated = false, in_safe_box = false, updated_at = now()
        WHERE id = $1`,
      [item.id, cell.x, cell.y],
    );
    occupied.push({ itemId: item.id, x: cell.x, y: cell.y, ...size });
  }
  return noRoom;
}
