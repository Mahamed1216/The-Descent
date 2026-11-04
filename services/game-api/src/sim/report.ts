/**
 * The simulation's report: one page, for the owner, of what the economy does and what the
 * numbers should be. Decisions 0041 and 0042. Given the summaries of an earlier run, it also
 * shows what changed between the two.
 *
 * Every figure on the page comes from the summaries it is given, and every price from the
 * server's own functions, so running the simulation again writes a page that matches it. The
 * charts are drawn here as SVG, coloured from the page's theme, with no library to load.
 */

import { feeOf } from '../crafting/craft.js';
import type { Catalogue } from '../content/catalogue.js';
import { ENTRY_MINIMUM_TOKENS } from '../economy/entry.js';
import { insurancePremium, marketValue, repairCost } from '../economy/pricing.js';
import { bindingCost, REROLL_FRACTIONS } from '../economy/sinks.js';
import { LootModel, RARITIES, SLOTS } from './loot_model.js';
import { MILESTONES, type Milestone } from './player.js';
import {
  ARCHETYPES,
  CLASS_NAMES,
  CLASS_PLAY,
  DANGER,
  PACE,
  PLANNED_TREASURY,
  SUPPLIES,
  TOKEN_SUPPLY,
  type ArchetypeName,
} from './scenario.js';
import { RARITY_NAMES, type Summary } from './simulate.js';
import { COIN_SINKS, GOLD_SINKS, GOLD_SOURCES, type CoinSink } from './world.js';

const KINDS: readonly ArchetypeName[] = ['casual', 'regular', 'hardcore'];

const MILESTONE_NAMES: Readonly<Record<Milestone, string>> = {
  rare: 'First Rare',
  epic: 'First Epic',
  legendary: 'First Legendary',
  mythic: 'First Mythic or better',
  rare_kit: 'Rare in every slot',
  epic_kit: 'Epic in every slot',
  book: 'First recipe book',
  craft: 'First thing crafted',
  hard_contract: 'First hard contract',
  gold_1k: '1,000 gold',
  gold_10k: '10,000 gold',
  gold_100k: '100,000 gold',
};

const SINK_NAMES: Readonly<Record<CoinSink, string>> = {
  repair: 'High-tier repair',
  insure: 'Insurance',
  bind: 'Binding',
  dye: 'Dyes',
  light_upgrade: 'Lantern',
  organ_surgery: 'Organ surgery',
  reroll: 'Re-rolls',
  craft: 'Crucible fees',
  experiment: 'Experiments',
};

function esc(text: string): string {
  return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

/** A whole number with separators, or millions and billions when large. */
function num(value: number): string {
  const abs = Math.abs(value);
  if (abs >= 1e9) return `${(value / 1e9).toFixed(abs >= 1e10 ? 1 : 2)}B`;
  if (abs >= 1e6) return `${(value / 1e6).toFixed(abs >= 1e7 ? 1 : 2)}M`;
  return Math.round(value).toLocaleString('en-GB');
}

/** 'a' or 'an', for a word. */
function article(word: string): string {
  return /^[aeiou]/i.test(word) ? 'an' : 'a';
}

function runs(count: number): string {
  return `${count} run${count === 1 ? '' : 's'}`;
}

function pct(share: number, places = 0): string {
  return `${(share * 100).toFixed(places)}%`;
}

function total(record: Readonly<Record<string, number>>): number {
  return Object.values(record).reduce((sum, value) => sum + value, 0);
}

function range(values: readonly number[]): string {
  if (values.length === 0) return 'none';
  const low = Math.min(...values);
  const high = Math.max(...values);
  return low === high ? num(low) : `${num(low)} to ${num(high)}`;
}

/** Tick marks for an axis from nought to `top`: round steps, four or five of them. */
function ticks(top: number): number[] {
  if (!(top > 0)) return [0, 1];
  const rough = top / 4;
  const power = 10 ** Math.floor(Math.log10(rough));
  const step = [1, 2, 2.5, 5, 10].map((m) => m * power).find((s) => s >= rough) ?? rough;
  const out: number[] = [];
  for (let value = 0; value <= top + step * 0.001; value += step) out.push(value);
  if ((out[out.length - 1] ?? 0) < top) out.push((out[out.length - 1] ?? 0) + step);
  return out;
}

interface Line {
  readonly name: string;
  readonly values: readonly number[];
  readonly tone: string;
  readonly dashed?: boolean;
}

/** A line chart over days, to one scale, with its legend. */
function lineChart(lines: readonly Line[], label: string): string {
  const width = 720;
  const height = 250;
  const left = 64;
  const right = 16;
  const top = 14;
  const bottom = 34;
  const days = Math.max(1, ...lines.map((line) => line.values.length));
  const peak = Math.max(0, ...lines.flatMap((line) => line.values));
  const marks = ticks(peak);
  const ceiling = marks[marks.length - 1] ?? 1;
  const x = (day: number): number => left + ((width - left - right) * day) / Math.max(1, days - 1);
  const y = (value: number): number =>
    top + (height - top - bottom) * (1 - value / Math.max(1e-9, ceiling));
  const grid = marks
    .map(
      (value) =>
        `<line class="grid" x1="${left}" x2="${width - right}" y1="${y(value).toFixed(1)}" y2="${y(value).toFixed(1)}"/>` +
        `<text class="tick" x="${left - 8}" y="${(y(value) + 4).toFixed(1)}" text-anchor="end">${num(value)}</text>`,
    )
    .join('');
  const dayMarks: string[] = [];
  for (let day = 0; day < days; day += 30) {
    dayMarks.push(
      `<text class="tick" x="${x(day).toFixed(1)}" y="${height - 12}" text-anchor="middle">day ${day}</text>`,
    );
  }
  const paths = lines
    .map((line) => {
      const points = line.values
        .map((value, day) => `${day === 0 ? 'M' : 'L'}${x(day).toFixed(1)},${y(value).toFixed(1)}`)
        .join('');
      return `<path class="line ${line.tone}${line.dashed === true ? ' dashed' : ''}" d="${points}"/>`;
    })
    .join('');
  const legend = lines
    .map(
      (line) =>
        `<span class="key"><i class="swatch ${line.tone}${line.dashed === true ? ' dashed' : ''}"></i>${esc(line.name)}</span>`,
    )
    .join('');
  return (
    `<figure class="chart"><svg viewBox="0 0 ${width} ${height}" role="img" aria-label="${esc(label)}">` +
    `${grid}${dayMarks.join('')}${paths}</svg><figcaption>${legend}</figcaption></figure>`
  );
}

interface Bar {
  readonly name: string;
  readonly value: number;
  readonly note?: string;
  readonly tone: string;
}

/** Horizontal bars, to one scale, each labelled with its value. */
function barChart(
  bars: readonly Bar[],
  format: (value: number) => string,
  ceiling?: number,
): string {
  const top = ceiling ?? Math.max(1e-9, ...bars.map((bar) => bar.value));
  return `<div class="bars">${bars
    .map(
      (bar) =>
        `<div class="bar-row"><span class="bar-name">${esc(bar.name)}</span>` +
        `<span class="bar-track"><span class="bar-fill ${bar.tone}" style="width:${Math.max(0.5, (100 * bar.value) / top).toFixed(1)}%"></span></span>` +
        `<span class="bar-value">${format(bar.value)}${bar.note === undefined ? '' : ` <small>${esc(bar.note)}</small>`}</span></div>`,
    )
    .join('')}</div>`;
}

function table(
  headers: readonly string[],
  rows: readonly (readonly string[])[],
  numeric = true,
): string {
  return (
    `<div class="table-wrap"><table${numeric ? ' class="numeric"' : ''}><thead><tr>${headers.map((h) => `<th>${h}</th>`).join('')}</tr></thead>` +
    `<tbody>${rows.map((row) => `<tr>${row.map((cell) => `<td>${cell}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`
  );
}

/** Tokens a day the treasury lost over the last sixty days, and the days left at that rate. */
function runway(summary: Summary): { drain: number; days: number | null } {
  const series = summary.daily.treasury;
  const end = series.length - 1;
  const start = Math.max(0, end - 60);
  const drain = ((series[start] ?? 0) - (series[end] ?? 0)) / Math.max(1, end - start);
  return { drain, days: drain > 0 ? (series[end] ?? 0) / drain : null };
}

/** The most a day's boards can pay one player: the richest daily hard contract and two weekly. */
function boardMost(summary: Summary): number {
  const tokens = (reward: string): number => Number(reward.split(' ')[0]);
  const hard = summary.contracts.filter((contract) => contract.tier === 'hard');
  const daily = Math.max(
    0,
    ...hard.filter((c) => c.cadence === 'daily').map((c) => tokens(c.reward)),
  );
  const weekly = hard
    .filter((c) => c.cadence === 'weekly')
    .map((c) => tokens(c.reward))
    .sort((a, b) => b - a)
    .slice(0, 2)
    .reduce((a, b) => a + b, 0);
  return daily + weekly;
}

function perActive(summary: Summary, value: number): number {
  return value / Math.max(1, summary.totals.activeDays);
}

/** Every price a player pays in coin, from the server's own functions. */
function prices(catalogue: Catalogue): { name: string; tokens: number; note: string }[] {
  const mid = (rarity: number): number => {
    const band = catalogue.bands.find((entry) => entry.rarity === rarity);
    return band === undefined ? 0.5 : (band.qualityMin + band.qualityMax) / 2;
  };
  const piece = (
    rarity: number,
    condition = 1,
  ): { rarity: number; quality: number; condition: number } => ({
    rarity,
    quality: mid(rarity),
    condition,
  });
  const out: { name: string; tokens: number; note: string }[] = [];
  const byTier = new Map<number, number[]>();
  for (const recipe of catalogue.crafting.recipes.values()) {
    const list = byTier.get(recipe.tier) ?? [];
    list.push(feeOf(catalogue, recipe.lines));
    byTier.set(recipe.tier, list);
  }
  for (const [tier, fees] of [...byTier].sort((a, b) => a[0] - b[0])) {
    const sorted = [...fees].sort((a, b) => a - b);
    out.push({
      name: `Crucible fee, tier ${tier}`,
      tokens: sorted[Math.floor(sorted.length / 2)] ?? 0,
      note: `${range(sorted)} across ${sorted.length} recipe${sorted.length === 1 ? '' : 's'}`,
    });
  }
  for (const rarity of [4, 5, 6]) {
    out.push({
      name: `Bind ${article(RARITY_NAMES[rarity] ?? '')} ${RARITY_NAMES[rarity] ?? ''} piece`,
      tokens: bindingCost(catalogue, piece(rarity)),
      note: 'half its whole value, at least 25',
    });
  }
  for (const rarity of [4, 5]) {
    out.push({
      name: `Insure ${article(RARITY_NAMES[rarity] ?? '')} ${RARITY_NAMES[rarity] ?? ''} piece`,
      tokens: insurancePremium(piece(rarity)),
      note: 'until a death spends the policy',
    });
    out.push({
      name: `Mend a broken ${RARITY_NAMES[rarity] ?? ''} piece`,
      tokens: repairCost(piece(rarity, 0)),
      note: 'high-tier repair, from nought',
    });
  }
  out.push({
    name: 'Re-roll a Legendary, first try',
    tokens: Math.max(1, Math.round(marketValue(piece(5)) * (REROLL_FRACTIONS[0] ?? 0.6))),
    note: 'the second costs more',
  });
  const dyes = [...catalogue.premium.dyes.values()].map((dye) => dye.price);
  out.push({ name: 'A dye', tokens: Math.min(...dyes), note: `${range(dyes)}` });
  const lantern = catalogue.items.get('pitch_torch')?.upgradeCost ?? 0;
  out.push({ name: 'Torch to lantern', tokens: lantern, note: 'once, until a death takes it' });
  const surgery = [...catalogue.items.values()]
    .filter((item) => item.kind === 'organ')
    .map((item) => item.surgeryCost ?? 0);
  out.push({ name: 'Organ surgery', tokens: Math.min(...surgery), note: range(surgery) });
  return out;
}

/** A chance, written as plainly as its size allows. */
function odds(share: number): string {
  if (share <= 0) return '–';
  if (share >= 0.995) return '>99%';
  if (share >= 0.1) return `${Math.round(share * 100)}%`;
  if (share >= 0.01) return `${(share * 100).toFixed(1)}%`;
  if (share >= 0.001) return `${(share * 100).toFixed(2)}%`;
  return '<0.1%';
}

/**
 * The chance a run that reaches each of `depths` holds at least one of each kind of treasure,
 * on any floor on the way: one minus e to the minus the floors' rates added up. Read from the
 * loot model, which only counts a find where the floor has a source that could hold it.
 */
function treasureOdds(
  model: LootModel,
  depths: readonly number[],
): { name: string; odds: number[] }[] {
  const deepest = Math.max(...depths);
  const kinds: { name: string; of: (floor: (index: number) => number) => number }[] = [];
  const gear =
    (rarity: number) =>
    (floor: (index: number) => number): number => {
      let sum = 0;
      for (let slot = 0; slot < SLOTS; slot += 1)
        sum += floor(model.at.gear + slot * RARITIES + rarity);
      return sum;
    };
  kinds.push({ name: 'Rare gear', of: gear(3) });
  kinds.push({ name: 'Epic gear', of: gear(4) });
  kinds.push({ name: 'Legendary gear', of: gear(5) });
  kinds.push({ name: 'A named unique', of: gear(9) });
  kinds.push({ name: 'An organ', of: (floor) => floor(model.at.organs) });
  kinds.push({ name: 'A relic', of: (floor) => floor(model.at.relics) });
  for (let tier = 1; tier <= 9; tier += 1) {
    kinds.push({
      name: `A tier ${tier} book or page`,
      of: (floor) => {
        let sum = 0;
        model.library.forEach((entry, index) => {
          if (model.recipes[entry.recipe]?.tier === tier) sum += floor(model.at.library + index);
        });
        return sum;
      },
    });
  }
  const running = kinds.map(() => 0);
  const out = kinds.map((kind) => ({ name: kind.name, odds: [] as number[] }));
  let before: Float64Array = new Float64Array(model.size);
  for (let depth = 1; depth <= deepest; depth += 1) {
    const upTo = model.runTo(depth, 1, 1, 0, new Float64Array(model.size));
    const floor = (index: number): number => (upTo[index] ?? 0) - (before[index] ?? 0);
    kinds.forEach((kind, index) => {
      running[index] = (running[index] ?? 0) + kind.of(floor);
    });
    if (depths.includes(depth)) {
      out.forEach((row, index) => row.odds.push(1 - Math.exp(-(running[index] ?? 0))));
    }
    before = upTo;
  }
  return out;
}

/**
 * Classes (decision 0073): each class's characters, runs and deaths, the gold its runs made, and
 * what its arrows or mana draughts cost; and the game without classes beside it.
 */
function classSection(
  base: Summary,
  without: Summary | undefined,
  dear: Summary | undefined,
  catalogue: Catalogue,
): string {
  const classes = base.classes as Summary['classes'] | undefined;
  if (classes === undefined || !base.scenario.classes) return '';
  const price = (id: string): number =>
    catalogue.store.find((offer) => offer.definition === id)?.price ?? 0;
  const rows = CLASS_NAMES.map((name) => {
    const tally = classes[name];
    const named = catalogue.classes.byId.get(name)?.displayName ?? name;
    const share = tally.goldPerRun <= 0 ? 0 : tally.supplyGoldPerRun / tally.goldPerRun;
    const pricier = dear?.classes?.[name];
    return [
      esc(named),
      num(tally.characters),
      num(tally.runs),
      pct(tally.deathRate, 1),
      num(tally.goldPerRun),
      num(tally.supplyGoldPerRun),
      pct(share, 1),
      pricier === undefined ? '' : num(pricier.supplyGoldPerRun),
    ];
  });
  const goldOf = (summary: Summary): number => perActive(summary, total(summary.totals.goldIn));
  const sunkOf = (summary: Summary): number => perActive(summary, total(summary.totals.goldOut));
  const compare =
    without === undefined
      ? ''
      : `<p>Without classes, a day played makes ${num(goldOf(without))} gold and sinks ${num(sunkOf(without))}; with them, ${num(goldOf(base))} and ${num(sunkOf(base))}. A kit is never sold, so it adds no gold; it only spares a new character the worn odds and ends a death leaves.</p>`;
  return `<section>
  <h2>Classes</h2>
  <p>Every character is made of a class and given its kit once (decision 0069). Rangers buy arrows at ${num(price('arrows'))} gold a bundle of ${num(catalogue.items.get('arrows')?.stack ?? 20)}, and Mystics mana draughts at ${num(price('mana_draught'))} each, when the stash runs short. Assumed: ${CLASS_NAMES.map((name) => `${pct(CLASS_PLAY.shares[name])} ${name}`).join(', ')} of new characters, the same class again after a death ${pct(CLASS_PLAY.loyalty)} of the time; a Ranger looses ${CLASS_PLAY.arrowsPerFloor} arrows a floor and finds ${pct(CLASS_PLAY.arrowsRecovered)} of them again; a Mystic drinks ${CLASS_PLAY.manaDraughtsPerFloor} mana draughts a floor. The floors are assumed as deadly to every class.</p>
  ${table(
    [
      'Class',
      'Characters',
      'Runs',
      'Deaths',
      'Gold made / run',
      'Arrows or draughts / run',
      'Share of gold made',
      'At twice the price',
    ],
    rows,
  )}
  ${compare}
</section>`;
}

export function renderReport(
  summaries: readonly Summary[],
  catalogue: Catalogue,
  before: readonly Summary[] = [],
): string {
  const by = new Map(summaries.map((summary) => [summary.scenario.id, summary]));
  const base = by.get('baseline') ?? summaries[0];
  if (base === undefined)
    return '<title>Descent Economy Simulation</title><p>No scenarios were run.</p>';
  const was = new Map(before.map((summary) => [summary.scenario.id, summary]));
  const wasUnfunded = was.get('baseline');
  const wasFunded = was.get('funded_250k');
  const unfunded = by.get('unfunded');
  const uncapped = by.get('uncapped');
  const selfFunded = by.get('self_funded');
  const growth = by.get('growth');
  const feeHalf = by.get('fee_half');
  const feeDouble = by.get('fee_double');
  const t = base.totals;
  const days = base.scenario.days;
  const goldIn = total(t.goldIn);
  const goldOut = total(t.goldOut);
  const burnt = total(t.burnt);
  const toTreasury = total(t.toTreasury);
  const peakPopulation = Math.max(...base.daily.population);
  const meanActive = base.daily.active.reduce((a, b) => a + b, 0) / Math.max(1, days);
  const entry = Number(ENTRY_MINIMUM_TOKENS);
  const held = peakPopulation * entry;
  const ceiling = Math.floor((TOKEN_SUPPLY - PLANNED_TREASURY) / entry);
  const regular = base.archetypes.regular;
  const casual = base.archetypes.casual;
  const hardcore = base.archetypes.hardcore;
  const hard = (summary: Summary, cadence: string): number[] =>
    summary.contracts
      .filter((contract) => contract.tier === 'hard' && contract.cadence === cadence)
      .map((contract) => Math.round(contract.rate * 100));
  const books = (summary: Summary, tier: number): number =>
    summary.supply.filter((row) => row.tier === tier).reduce((sum, row) => sum + row.books, 0);
  const caps = (tier: number): number =>
    base.supply.filter((row) => row.tier === tier).reduce((sum, row) => sum + row.bookCap, 0);
  const model = new LootModel(catalogue, 30);
  const depths = [3, 6, 10, 13, 16, 20];
  const treasure = treasureOdds(model, depths);
  const left = runway(base);
  const loot = unfunded ?? base;

  // --- Before and after. ---
  const beforeRows: string[][] = [];
  if (wasUnfunded !== undefined) {
    const legendary = (summary: Summary): string => {
      const m = summary.archetypes.regular.milestones.legendary;
      return `${m.medianRuns === null ? '–' : runs(m.medianRuns)} <small>${pct(m.within30)} in 30 days</small>`;
    };
    const epicKit = (summary: Summary): string =>
      pct(summary.archetypes.regular.milestones.epic_kit.within90);
    const share = (summary: Summary): string =>
      pct(total(summary.totals.goldOut) / Math.max(1, total(summary.totals.goldIn)), 1);
    beforeRows.push(
      [
        'Runs that end in a death',
        pct(wasUnfunded.totals.deaths / wasUnfunded.totals.runs),
        pct(loot.totals.deaths / loot.totals.runs),
      ],
      [
        'Floors reached, on average',
        wasUnfunded.totals.meanDepth.toFixed(1),
        loot.totals.meanDepth.toFixed(1),
      ],
      [
        'Gold made a day played',
        num(perActive(wasUnfunded, total(wasUnfunded.totals.goldIn))),
        num(perActive(loot, total(loot.totals.goldIn))),
      ],
      ['Share of gold made that sinks take', share(wasUnfunded), share(loot)],
      ["A regular player's first Legendary", legendary(wasUnfunded), legendary(loot)],
      ['Regular players with Epic in every slot by day 90', epicKit(wasUnfunded), epicKit(loot)],
      [
        'Tier 3 books found in six months',
        `${num(books(wasUnfunded, 3))} of ${num(caps(3))}`,
        `${num(books(loot, 3))} of ${num(caps(3))}`,
      ],
      [
        'Tier 4 books found in six months',
        `${num(books(wasUnfunded, 4))} of ${num(caps(4))}`,
        `${num(books(loot, 4))} of ${num(caps(4))}`,
      ],
      [
        'Tier 5 books found in six months',
        `${num(books(wasUnfunded, 5))} of ${num(caps(5))}`,
        `${num(books(loot, 5))} of ${num(caps(5))}`,
      ],
    );
  }
  if (wasFunded !== undefined) {
    beforeRows.push(
      [
        'Daily hard contracts finished by',
        `${range(hard(wasFunded, 'daily'))}%`,
        `${range(hard(base, 'daily'))}%`,
      ],
      [
        'Weekly hard contracts finished by',
        `${range(hard(wasFunded, 'weekly'))}%`,
        `${range(hard(base, 'weekly'))}%`,
      ],
      [
        'Contract tokens wanted a day played',
        num(perActive(wasFunded, wasFunded.totals.contractEarned)),
        num(perActive(base, t.contractEarned)),
      ],
      ['Treasury after six months, from 100M', num(wasFunded.totals.treasury), num(t.treasury)],
    );
  }

  // --- Findings, worded from the numbers. ---
  const legendary = treasure.find((row) => row.name === 'Legendary gear');
  const epic = treasure.find((row) => row.name === 'Epic gear');
  const organ = treasure.find((row) => row.name === 'An organ');
  const at = (row: { odds: number[] } | undefined, depth: number): string =>
    odds(row?.odds[depths.indexOf(depth)] ?? 0);
  const findings: string[] = [
    `<strong>The rare is rare by the run now, not by the container.</strong> Each floor decides once how much treasure it hides, whatever its count of urns. A run to the sixth floor holds an Epic ${at(epic, 6)} of the time and a Legendary ${at(legendary, 6)}; to the thirteenth, ${at(epic, 13)} and ${at(legendary, 13)}. An organ is in ${at(organ, 6)} of runs to the sixth floor.`,
    `<strong>A Legendary is a story again.</strong> A regular player's first takes a median ${runs(regular.milestones.legendary.medianRuns ?? 0)}; ${pct(regular.milestones.legendary.within30)} have one within 30 days, ${pct(casual.milestones.legendary.within30)} of casual players and ${pct(hardcore.milestones.legendary.within30)} of hardcore ones.`,
    `<strong>The capped books last.</strong> In six months ${num(books(base, 3))} of the ${num(caps(3))} tier 3 books are found, ${num(books(base, 4))} of ${num(caps(4))} tier 4 and ${num(books(base, 5))} of ${num(caps(5))} tier 5. None runs out.`,
    `<strong>Hard contracts are hard.</strong> Daily ones are finished by ${range(hard(base, 'daily'))}% of the players offered them, weekly ones by ${range(hard(base, 'weekly'))}%. A casual player earns ${num(casual.tokensPerDayPlayed)} tokens a day played from them, a regular ${num(regular.tokensPerDayPlayed)} and a hardcore player ${num(hardcore.tokensPerDayPlayed)}. The 9,999 a day per-account cap never binds: the most the boards can pay one player in a day is ${num(boardMost(base))}.`,
    `<strong>Funded at 250,000 a day, the treasury lasts.</strong> Contracts want ${num(perActive(base, t.contractEarned))} tokens a day played and are paid ${num(perActive(base, t.contractPaid))}; sinks return ${num(perActive(base, toTreasury))}. The planned 100,000,000 stands at ${num(t.treasury)} after ${days} days, ${left.days === null ? 'and is growing' : `losing ${num(left.drain)} a day: about ${(left.days / 365).toFixed(1)} years left at this population`}. On the busiest days the cap is reached and ${num(t.refused.treasury_cap)} tokens of finished contracts went unpaid in six months.`,
    `<strong>Gold still outruns its sinks.</strong> A player makes ${num(perActive(base, goldIn))} gold a day played and spends ${num(perActive(base, goldOut))}: sinks take ${pct(goldOut / Math.max(1, goldIn), 0)}, against 3% before. Closing the gap would take sinks worth about ${num(perActive(base, goldIn - goldOut))} gold a day played.`,
  ];
  if (feeHalf !== undefined && feeDouble !== undefined) {
    findings.push(
      `<strong>Deposits still set the burn.</strong> Halving the crucible fee changes total burn by ${pct(total(feeHalf.totals.burnt) / burnt - 1)}, and doubling it by ${pct(total(feeDouble.totals.burnt) / burnt - 1)}.`,
    );
  }
  findings.push(
    `<strong>The entry holding still caps the player base.</strong> At ${num(peakPopulation)} players at once, ${num(held)} tokens (${pct(held / TOKEN_SUPPLY)} of the billion) sit in wallets to let them in, and no more than ${num(ceiling)} could ever play at once.`,
  );

  // --- Tables. ---
  const scenarioRows = summaries.map((summary) => {
    const s = summary.totals;
    const gi = total(s.goldIn);
    return [
      `<span class="scenario">${esc(summary.scenario.title)}</span>`,
      num(summary.scenario.players),
      pct(s.deaths / Math.max(1, s.runs)),
      s.meanDepth.toFixed(1),
      num(perActive(summary, gi)),
      pct(total(s.goldOut) / Math.max(1, gi), 1),
      num(perActive(summary, total(s.burnt))),
      num(perActive(summary, total(s.toTreasury))),
      num(perActive(summary, s.contractPaid)),
      summary.scenario.treasuryStart > 0 || s.contractPaid > 0 ? num(s.treasury) : '–',
      num(s.craftSuccesses),
    ];
  });

  const progressRows = MILESTONES.map((milestone) => {
    const cells = [MILESTONE_NAMES[milestone]];
    for (const kind of KINDS) {
      const m = base.archetypes[kind].milestones[milestone];
      cells.push(
        `${pct(m.within30)} <small>${m.medianRuns === null ? '' : runs(m.medianRuns)}</small>`,
      );
    }
    return cells;
  });

  const supplyRows = base.supply
    .filter((row) => row.bookCap > 0)
    .map((row) => {
      const then = wasUnfunded?.supply.find((other) => other.recipe === row.recipe);
      const when = (copies: number, day: number): string =>
        `${num(copies)} · ${day >= 0 ? `ran out day ${day}` : '<span class="ok">lasts</span>'}`;
      return [
        esc(row.recipe.replace(/_/g, ' ')),
        String(row.tier),
        `${num(row.bookCap)} / ${num(row.pageCap)}`,
        ...(then === undefined ? [] : [when(then.books, then.bookCapDay)]),
        when(row.books, row.bookCapDay),
      ];
    });

  const contractBars = (cadence: string): Bar[] =>
    base.contracts
      .filter((contract) => contract.cadence === cadence)
      .map((contract) => ({
        name: contract.title,
        value: contract.rate,
        note: contract.reward,
        tone:
          contract.tier === 'hard'
            ? contract.rate > 0.3
              ? 'warn'
              : contract.rate < 0.03
                ? 'dead'
                : 'token'
            : 'gold',
      }));

  const spendBars: Bar[] = COIN_SINKS.map((sink) => ({
    name: SINK_NAMES[sink],
    value: (t.burnt[sink] ?? 0) + (t.toTreasury[sink] ?? 0),
    note: `${pct(((t.burnt[sink] ?? 0) + (t.toTreasury[sink] ?? 0)) / Math.max(1, burnt + toTreasury))}`,
    tone: sink === 'craft' || sink === 'experiment' ? 'burn' : 'token',
  })).sort((a, b) => b.value - a.value);

  const goldNames: Record<string, string> = {
    drops: 'Dropped by containers and bodies',
    piles: 'Loose piles',
    sales: 'Sold to the quartermaster',
    contracts: 'Routine contracts',
    store: 'Supplies bought',
    repair: 'Basic repairs',
  };
  const goldBars: Bar[] = [
    ...GOLD_SOURCES.map((source) => ({
      name: goldNames[source] ?? source,
      value: perActive(base, t.goldIn[source] ?? 0),
      tone: 'gold',
    })),
    ...GOLD_SINKS.map((sink) => ({
      name: goldNames[sink] ?? sink,
      value: perActive(base, t.goldOut[sink] ?? 0),
      tone: 'burn',
    })),
  ];

  const priceRows = prices(catalogue).map((price) => {
    const cells = [esc(price.name), num(price.tokens), `<small>${esc(price.note)}</small>`];
    for (const kind of ['regular', 'hardcore'] as const) {
      const rate = base.archetypes[kind].tokensPerDayPlayed;
      cells.push(rate > 0 ? (price.tokens / rate).toFixed(1) : '–');
    }
    return cells;
  });

  const treasuryLines: Line[] = [
    { name: 'As it stands, 250,000 a day', values: base.daily.treasury, tone: 'token' },
  ];
  if (uncapped !== undefined)
    treasuryLines.push({ name: 'No total cap', values: uncapped.daily.treasury, tone: 'burn' });
  if (growth !== undefined)
    treasuryLines.push({
      name: 'Three times the players',
      values: growth.daily.treasury,
      tone: 'gold',
      dashed: true,
    });

  const goldOverTime = (summary: Summary): Line[] =>
    KINDS.map((kind, index) => {
      const sampled = summary.archetypes[kind].goldOverTime;
      const values = Array.from(
        { length: days },
        (_unused, day) => sampled[Math.min(sampled.length - 1, Math.floor(day / 10))] ?? 0,
      );
      return { name: kind, values, tone: ['muted', 'gold', 'burn'][index] ?? 'gold' };
    });

  const oddsTable = table(
    ['In the dungeon at all, on a run that reaches floor', ...depths.map(String)],
    treasure.map((row) => [esc(row.name), ...row.odds.map(odds)]),
  );

  const assumptions = table(
    ['', ...ARCHETYPES.map((kind) => kind.name)],
    [
      ['Share of players', ...ARCHETYPES.map((k) => pct(k.share))],
      ['Plays on a given day', ...ARCHETYPES.map((k) => pct(k.playChance))],
      ['Minutes on a day played', ...ARCHETYPES.map((k) => `${k.minutes[0]} to ${k.minutes[1]}`)],
      ['Median days before quitting', ...ARCHETYPES.map((k) => String(k.lifetimeDays))],
      [
        'Floors past comfort aimed for',
        ...ARCHETYPES.map((k) => (k.aggression > 0 ? `+${k.aggression}` : String(k.aggression))),
      ],
      [
        'Containers / bodies searched',
        ...ARCHETYPES.map((k) => `${pct(k.searchContainers)} / ${pct(k.searchBodies)}`),
      ],
      ['Runs planned around a contract', ...ARCHETYPES.map((k) => pct(k.chase))],
      [
        'Coin deposited, then monthly',
        ...ARCHETYPES.map((k) => `${num(k.deposit)}, ${num(k.monthlyDeposit)}`),
      ],
      ['Insures from', ...ARCHETYPES.map((k) => RARITY_NAMES[k.insureFrom] ?? '')],
      ['Binds a piece, each month', ...ARCHETYPES.map((k) => pct(k.bindChance))],
      ['Dyes a month', ...ARCHETYPES.map((k) => String(k.dyesPerMonth))],
      ['Crafts a known upgrade, per camp visit', ...ARCHETYPES.map((k) => pct(k.craftAppetite))],
    ],
    false,
  );

  return `<meta charset="utf-8">
<title>Descent Economy Simulation</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;500&family=IBM+Plex+Sans:wght@400;500;600&family=Pixelify+Sans:wght@500;700&display=swap">
<style>
/* Layout: one reading column of findings, then evidence sections; charts and tables run full width. */
:root {
  --bg: #eceef0; --panel: #f8f9fa; --ink: #1a2026; --muted: #5a646e; --rule: #cfd5da;
  --gold: #a26a08; --token: #3f55c4; --treasury: #13806f; --burn: #b23a2a; --warn: #b8730c; --dead: #8a929a;
  --display: "Pixelify Sans", "IBM Plex Mono", ui-monospace, monospace;
  --body: "IBM Plex Sans", system-ui, -apple-system, "Segoe UI", sans-serif;
  --data: "IBM Plex Mono", ui-monospace, "SFMono-Regular", Menlo, monospace;
}
@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) {
  --bg: #111417; --panel: #181c20; --ink: #e3e1db; --muted: #98a1aa; --rule: #2a3036;
  --gold: #e2a63a; --token: #8f9dff; --treasury: #4cc2ac; --burn: #ff7d69; --warn: #f0a640; --dead: #6d757d; color-scheme: dark; } }
:root[data-theme="dark"] {
  --bg: #111417; --panel: #181c20; --ink: #e3e1db; --muted: #98a1aa; --rule: #2a3036;
  --gold: #e2a63a; --token: #8f9dff; --treasury: #4cc2ac; --burn: #ff7d69; --warn: #f0a640; --dead: #6d757d; color-scheme: dark; }
body { background: var(--bg); color: var(--ink); font: 15px/1.6 var(--body); }
.page { max-width: 1040px; margin: 0 auto; padding: 40px 20px 72px; display: grid; gap: 44px; }
header { display: grid; gap: 10px; }
.eyebrow { font: 500 12px/1 var(--data); letter-spacing: .12em; text-transform: uppercase; color: var(--muted); }
h1 { font: 700 clamp(30px, 5vw, 46px)/1.05 var(--display); margin: 0; letter-spacing: .01em; text-wrap: balance; }
h2 { font: 600 22px/1.25 var(--body); margin: 0; text-wrap: balance; }
h3 { font: 600 16px/1.3 var(--body); margin: 0; }
p { margin: 0; max-width: 68ch; }
small { color: var(--muted); font-size: 12px; }
.lede { color: var(--muted); max-width: 72ch; }
section { display: grid; gap: 16px; min-width: 0; }
.findings { display: grid; gap: 12px; padding: 0; margin: 0; list-style: none; counter-reset: f; }
.findings li { display: grid; grid-template-columns: 2.2em 1fr; gap: 6px; max-width: 80ch; }
.findings li::before { counter-increment: f; content: counter(f); font: 700 18px/1.4 var(--display); color: var(--gold); }
.callout { background: var(--panel); border: 1px solid var(--rule); border-radius: 6px; padding: 18px 20px; display: grid; gap: 10px; }
.callout ol { margin: 0; padding-left: 1.3em; display: grid; gap: 8px; max-width: 82ch; }
.kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: 1px; background: var(--rule); border: 1px solid var(--rule); border-radius: 6px; overflow: hidden; }
.kpi { background: var(--panel); padding: 14px 16px; display: grid; gap: 2px; }
.kpi b { font: 500 22px/1.2 var(--data); font-variant-numeric: tabular-nums; }
.kpi span { color: var(--muted); font-size: 12.5px; }
.two { display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 24px; }
.two > * { min-width: 0; }
.chart { margin: 0; display: grid; gap: 6px; }
.chart svg { width: 100%; height: auto; display: block; }
.grid { stroke: var(--rule); stroke-width: 1; }
.tick { fill: var(--muted); font: 11px var(--data); }
.line { fill: none; stroke-width: 2; }
.line.dashed, .swatch.dashed { stroke-dasharray: 5 4; }
.line.gold { stroke: var(--gold); } .line.token { stroke: var(--token); } .line.treasury { stroke: var(--treasury); }
.line.burn { stroke: var(--burn); } .line.muted { stroke: var(--muted); }
figcaption { display: flex; flex-wrap: wrap; gap: 6px 18px; font-size: 12.5px; color: var(--muted); }
.key { display: inline-flex; align-items: center; gap: 6px; }
.swatch { width: 18px; height: 3px; display: inline-block; border-radius: 2px; }
.swatch.gold, .bar-fill.gold { background: var(--gold); } .swatch.token, .bar-fill.token { background: var(--token); }
.swatch.treasury { background: var(--treasury); } .swatch.burn, .bar-fill.burn { background: var(--burn); }
.swatch.muted { background: var(--muted); } .bar-fill.warn { background: var(--warn); } .bar-fill.dead { background: var(--dead); }
.bars { display: grid; gap: 6px; }
.bar-row { display: grid; grid-template-columns: minmax(120px, 15em) 1fr minmax(84px, auto); gap: 10px; align-items: center; font-size: 13.5px; }
.bar-name { overflow-wrap: anywhere; }
.bar-track { height: 10px; background: var(--rule); border-radius: 3px; overflow: hidden; }
.bar-fill { display: block; height: 100%; }
.bar-value { font: 12.5px var(--data); font-variant-numeric: tabular-nums; text-align: right; }
.table-wrap { overflow-x: auto; border: 1px solid var(--rule); border-radius: 6px; background: var(--panel); }
table { border-collapse: collapse; width: 100%; font-size: 13.5px; }
th, td { padding: 8px 12px; text-align: left; border-bottom: 1px solid var(--rule); vertical-align: top; }
thead th { font: 500 11.5px/1.3 var(--data); text-transform: uppercase; letter-spacing: .06em; color: var(--muted); white-space: nowrap; }
tbody tr:last-child td { border-bottom: 0; }
table.numeric td:not(:first-child) { font-family: var(--data); font-variant-numeric: tabular-nums; white-space: nowrap; }
.scenario { font-family: var(--body); }
.ok { color: var(--treasury); }
.legend-note { font-size: 12.5px; color: var(--muted); }
code { font: 13px var(--data); }
@media (max-width: 560px) { .bar-row { grid-template-columns: 1fr minmax(70px, auto); } .bar-track { grid-column: 1 / -1; grid-row: 2; } }
</style>
<div class="page">
<header>
  <span class="eyebrow">The Descent · decisions 0041 and 0042 · the retune</span>
  <h1>Descent Economy Simulation</h1>
  <p class="lede">The game as it now stands: treasure decided by the floor, loot thinned to the containers a floor really holds, contracts reworked and funded at 250,000 tokens a day from the planned treasury. ${num(base.scenario.players)} players join over ${days} days, about ${num(peakPopulation)} playing at any time and ${num(meanActive)} on a given day. Loot, prices, recipes and contracts are the game’s own; how players behave is assumed, and listed at the end.</p>
</header>

${
  beforeRows.length === 0
    ? ''
    : `<section>
  <h2>Before and after the retune</h2>
  <p>The economy simulation’s first run (decision 0041) against the game now. Loot and gold compare the two with contracts unfunded; contracts and the treasury compare them funded at 250,000 a day.</p>
  ${table(['', 'Before', 'Now'], beforeRows)}
</section>`
}

<section>
  <h2>A run’s chances</h2>
  <p>The chance that a run reaching each floor holds at least one of each kind of treasure, on any floor on the way. A floor hides its treasure in its own containers and bodies, so a run finds it only by searching: a regular player, searching about two in three, finds roughly two thirds of what a floor holds.</p>
  ${oddsTable}
</section>

<section>
  <h2>What the simulation found</h2>
  <ol class="findings">${findings.map((finding) => `<li><span>${finding}</span></li>`).join('')}</ol>
</section>

<section class="callout">
  <h2>Still the owner’s to decide</h2>
  <ol>
    <li><strong>Gold sinks.</strong> Gold made is still several times gold spent; sinks worth about ${num(perActive(base, goldIn - goldOut))} gold a day played would close it. Lantern oil by the floor, stash space or reagents from the quartermaster are candidates, each a design choice.</li>
    <li><strong>The entry holding against the player count.</strong> Fifty thousand tokens each caps how many can play at once at about ${num(ceiling)}.</li>
    <li><strong>The high-tier repair line stays at Epic.</strong> Epic gear is now treasure, not the common run of a floor, so coin repair is the premium it was meant to be. Moving it remains an option.</li>
    <li><strong>Telemetry.</strong> The death rate, minutes a floor takes, runs a day and deposits are still assumptions, and should be replaced with playtest numbers before mainnet.</li>
  </ol>
</section>

<section>
  <h2>The economy as it stands</h2>
  <div class="kpis">
    <div class="kpi"><b>${num(t.runs)}</b><span>runs</span></div>
    <div class="kpi"><b>${pct(t.deaths / Math.max(1, t.runs))}</b><span>of runs end in a death</span></div>
    <div class="kpi"><b>${t.meanDepth.toFixed(1)}</b><span>floors reached, on average</span></div>
    <div class="kpi"><b>${num(perActive(base, goldIn))}</b><span>gold made a day played</span></div>
    <div class="kpi"><b>${num(t.deposited)}</b><span>coin deposited</span></div>
    <div class="kpi"><b>${num(t.contractPaid)}</b><span>tokens paid by contracts</span></div>
    <div class="kpi"><b>${num(burnt)}</b><span>coin burnt</span></div>
  </div>
  <div class="two">
    <div><h3>Players, day by day</h3>${lineChart(
      [
        { name: 'Still playing', values: base.daily.population, tone: 'muted' },
        { name: 'Played that day', values: base.daily.active, tone: 'gold' },
      ],
      'Players still playing and playing each day',
    )}</div>
    <div><h3>Coin, day by day</h3>${lineChart(
      [
        { name: 'Deposited', values: base.daily.deposited, tone: 'token' },
        { name: 'Paid by contracts', values: base.daily.contractPaid, tone: 'gold' },
        { name: 'Burnt', values: base.daily.burnt, tone: 'burn' },
        { name: 'To the treasury', values: base.daily.toTreasury, tone: 'treasury' },
      ],
      'Coin deposited, paid, burnt and returned to the treasury each day',
    )}</div>
  </div>
</section>

<section>
  <h2>Gold</h2>
  <p>Gold made and spent on an average day played.</p>
  ${barChart(goldBars, (value) => num(value))}
  <h3>Median gold held by those still playing</h3>
  ${lineChart(goldOverTime(base), 'Median gold held by each kind of player')}
</section>

${classSection(base, by.get('no_classes'), by.get('class_supplies_double'), catalogue)}

<section>
  <h2>Tokens and the treasury</h2>
  <p>Hard contracts pay tokens from the treasury, inside 9,999 a day for one account and 250,000 a day for every account together. Every coin sink returns half its take to the treasury; the crucible burns all of its fee.</p>
  ${lineChart(treasuryLines, 'Treasury balance under each funding choice')}
  ${table(
    [
      'Scenario',
      'Wanted / day played',
      'Paid / day played',
      'Back to treasury / day played',
      'Treasury at the end',
      'A regular earns / day played',
      'Runway',
    ],
    [base, selfFunded, uncapped, growth]
      .filter((summary): summary is Summary => summary !== undefined)
      .map((summary) => {
        const remaining = runway(summary);
        return [
          esc(summary.scenario.title),
          num(perActive(summary, summary.totals.contractEarned)),
          num(perActive(summary, summary.totals.contractPaid)),
          num(perActive(summary, total(summary.totals.toTreasury))),
          num(summary.totals.treasury),
          num(summary.archetypes.regular.tokensPerDayPlayed),
          summary.scenario.treasuryStart === 0
            ? 'pays only what comes in'
            : remaining.days === null
              ? 'growing'
              : `${(remaining.days / 365).toFixed(1)} years`,
        ];
      }),
  )}
  <h3>Where coin is spent</h3>
  ${barChart(spendBars, (value) => num(value))}
</section>

<section>
  <h2>How long a new player takes</h2>
  <p>Share of players who joined in launch week who reached each milestone within 30 days, with the median runs it took those who did.</p>
  ${table(['Milestone', 'Casual', 'Regular', 'Hardcore'], progressRows)}
  <h3>What things cost, in days of contract earnings</h3>
  <p>Coin prices from the server’s own functions, and the days played it takes a player to earn each from hard contracts.</p>
  ${table(['Price', 'Tokens', '', 'Regular', 'Hardcore'], priceRows)}
</section>

<section>
  <h2>The crucible and the library</h2>
  <p>${num(t.craftSuccesses)} things crafted from ${num(t.craftAttempts)} attempts; ${pct(casual.crafted)} of casual and ${pct(regular.crafted)} of regular players ever crafted. Copies found of each capped recipe in six months.</p>
  ${table(['Recipe', 'Tier', 'Caps: books / each page', ...(wasUnfunded === undefined ? [] : ['Before']), 'Now'], supplyRows)}
</section>

<section>
  <h2>Contracts</h2>
  <p>Share of the players offered each contract who finished it. Amber marks a hard contract most players finish; grey one almost nobody does.</p>
  <div class="two">
    <div><h3>Daily</h3>${barChart(contractBars('daily'), (value) => pct(value), 1)}</div>
    <div><h3>Weekly</h3>${barChart(contractBars('weekly'), (value) => pct(value), 1)}</div>
  </div>
</section>

<section>
  <h2>Every scenario</h2>
  ${table(
    [
      'Scenario',
      'Players',
      'Deaths',
      'Depth',
      'Gold / day played',
      'Gold sunk',
      'Burnt / day played',
      'To treasury / day played',
      'Contracts paid / day played',
      'Treasury at the end',
      'Crafted',
    ],
    scenarioRows,
  )}
  <ul class="lede">${summaries.map((summary) => `<li><strong>${esc(summary.scenario.title)}.</strong> ${esc(summary.scenario.question)}</li>`).join('')}</ul>
</section>

<section>
  <h2>What was assumed</h2>
  <p>Read from the game: every loot table, treasure rate, floor, creature, price, recipe, cap and contract, and the server’s rules for each. Assumed: how players behave, below, and three things about the dungeon itself.</p>
  ${assumptions}
  <p><strong>Danger.</strong> A floor at a player’s comfort depth kills ${pct(DANGER.atComfort)} of the time, rising or falling by a factor of ${Math.exp(DANGER.growth).toFixed(2)} for each floor past or short of it. Comfort is ${DANGER.comfortBase} floor plus ${DANGER.perGear} for each point of gear rarity and ${DANGER.perSkill} for full skill. A carried rope saves ${pct(DANGER.ropeSave)} of deaths.</p>
  <p><strong>Pace.</strong> Crossing a floor to its stairs takes ${PACE.crossing} minutes; each container searched adds ${PACE.perContainer * 60} seconds and each body ${PACE.perBody * 60}. A run must fit the session and the server’s three-hour limit, so going deeper means searching less.</p>
  <p><strong>The bag.</strong> ${SUPPLIES.bagCells} cells of loot are carried home to sell, the best gold per cell first. Upgrades are worn at once, and anything not worn is sold, as there is no marketplace yet.</p>
</section>
</div>`;
}
