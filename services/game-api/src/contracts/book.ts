/**
 * The contracts the board can offer, read once at boot from `content/contracts.json`.
 *
 * Content the service owns rather than the game: the game never decides a contract, it only
 * shows the board the server sends. Every contract is checked against the game's own content
 * when it is read, so a contract naming a creature or a biome that does not exist stops the
 * service from starting rather than sitting on the board forever unfinishable.
 *
 * Decision 0037. The goals were tuned with the economy simulation so a hard contract is
 * finished by roughly one player in ten who is offered it (decision 0042); the rewards are
 * still placeholders for the owner to set.
 */

import { readFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import type { Catalogue } from '../content/catalogue.js';

export type Cadence = 'daily' | 'weekly';
export type Tier = 'routine' | 'hard';

/** What a contract asks for. Every kind is counted only from runs settled as extracted. */
export type Goal = (
  | { readonly kind: 'slay'; readonly creatures: readonly string[]; readonly count: number }
  | { readonly kind: 'reach'; readonly depth: number }
  | { readonly kind: 'explore'; readonly biome: string; readonly count: number }
  | { readonly kind: 'open'; readonly count: number }
  | { readonly kind: 'extract'; readonly count: number }
  | { readonly kind: 'find'; readonly rarity: number; readonly count: number }
) &
  Conditions;

/**
 * What makes a contract hard rather than a farm (the owner's ask, decision 0038). Either may
 * be added to any goal.
 */
export interface Conditions {
  /** Only runs that reached at least this floor count. */
  readonly min_depth?: number;
  /** The whole count must be met within one run; progress shows the best run so far. */
  readonly single_run?: boolean;
}

/** Routine contracts pay gold; hard ones pay whole tokens from the treasury. */
export type Reward = { readonly gold: number } | { readonly token: string };

export interface Contract {
  readonly id: string;
  readonly cadence: Cadence;
  readonly tier: Tier;
  readonly title: string;
  readonly text: string;
  readonly goal: Goal;
  readonly reward: Reward;
}

export interface ContractBook {
  /** How many of each tier each board shows. */
  readonly board: Readonly<Record<Cadence, Readonly<Record<Tier, number>>>>;
  /** Days after a board turns over that a finished contract can still be collected. */
  readonly graceDays: number;
  readonly contracts: ReadonlyMap<string, Contract>;
}

const SUPPORTED_SCHEMA_VERSION = 1;
const RARITY_TOP = 9;

const BOOK_PATH = join(
  dirname(fileURLToPath(import.meta.url)),
  '..',
  '..',
  'content',
  'contracts.json',
);

/** How many units of progress finish a goal. */
export function targetOf(goal: Goal): number {
  return goal.kind === 'reach' ? 1 : goal.count;
}

export async function loadContractBook(catalogue: Catalogue): Promise<ContractBook> {
  const parsed = JSON.parse(await readFile(BOOK_PATH, 'utf8')) as Record<string, unknown>;
  return readContractBook(parsed, catalogue);
}

/** Reads and checks a book. Exported so a test can hand it a broken one. */
export function readContractBook(
  document: Record<string, unknown>,
  catalogue: Catalogue,
): ContractBook {
  if (document['schema_version'] !== SUPPORTED_SCHEMA_VERSION) {
    throw new Error(`contracts.json is not schema version ${SUPPORTED_SCHEMA_VERSION}`);
  }
  const board = document['board'] as ContractBook['board'];
  const graceDays = Number(document['grace_days']);
  if (!Number.isInteger(graceDays) || graceDays < 0) {
    throw new Error('contracts.json grace_days must be a whole number of days');
  }
  const contracts = new Map<string, Contract>();
  for (const row of document['contracts'] as Contract[]) {
    const problem = problemWith(row, catalogue);
    if (problem !== null) throw new Error(`contract ${String(row.id)}: ${problem}`);
    if (contracts.has(row.id)) throw new Error(`contract ${row.id} appears twice`);
    contracts.set(row.id, row);
  }
  for (const cadence of ['daily', 'weekly'] as const) {
    for (const tier of ['routine', 'hard'] as const) {
      const wanted = board[cadence][tier];
      const offered = [...contracts.values()].filter(
        (contract) => contract.cadence === cadence && contract.tier === tier,
      ).length;
      if (!Number.isInteger(wanted) || wanted < 0 || wanted > offered) {
        throw new Error(`the ${cadence} board wants ${wanted} ${tier} contracts of ${offered}`);
      }
    }
  }
  return { board, graceDays, contracts };
}

function problemWith(contract: Contract, catalogue: Catalogue): string | null {
  if (!/^[a-z0-9_]{1,48}$/.test(contract.id)) return 'the id must be lower case and short';
  if (contract.cadence !== 'daily' && contract.cadence !== 'weekly') return 'no such cadence';
  if (contract.tier !== 'routine' && contract.tier !== 'hard') return 'no such tier';
  // The plan's rule: hard contracts pay the token, routine ones pay gold, never the other way.
  if (contract.tier === 'hard' && !('token' in contract.reward)) return 'hard pays the token';
  if (contract.tier === 'routine' && !('gold' in contract.reward)) return 'routine pays gold';
  if ('token' in contract.reward && !/^[1-9][0-9]{0,5}$/.test(contract.reward.token)) {
    return 'a token reward is a small whole number of tokens';
  }
  if (
    'gold' in contract.reward &&
    !(Number.isInteger(contract.reward.gold) && contract.reward.gold > 0)
  ) {
    return 'a gold reward is a positive whole number';
  }
  return problemWithGoal(contract.goal, catalogue);
}

function problemWithGoal(goal: Goal, catalogue: Catalogue): string | null {
  if (goal.kind !== 'reach' && !(Number.isInteger(goal.count) && goal.count > 0)) {
    return 'the count must be a positive whole number';
  }
  if (
    goal.min_depth !== undefined &&
    !(Number.isInteger(goal.min_depth) && goal.min_depth >= 1 && goal.min_depth <= 100)
  ) {
    return 'min_depth must be a floor';
  }
  if (goal.single_run !== undefined && typeof goal.single_run !== 'boolean') {
    return 'single_run is true or false';
  }
  switch (goal.kind) {
    case 'slay': {
      const known = new Set<string>();
      for (const biome of catalogue.biomes.values()) {
        for (const creature of biome.creatures) known.add(creature.id);
      }
      const unknown = goal.creatures.find((id) => !known.has(id));
      if (goal.creatures.length === 0) return 'slay names no creature';
      return unknown === undefined ? null : `no biome has a creature called ${unknown}`;
    }
    case 'reach':
      return Number.isInteger(goal.depth) && goal.depth >= 1 && goal.depth <= 100
        ? null
        : 'the depth must be a floor';
    case 'explore':
      return catalogue.biomes.has(goal.biome) ? null : `no biome called ${goal.biome}`;
    case 'find':
      return Number.isInteger(goal.rarity) && goal.rarity >= 0 && goal.rarity <= RARITY_TOP
        ? null
        : 'no such rarity';
    case 'open':
    case 'extract':
      return null;
    default:
      return 'no such goal';
  }
}
