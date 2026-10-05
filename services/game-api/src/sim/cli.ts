/**
 * Runs the economy simulation and writes what it found. Decision 0041.
 *
 *     npm run sim                          every scenario, 10,000 players, 180 days
 *     npm run sim -- --only=baseline       one scenario
 *     npm run sim -- --players=2000        fewer players, for a quick look
 *     npm run sim -- --render              the page again from the last summary, without running
 *     npm run sim -- --before=old.json     with what changed since an earlier run's summary
 *
 * Writes `summary.json` and `report.html` into `--out` (default `sim-out/`, which git
 * ignores). Needs no database: it reads the same content the server boots from.
 */

import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { loadCatalogue } from '../content/catalogue.js';
import { loadContractBook } from '../contracts/book.js';
import { LootModel } from './loot_model.js';
import { renderReport } from './report.js';
import { SCENARIOS, type Scenario } from './scenario.js';
import { MODEL_DEPTH, simulate, type Summary } from './simulate.js';

function option(name: string): string | undefined {
  const prefix = `--${name}=`;
  return process.argv.find((arg) => arg.startsWith(prefix))?.slice(prefix.length);
}

async function main(): Promise<void> {
  const catalogue = await loadCatalogue();
  const book = await loadContractBook(catalogue);
  const model = new LootModel(catalogue, MODEL_DEPTH);
  const only = option('only')?.split(',');
  const players = option('players');
  const days = option('days');
  const out = resolve(option('out') ?? 'sim-out');
  const beforePath = option('before');
  const before =
    beforePath === undefined
      ? []
      : (JSON.parse(await readFile(resolve(beforePath), 'utf8')) as Summary[]);
  if (process.argv.includes('--render')) {
    const saved = JSON.parse(await readFile(join(out, 'summary.json'), 'utf8')) as Summary[];
    await writeFile(join(out, 'report.html'), renderReport(saved, catalogue, before));
    console.log(`wrote ${join(out, 'report.html')} from the saved summary`);
    return;
  }
  const chosen: Scenario[] = SCENARIOS.filter(
    (scenario) => only === undefined || only.includes(scenario.id),
  ).map((scenario) => ({
    ...scenario,
    ...(players !== undefined ? { players: Number(players) } : {}),
    ...(days !== undefined ? { days: Number(days) } : {}),
  }));
  if (chosen.length === 0) throw new Error(`no scenario called ${String(only)}`);

  const summaries: Summary[] = [];
  for (const scenario of chosen) {
    const summary = simulate(scenario, catalogue, book, model);
    summaries.push(summary);
    const t = summary.totals;
    const burnt = Object.values(t.burnt).reduce((a, b) => a + b, 0);
    const goldIn = Object.values(t.goldIn).reduce((a, b) => a + b, 0);
    const goldOut = Object.values(t.goldOut).reduce((a, b) => a + b, 0);
    console.log(
      `${scenario.id.padEnd(16)} ${(summary.wallMs / 1000).toFixed(1).padStart(5)}s  runs ${t.runs}  ` +
        `deaths ${((100 * t.deaths) / Math.max(1, t.runs)).toFixed(1)}%  depth ${t.meanDepth.toFixed(1)}  ` +
        `burnt ${Math.round(burnt)}  deposited ${Math.round(t.deposited)}  paid ${Math.round(t.contractPaid)}  ` +
        `gold in ${Math.round(goldIn)} out ${Math.round(goldOut)}`,
    );
  }
  await mkdir(out, { recursive: true });
  await writeFile(join(out, 'summary.json'), JSON.stringify(summaries, null, 1));
  await writeFile(join(out, 'report.html'), renderReport(summaries, catalogue, before));
  console.log(`wrote ${join(out, 'summary.json')} and report.html`);
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
