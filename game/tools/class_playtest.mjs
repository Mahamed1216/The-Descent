// Plays every class through the real game online, end to end (Phase 13 playtest pass):
//   node game/tools/class_playtest.mjs [out dir]
//
// Starts the service with its local launcher against the local PostgreSQL and Redis
// (`docker compose up -d` in services/game-api), as play_smoke.mjs does. Then, for each of the
// four classes, a player of its own:
// - is made a character of the class in a look, as the camp does, and finds its kit in the stash;
// - goes down carrying the kit, wears it from the pack, and fights the two nearest creatures the
//   way what it holds is fought with (ScriptedFighter): a bow keeps its distance and draws to the
//   full, a focus wards and casts sparks with a mana draught between, a shield goes in behind it,
//   anything else strikes and steps back; and drinks when hurt;
// - walks to the gate and goes out;
// and the service is asked what came home.
//
// Each is checked, and what each did is measured (creatures struck and killed, health lost,
// arrows loosed, mana spent, how the run ended), written as playtest.json and playtest.md beside
// each player's own events. A player is played by the instance probe; the server's test hooks
// stand it beside a creature and the gate (`warp`), which never run on a public server.

import { spawn, execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SERVICE = join(ROOT, 'services', 'game-api');
const GODOT =
  process.env.GODOT ?? join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const OUT = process.argv[2] ?? join(ROOT, 'reports', 'playtest');
const API_PORT = 18900 + Math.floor(Math.random() * 400);
const API = `http://127.0.0.1:${API_PORT}`;
const DATABASE =
  process.env.DATABASE_URL ?? 'postgres://descent:descent_local_only@127.0.0.1:55432/descent';

const env = {
  ...process.env,
  DESCENT_ENV: 'local',
  DATABASE_URL: DATABASE,
  REDIS_URL: process.env.REDIS_URL ?? 'redis://127.0.0.1:56379',
  API_HOST: '127.0.0.1',
  API_PORT: String(API_PORT),
  PUBLIC_ORIGIN: API,
  TRUST_PROXY: '1',
  INSTANCE_TICKET_SECRET: randomBytes(32).toString('hex'),
  INSTANCE_LAUNCHER: 'local',
  INSTANCE_PORTS: '17360-17389',
  INSTANCE_JOIN_WINDOW_SECONDS: '60',
  INSTANCE_API_URL: API,
  INSTANCE_GODOT: GODOT,
  INSTANCE_TEST_HOOKS: '1',
  LOG_LEVEL: 'warn',
};

/** Each class's look, how it wears its kit from the pack, and how many pieces that is. */
const CLASSES = {
  knight: { look: { cloth: 1, leather: 0, metal: 4, skin: 2 }, wear: 'wear', worn: 4 },
  ranger: { look: { cloth: 2, leather: 1, metal: 3, skin: 3 }, wear: 'wear:torch', worn: 4 },
  mystic: { look: { cloth: 7, leather: 2, metal: 0, skin: 1 }, wear: 'wear:torch', worn: 3 },
  assassin: { look: { cloth: 6, leather: 3, metal: 2, skin: 5 }, wear: 'wear:torch', worn: 4 },
};

/** How long each of the two creatures is fought for, in seconds. */
const FIGHT_SECONDS = 35;

const failures = [];
function check(ok, what) {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
  if (!ok) failures.push(what);
  return ok;
}

function run(command, args, options = {}) {
  const child = spawn(command, args, { stdio: ['ignore', 'pipe', 'pipe'], ...options });
  child.lines = [];
  const take = (chunk) => child.lines.push(...chunk.toString().split(/\r?\n/));
  child.stdout.on('data', take);
  child.stderr.on('data', take);
  child.done = new Promise((done) => child.on('exit', done));
  return child;
}

function probe(seat, steps) {
  return run(GODOT, [
    '--headless',
    '--max-fps',
    '30',
    '--path',
    join(ROOT, 'game'),
    'res://tools/instance_probe.tscn',
    '--',
    `--join=${seat.host}:${seat.port}`,
    `--ticket=${seat.ticket}`,
    `--steps=${steps}`,
    '--limit=240',
  ]);
}

function events(child) {
  return child.lines
    .filter((line) => line.startsWith('PROBE '))
    .map((line) => {
      try {
        return JSON.parse(line.slice('PROBE '.length));
      } catch {
        return null;
      }
    })
    .filter((event) => event !== null);
}

const wait = (ms) => new Promise((done) => setTimeout(done, ms));

async function until(test, seconds) {
  const deadline = Date.now() + seconds * 1000;
  while (Date.now() < deadline) {
    if (await test()) return true;
    await wait(250);
  }
  return false;
}

let address = Math.floor(Math.random() * 200);
async function call(player, method, path, body) {
  const response = await fetch(`${API}${path}`, {
    method,
    headers: {
      'content-type': 'application/json',
      ...(player === null
        ? { 'x-forwarded-for': `10.88.${address % 250}.7` }
        : { authorization: `Bearer ${player.access_token}` }),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let parsed = {};
  try {
    parsed = text === '' ? {} : JSON.parse(text);
  } catch {
    parsed = { raw: text };
  }
  return { status: response.status, body: parsed };
}

/** Names nobody in the development database has. */
function fresh(prefix) {
  let name = prefix;
  for (let index = 0; index < 5; index += 1) {
    name += 'bcdfghjlmnpqrstvwxz'[Math.floor(Math.random() * 19)];
  }
  return name;
}

async function newPlayer(prefix) {
  address += 1;
  const registered = await call(null, 'POST', '/v1/auth/device', {});
  if (registered.status !== 201) throw new Error(`could not register: ${registered.status}`);
  const player = registered.body;
  player.name = fresh(prefix);
  const named = await call(player, 'POST', '/v1/account/username', { username: player.name });
  if (named.status !== 200) throw new Error(`could not name ${player.name}: ${named.status}`);
  return player;
}

/** What one player did, read from its probe's events and the service's stash afterwards. */
async function measure(id, child, player, plan, kit) {
  const seen = events(child);
  writeFileSync(join(OUT, `${id}.jsonl`), seen.map((e) => JSON.stringify(e)).join('\n'));
  // The first errors its game met, with where each was, for judging the run.
  const wrong = [];
  child.lines.forEach((line, index) => {
    if (/ERROR/.test(line) && wrong.length < 60) wrong.push(line, child.lines[index + 1] ?? '');
  });
  writeFileSync(join(OUT, `${id}.errors.txt`), wrong.join('\n'));
  const packs = seen.filter((e) => e.event === 'pack');
  const vitals = seen.filter((e) => e.event === 'vitals');
  const positions = seen.filter((e) => e.event === 'position');
  const creatures = new Map();
  for (const e of seen) {
    for (const thing of e.things ?? []) {
      if (thing.kind !== 'creature') continue;
      const was = creatures.get(thing.id) ?? { def: thing.def, struck: false, dead: false };
      if (thing.h !== undefined && thing.h < 1) was.struck = true;
      if (thing.dead === true) was.dead = true;
      if (thing.def !== undefined) was.def = thing.def;
      creatures.set(thing.id, was);
    }
  }
  const killed = [...creatures.values()].filter((c) => c.dead);
  const lowest = vitals.reduce((low, v) => Math.min(low, Number(v.hp ?? Infinity)), Infinity);
  const after = await call(player, 'GET', '/v1/stash');
  const items = after.body.items ?? [];
  return {
    // What it stood in when it arrived, before it touched its pack (decision 0076).
    wornAtTheDoor: packs[0]?.worn ?? 0,
    worn: packs.reduce((most, p) => Math.max(most, p.worn ?? 0), 0),
    struck: [...creatures.values()].filter((c) => c.struck || c.dead).length,
    killed: killed.length,
    killedKinds: killed.map((c) => c.def ?? '?'),
    health: {
      max: Number(vitals.find((v) => v.max !== undefined)?.max ?? 0),
      lowest: Number.isFinite(lowest) ? lowest : null,
    },
    drank: seen.filter((e) => e.event === 'drinking').map((e) => e.kind || 'healing_draught'),
    arrows: {
      carried: packs.find((p) => p.arrows !== undefined)?.arrows ?? 0,
      left: packs.length > 0 ? (packs[packs.length - 1].arrows ?? 0) : 0,
      home: items
        .filter((item) => item.definition === 'arrows')
        .reduce((sum, item) => sum + Number(item.charges ?? item.chargesRemaining ?? 0), 0),
    },
    manaLowest: positions.reduce((low, p) => Math.min(low, Number(p.mana ?? Infinity)), Infinity),
    outcome: seen.find((e) => e.event === 'ended')?.outcome ?? 'none',
    kitHome: items.filter((item) => kit.some((piece) => piece.id === item.id)).length,
    kitGiven: kit.length,
    scriptErrors: child.lines.filter((line) => /SCRIPT ERROR/.test(line)).length,
    welcomed: seen.some((e) => e.event === 'welcome'),
  };
}

mkdirSync(OUT, { recursive: true });
const migrate = run(process.execPath, ['--import', 'tsx', 'src/migrate.ts'], { cwd: SERVICE, env });
if ((await migrate.done) !== 0) {
  console.log(migrate.lines.join('\n'));
  throw new Error('the migrations did not run: is the local database up?');
}
const service = run(process.execPath, ['--import', 'tsx', 'src/index.ts'], { cwd: SERVICE, env });
const probes = [];
const report = {};
try {
  const up = await until(
    async () => (await fetch(`${API}/health`).catch(() => null))?.status === 200,
    60,
  );
  if (!up) {
    console.log(service.lines.slice(-30).join('\n'));
    throw new Error('the service did not start');
  }

  // Each class made in a look, its kit found in the stash.
  const players = {};
  for (const [id, plan] of Object.entries(CLASSES)) {
    const player = await newPlayer(id.slice(0, 1).toUpperCase() + id.slice(1, 3));
    const made = await call(player, 'POST', '/v1/characters', { classId: id, look: plan.look });
    check(made.status === 200, `a ${id} is made in a look (${made.status})`);
    // The database keeps a look's keys in an order of its own, so each part is compared.
    const kept = made.body.character?.look ?? {};
    check(
      Object.entries(plan.look).every(([part, choice]) => kept[part] === choice),
      `the ${id}'s look is kept as chosen`,
    );
    const stash = await call(player, 'GET', '/v1/stash');
    const kit = (stash.body.items ?? []).filter((item) => item.kitOf !== undefined);
    check(kit.length > 0, `the ${id}'s kit is in the stash (${kit.length} pieces)`);
    players[id] = { player, plan, kit };
  }

  // Down they go, each carrying its kit, each in a party of its own.
  const seats = {};
  for (const [id, { player, kit }] of Object.entries(players)) {
    const carry = kit.map((item) => item.id);
    const seat = await call(player, 'POST', '/v1/play', { carry, safe_box: [] });
    check(seat.status === 200, `the ${id} goes down carrying its kit (${seat.status})`);
    seats[id] = seat.body;
  }
  const started = Date.now();
  for (const [id, { plan }] of Object.entries(players)) {
    const steps = [
      'wait:2',
      'torch:on',
      plan.wear,
      'wait:1.2',
      'warp:creature',
      'wait:1',
      `fight:${FIGHT_SECONDS}`,
      'warp:creature',
      'wait:1',
      `fight:${FIGHT_SECONDS}`,
      'warp:exit',
      'wait:1.5',
      'use:exit',
      'wait:5',
      'quit',
    ].join(',');
    const child = probe(seats[id], steps);
    child.classId = id;
    probes.push(child);
  }
  await Promise.all(probes.map((child) => Promise.race([child.done, wait(260_000)])));
  report.seconds = (Date.now() - started) / 1000;

  for (const child of probes) {
    const id = child.classId;
    const { player, plan, kit } = players[id];
    const r = await measure(id, child, player, plan, kit);
    report[id] = r;
    console.log(`--- ${id}`);
    check(r.welcomed, `the ${id} came in`);
    check(
      r.wornAtTheDoor >= plan.worn,
      `the ${id} arrived wearing its kit (${r.wornAtTheDoor} worn)`,
    );
    check(r.worn >= plan.worn, `the ${id} wore its kit from the pack (${r.worn} worn)`);
    check(r.struck > 0, `the ${id} struck what it fought (${r.struck} struck, ${r.killed} killed)`);
    if (id === 'ranger') {
      check(r.arrows.left < r.arrows.carried, `the Ranger loosed arrows (${r.arrows.carried} to ${r.arrows.left})`);
    }
    if (id === 'mystic') check(r.manaLowest < 100, `the Mystic spent mana (as low as ${r.manaLowest})`);
    check(r.scriptErrors === 0, `no script errors in the ${id}'s game (${r.scriptErrors})`);
    check(r.outcome === 'extracted' || r.outcome === 'died', `the ${id}'s run ended (${r.outcome})`);
    if (r.outcome === 'extracted') {
      check(r.kitHome >= plan.worn, `the ${id}'s kit came home (${r.kitHome} of ${r.kitGiven})`);
      if (id === 'ranger') {
        check(r.arrows.home === r.arrows.left, `the Ranger's arrows came home as counted (${r.arrows.home})`);
      }
    }
  }
} finally {
  for (const child of probes) child.kill();
  service.kill();
}

writeFileSync(join(OUT, 'playtest.json'), JSON.stringify(report, null, 2));
const rows = Object.entries(report)
  .filter(([id]) => id in CLASSES)
  .map(([id, r]) =>
    [
      id,
      r.worn,
      r.struck,
      `${r.killed} ${r.killedKinds.join(' ')}`,
      `${r.health.lowest ?? '-'} of ${r.health.max}`,
      r.drank.join(' ') || '-',
      id === 'ranger' ? `${r.arrows.carried} to ${r.arrows.left} (${r.arrows.home} home)` : '-',
      Number.isFinite(r.manaLowest) && id === 'mystic' ? r.manaLowest : '-',
      r.outcome,
      `${r.kitHome}/${r.kitGiven}`,
    ].join(' | '),
  )
  .map((row) => `| ${row} |`);
writeFileSync(
  join(OUT, 'playtest.md'),
  [
    '| class | worn | struck | killed | lowest health | drank | arrows | lowest mana | ended | kit home |',
    '|---|---|---|---|---|---|---|---|---|---|',
    ...rows,
    '',
    failures.length === 0 ? 'Every check passed.' : `Failed: ${failures.join('; ')}`,
  ].join('\n'),
);
// Instance servers the launcher started outlive the service on Windows; stop this run's.
try {
  execFileSync('powershell', [
    '-NoProfile',
    '-Command',
    "Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { $_.CommandLine -match 'instance_server.tscn.*--port=173[6-8]' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }",
  ]);
} catch {
  // Nothing left to stop.
}
console.log(
  failures.length === 0 ? '\nCLASS PLAYTEST PASS' : `\nCLASS PLAYTEST FAIL (${failures.length})`,
);
process.exit(failures.length === 0 ? 0 : 1);
