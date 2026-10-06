/**
 * A floor's loot sources: declared by the client, checked and kept by the server, and claimed
 * one at a time.
 *
 * The server never sees the dungeon. The client builds a floor from the run's layout seed and
 * then says what is on it: so many of each kind of container, these creatures, so many piles
 * of gold. The server checks that against the most a floor of the biome holds (exported from
 * the game, with headroom) and keeps it. From then on the floor holds exactly those sources,
 * and what each holds is rolled only here, from the run's secret seed. Decision 0036.
 *
 * What a modified client can still do is say its floor held the most rich containers a floor
 * of the biome ever does. That is a bounded gain, written down in `docs/THREAT_MODEL.md`
 * beside the journey it can already lie about, and both close when the simulation moves to
 * the server in Phase 11.
 */

import type { Database } from '../db.js';
import { inTransaction } from '../db.js';
import { biomeForDepth, type Biome, type Catalogue } from '../content/catalogue.js';
import { Rng } from '../content/rng.js';
import {
  rollGold,
  rollGoldPile,
  rollItem,
  rollLoot,
  rollReagents,
  rollTreasure,
} from '../items/roll.js';
import { insertItem, itemsFromClaim, type Run, type StoredItem } from './store.js';
import { mintFind } from '../crafting/supply.js';

export type SourceKind = 'container' | 'creature' | 'gold';

/** One loot source as the client declares it. */
export interface DeclaredSource {
  readonly kind: SourceKind;
  /** The loot table a container draws on. */
  readonly table?: string;
  /** Which creature a body was. */
  readonly creature?: string;
}

/** One loot source as the server keeps it. */
export interface FloorSource {
  readonly index: number;
  readonly kind: SourceKind;
  readonly table: string | null;
  readonly creature: string | null;
}

/** Why a declared floor was refused. */
export type FloorRefusal =
  | 'no_biome_for_depth'
  | 'unknown_container'
  | 'too_many_of_a_container'
  | 'too_many_containers'
  | 'unknown_creature'
  | 'too_many_bodies'
  | 'too_much_gold';

export class FloorRefused extends Error {
  constructor(readonly refusal: FloorRefusal) {
    super(refusal);
    this.name = 'FloorRefused';
  }
}

/** Whether `sources` is a floor a floor of `biome` could be. The reason when it is not. */
export function checkFloor(biome: Biome, sources: readonly DeclaredSource[]): FloorRefusal | null {
  const containers = new Map<string, number>();
  let total = 0;
  let bodies = 0;
  let gold = 0;
  for (const source of sources) {
    if (source.kind === 'container') {
      const table = source.table ?? '';
      const cap = biome.containerCaps.get(table);
      if (cap === undefined) return 'unknown_container';
      const count = (containers.get(table) ?? 0) + 1;
      if (count > cap) return 'too_many_of_a_container';
      containers.set(table, count);
      total += 1;
    } else if (source.kind === 'creature') {
      if (!biome.creatures.some((creature) => creature.id === source.creature)) {
        return 'unknown_creature';
      }
      bodies += 1;
    } else {
      gold += 1;
    }
  }
  if (total > biome.containerTotalCap) return 'too_many_containers';
  if (bodies > biome.bodyCap) return 'too_many_bodies';
  if (gold > biome.goldPileCap) return 'too_much_gold';
  return null;
}

/**
 * Keeps the floor the run is on, as declared. Asking again returns what was kept the first
 * time, whatever the second asking says: a floor's sources are fixed once declared.
 */
export async function declareFloor(
  db: Database,
  catalogue: Catalogue,
  run: Run,
  sources: readonly DeclaredSource[],
): Promise<FloorSource[]> {
  const found = biomeForDepth(catalogue, run.depth);
  if (found === null) throw new FloorRefused('no_biome_for_depth');
  const [biomeName, biome] = found;

  return inTransaction(db, async (tx) => {
    const existing = await tx.query(`SELECT 1 FROM run_floors WHERE run_id = $1 AND depth = $2`, [
      run.id,
      run.depth,
    ]);
    if (existing.rowCount === 0) {
      const refusal = checkFloor(biome, sources);
      if (refusal !== null) throw new FloorRefused(refusal);
      await tx.query(
        `INSERT INTO run_floors (run_id, depth, biome, source_count) VALUES ($1, $2, $3, $4)`,
        [run.id, run.depth, biomeName, sources.length],
      );
      for (let index = 0; index < sources.length; index += 1) {
        const source = sources[index]!;
        await tx.query(
          `INSERT INTO run_floor_sources (run_id, depth, source_index, kind, loot_table, creature)
           VALUES ($1, $2, $3, $4, $5, $6)`,
          [
            run.id,
            run.depth,
            index,
            source.kind,
            source.kind === 'gold' ? null : tableFor(biome, source),
            source.kind === 'creature' ? (source.creature ?? null) : null,
          ],
        );
      }
    }
    const { rows } = await tx.query<{
      source_index: number;
      kind: SourceKind;
      loot_table: string | null;
      creature: string | null;
    }>(
      `SELECT source_index, kind, loot_table, creature FROM run_floor_sources
        WHERE run_id = $1 AND depth = $2 ORDER BY source_index`,
      [run.id, run.depth],
    );
    return rows.map((row) => ({
      index: row.source_index,
      kind: row.kind,
      table: row.loot_table,
      creature: row.creature,
    }));
  });
}

/** What a declared source draws on: a container its own table, a body its creature's. */
function tableFor(biome: Biome, source: DeclaredSource): string | null {
  if (source.kind === 'container') return source.table ?? null;
  const creature = biome.creatures.find((each) => each.id === source.creature);
  return creature === undefined ? null : creature.lootTable;
}

export interface ClaimResult {
  readonly items: StoredItem[];
  readonly gold: number;
  /** Reagents the source gave up, by id and count: counted on the run, not minted. */
  readonly reagents: Record<string, number>;
  readonly kind: SourceKind;
  /** True when this source had already been claimed and nothing new was made. */
  readonly wasDuplicate: boolean;
}

export class ClaimRefused extends Error {
  constructor(readonly refusal: 'floor_not_declared' | 'no_such_source' | 'run_is_over') {
    super(refusal);
    this.name = 'ClaimRefused';
  }
}

/**
 * Opens one of the floor's sources: rolls what it holds from the run's secret seed, adds
 * whatever of the floor's treasure lies in it, mints the items into the run, and puts its gold
 * in the run's purse. Idempotent by (run, floor, index): asking twice makes once, and the
 * second answer is the first.
 */
export async function claimSource(
  db: Database,
  catalogue: Catalogue,
  run: Run,
  index: number,
): Promise<ClaimResult> {
  const { rows } = await db.query<{ kind: SourceKind; loot_table: string | null; biome: string }>(
    `SELECT s.kind, s.loot_table, f.biome FROM run_floor_sources s
       JOIN run_floors f USING (run_id, depth)
      WHERE s.run_id = $1 AND s.depth = $2 AND s.source_index = $3`,
    [run.id, run.depth, index],
  );
  const source = rows[0];
  if (source === undefined) {
    const floor = await db.query(`SELECT 1 FROM run_floors WHERE run_id = $1 AND depth = $2`, [
      run.id,
      run.depth,
    ]);
    throw new ClaimRefused(floor.rowCount === 0 ? 'floor_not_declared' : 'no_such_source');
  }
  const biome = catalogue.biomes.get(source.biome);
  if (biome === undefined) throw new Error(`no biome ${source.biome}`);

  // Rolled before the transaction, because it is pure: the same run, floor and source always
  // hold the same things.
  const rng = new Rng(run.seed).derive(`loot:${run.depth}:${index}`);
  const table = source.loot_table;
  const items = table === null ? [] : rollLoot(catalogue, table, run.depth, rng);
  const gold =
    table === null
      ? rollGoldPile(biome, run.depth, rng.derive('pile'))
      : rollGold(catalogue, table, run.depth, rng.derive('gold'));
  // Reagents, counted rather than minted, from a stream of their own, so they never change what
  // items or gold a source held. Decision 0039.
  const reagents =
    table === null
      ? new Map<string, number>()
      : rollReagents(catalogue, table, run.depth, rng.derive('reagent'));
  // Whatever of the floor's treasure lies here. The floor's whole treasure is rolled from its
  // declared sources and a stream of the run's seed for the floor, so every claim on the floor
  // agrees on where each find lies. Decision 0042.
  const floor = await db.query<{ loot_table: string | null }>(
    `SELECT loot_table FROM run_floor_sources WHERE run_id = $1 AND depth = $2
      ORDER BY source_index`,
    [run.id, run.depth],
  );
  const treasure =
    rollTreasure(
      catalogue,
      run.depth,
      floor.rows.map((row) => row.loot_table),
      new Rng(run.seed).derive(`treasure:${run.depth}`),
    ).get(index) ?? [];
  const fallbackPage = rng
    .derive('library')
    .derive('fallback')
    .int(1, catalogue.crafting.rules.pages);

  return inTransaction(db, async (tx) => {
    // The run is locked and asked again whether it is open, on this floor. A claim racing the
    // run's settlement would otherwise mint into a run already settled, where its loot is never
    // carried home nor lost, and a claim racing a descent would open a floor already left.
    const { rows: current } = await tx.query<{ state: string; depth: number }>(
      `SELECT state, depth FROM runs WHERE id = $1 FOR UPDATE`,
      [run.id],
    );
    if (current[0]?.state !== 'active') throw new ClaimRefused('run_is_over');
    if (current[0].depth !== run.depth) throw new ClaimRefused('no_such_source');
    const counted = Object.fromEntries(reagents);
    const claimed = await tx.query(
      `INSERT INTO run_loot_claims (run_id, depth, claim_index, gold, reagents)
       VALUES ($1, $2, $3, $4, $5::jsonb)
       ON CONFLICT (run_id, depth, claim_index) DO NOTHING
       RETURNING claim_index`,
      [run.id, run.depth, index, gold, JSON.stringify(counted)],
    );
    if (claimed.rowCount === 0) {
      const earlier = await tx.query<{ gold: number; reagents: Record<string, number> }>(
        `SELECT gold, reagents FROM run_loot_claims
          WHERE run_id = $1 AND depth = $2 AND claim_index = $3`,
        [run.id, run.depth, index],
      );
      return {
        items: await itemsFromClaim(tx, run.id, run.depth, index),
        gold: earlier.rows[0]?.gold ?? 0,
        reagents: earlier.rows[0]?.reagents ?? {},
        kind: source.kind,
        wasDuplicate: true,
      };
    }
    const stored: StoredItem[] = [];
    for (const item of items) {
      stored.push(await insertItem(tx, run.accountId, run.id, item, run.depth, index));
    }
    // The floor's treasure. A capped book or page is minted against its supply, numbered, or
    // gives way.
    for (const [place, find] of treasure.entries()) {
      if (find.kind === 'item') {
        stored.push(await insertItem(tx, run.accountId, run.id, find.item, run.depth, index));
        continue;
      }
      const minted = await mintFind(tx, find.recipe, find, fallbackPage);
      if (minted === null) continue;
      const rolled = rollItem(
        catalogue,
        minted.item,
        run.depth,
        [],
        rng.derive('library').derive(`item:${place}`),
      );
      stored.push(
        await insertItem(tx, run.accountId, run.id, rolled, run.depth, index, minted.serial),
      );
    }
    for (const [reagent, count] of reagents) {
      await tx.query(
        `INSERT INTO run_reagents (run_id, reagent, count) VALUES ($1, $2, $3)
         ON CONFLICT (run_id, reagent) DO UPDATE SET count = run_reagents.count + EXCLUDED.count`,
        [run.id, reagent, count],
      );
    }
    if (gold > 0) {
      await tx.query(`UPDATE runs SET gold = gold + $2 WHERE id = $1`, [run.id, gold]);
    }
    return { items: stored, gold, reagents: counted, kind: source.kind, wasDuplicate: false };
  });
}
