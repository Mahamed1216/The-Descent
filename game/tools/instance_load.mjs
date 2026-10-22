// Puts eighteen players in one instance and keeps them busy (decision 0059, milestone 11h):
// node game/tools/instance_load.mjs
//
// Six parties of three come in at the six entrances, lit, and walk wide squares for a minute.
// Twelve are the server's own bots (LOAD_BOTS), which it simulates and looks for exactly as for
// players but tells nothing; six are real players, games connected over the network, some speaking
// aloud and some talking. Eighteen game processes on one machine would measure the machine: here
// the server has half the cores to itself, as it would on a machine of its own. LOAD_BOTS=0 makes
// all eighteen real, for a machine with cores enough.
//
// A third of the way in, one real player floods the server with requests and must be let go
// without the rest noticing. Halfway, two lose their connections at once, their games killed
// outright, and come back on fresh tickets before the server could have noticed the old
// connections were dead: each must take their place again where they stood.
//
// The instance server says how hard it works every ten seconds, and the run is judged by that, and
// by what each player was told:
// - the tick rate holds at thirty a second, and a pass through a tick loop fits inside a tick on
//   average;
// - everybody but the flooder stays in, and is told how what they see moves ten times a second or
//   more;
// - the flooder is let go, and those who came back stand where they were held;
// - nothing anywhere hits a script error.
// Headroom is reported beside these, as a target rather than a test: a pass well inside a tick,
// and almost none over one.
//
// Tickets are minted here as the service mints them, under a secret made fresh for the run.

import { execFileSync, spawn } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { availableParallelism, constants, setPriority, tmpdir } from 'node:os';
import { createHmac, randomBytes } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const GODOT =
  process.env.GODOT ?? join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const PORT = 19000 + Math.floor(Math.random() * 500);
const SECRET = randomBytes(32).toString('hex');
const INSTANCE = `load-${randomBytes(4).toString('hex')}`;
const SEED = Number(process.env.LOAD_SEED ?? 4242);
const SECONDS = Number(process.env.LOAD_SECONDS ?? 60);
const BOTS = Math.min(15, Math.max(0, Math.floor(Number(process.env.LOAD_BOTS ?? 12) / 3) * 3));
const NAMES = [
  'Aldo', 'Bree', 'Cass', 'Dane', 'Esme', 'Finn', 'Gwen', 'Hugo', 'Isla',
  'Jude', 'Kara', 'Lior', 'Mabel', 'Niko', 'Opal', 'Pike', 'Quin', 'Rue',
].slice(0, 18 - BOTS);
// Who loses their connection halfway, and who floods.
const DROPPED = NAMES.slice(0, Math.min(6, Math.max(1, Math.floor(NAMES.length / 3))));
const FLOODER = NAMES.at(-1);

function mint(account, name, party) {
  const now = Math.floor(Date.now() / 1000);
  const payload = { v: 1, acct: account, name, party, inst: INSTANCE, iat: now, exp: now + 300 };
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  return `${body}.${createHmac('sha256', SECRET).update(body).digest('base64url')}`;
}

function godot(args, env = {}) {
  const child = spawn(GODOT, ['--headless', '--path', join(ROOT, 'game'), ...args], {
    env: { ...process.env, ...env },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  child.lines = [];
  let carry = '';
  child.stdout.on('data', (chunk) => {
    carry += chunk.toString();
    const lines = carry.split(/\r?\n/);
    carry = lines.pop();
    child.lines.push(...lines);
  });
  child.stderr.on('data', (chunk) => child.lines.push(...chunk.toString().split(/\r?\n/)));
  child.done = new Promise((resolve) => child.on('exit', (code) => resolve(code)));
  return child;
}

function probe(name, steps) {
  const index = NAMES.indexOf(name);
  // A soak's hour of walking is too long for a command line on Windows: given in a file instead.
  let given = `--steps=${steps}`;
  if (steps.length > 4000) {
    const file = join(tmpdir(), `${INSTANCE}-${name}-${randomBytes(3).toString('hex')}.steps`);
    writeFileSync(file, steps);
    given = `--steps-file=${file}`;
  }
  // A player's game draws as fast as their screen, not as fast as it can: left uncapped, eighteen
  // headless players here would spin every core.
  const child = godot([
    '--max-fps',
    '30',
    'res://tools/instance_probe.tscn',
    '--',
    `--join=127.0.0.1:${PORT}`,
    `--ticket=${mint(`acct-load-${index}`, name, `party-${Math.floor(index / 3)}`)}`,
    given,
    // A probe stops itself after two minutes unless told otherwise: long enough here for the
    // longest steps, which wait out half the run past its middle.
    `--limit=${Math.ceil(SECONDS * 2 + 120)}`,
  ]);
  // Players' machines are elsewhere: here they yield to the server, so what it measures is its own
  // work, not eighteen others' for the same cores.
  setPriority(child.pid, constants.priority.PRIORITY_BELOW_NORMAL);
  return child;
}

function events(child) {
  return child.lines
    .filter((line) => line.startsWith('PROBE '))
    .map((line) => JSON.parse(line.slice('PROBE '.length)));
}

async function waitFor(child, text, seconds) {
  const until = Date.now() + seconds * 1000;
  while (Date.now() < until) {
    if (child.lines.some((line) => line.includes(text))) return true;
    if (child.exitCode !== null) return false;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  return false;
}

const wait = (ms) => new Promise((done) => setTimeout(done, ms));

// The server has half the cores to itself, as it would on a machine of its own, and the players
// share the other half: measured on cores the players also use, the server's work would be theirs
// as much as its own. Windows only; elsewhere everything shares every core.
const CORES = availableParallelism();
const SERVER_CORES = (1 << Math.floor(CORES / 2)) - 1;
const PLAYER_CORES = ((1 << CORES) - 1) & ~SERVER_CORES;
function pin(children, mask) {
  if (process.platform !== 'win32') return;
  const ids = children.map((child) => child.pid).filter(Boolean).join(',');
  if (ids === '') return;
  try {
    execFileSync('powershell.exe', [
      '-NoProfile',
      '-Command',
      `Get-Process -Id ${ids} -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessorAffinity = ${mask} }`,
    ]);
  } catch {
    // A process already gone keeps nothing to pin.
  }
}
const failures = [];
function check(ok, what) {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
  if (!ok) failures.push(what);
}

/** Walking wide squares for [seconds], with something said or spoken along the way. */
function walking(seconds, index, offset = 0) {
  const legs = [];
  const square = ['steer:1:0:1.5', 'steer:0:1:1.5', 'steer:-1:0:1.5', 'steer:0:-1:1.5'];
  for (let leg = 0; leg < Math.floor(seconds / 1.5); leg += 1) {
    legs.push(square[(leg + offset) % 4]);
    if (leg === 6 && index % 3 === 0) legs.push('voice:2');
    if (leg === 9 && index % 3 === 1) legs.push('say:over_here');
  }
  return legs.join(',');
}

const server = godot(
  [
    'res://src/scenes/net/instance_server.tscn',
    '--',
    `--instance=${INSTANCE}`,
    `--seed=${SEED}`,
    `--port=${PORT}`,
    ...(BOTS > 0 ? ['--test-hooks', `--bots=${BOTS}`] : []),
  ],
  { DESCENT_INSTANCE_SECRET: SECRET },
);
setPriority(server.pid, constants.priority.PRIORITY_HIGH);
pin([server], SERVER_CORES);

const probes = new Map();
const replacements = new Map();
try {
  if (!(await waitFor(server, 'INSTANCE READY', 60))) {
    console.log(server.lines.join('\n'));
    throw new Error('the instance server did not start');
  }
  for (const [index, name] of NAMES.entries()) {
    const steps =
      name === FLOODER
        ? `wait:${SECONDS / 3},spam:2000,wait:${SECONDS},quit`
        : DROPPED.includes(name)
          ? // Stood beside the stairs, far from any entrance, and still, when their game dies: where they
            // come back is then where they were held, and nowhere a newcomer would stand.
            `${walking(SECONDS / 2 - 8, index, index)},warp:stairs,wait:${SECONDS},quit`
          : `${walking(SECONDS, index, index)},quit`;
    probes.set(name, probe(name, steps));
    // A party's members come in together; the next party a moment later.
    if (index % 3 === 2) await wait(600);
  }
  pin([...probes.values()], PLAYER_CORES);
  // Halfway, six games die at once, and start again at once.
  await wait((SECONDS / 2) * 1000);
  const lastSeen = new Map();
  const cameIn = new Map();
  for (const name of DROPPED) {
    const old = probes.get(name);
    lastSeen.set(name, events(old).filter((e) => e.event === 'position').at(-1));
    cameIn.set(name, events(old).find((e) => e.event === 'position'));
    old.kill();
  }
  await wait(500);
  for (const name of DROPPED) {
    replacements.set(name, probe(name, `${walking(SECONDS / 3, NAMES.indexOf(name))},quit`));
  }
  pin([...replacements.values()], PLAYER_CORES);
  await Promise.all([...probes.entries()].filter(([name]) => !DROPPED.includes(name)).map(([, child]) => child.done));
  await Promise.all([...replacements.values()].map((child) => child.done));
  // One more load line, from the quiet after.
  await wait(11_000);

  const loads = server.lines
    .filter((line) => line.startsWith('INSTANCE LOAD'))
    .map((line) =>
      Object.fromEntries(
        line
          .slice('INSTANCE LOAD '.length)
          .split(' ')
          .map((pair) => pair.split('='))
          .map(([key, value]) => [key, Number(value)]),
      ),
    );
  const busy = loads.filter((load) => load.connected + (load.bots ?? 0) >= 16);
  const columns = ['players', 'connected', 'bots', 'ticks', 'passes', 'pass_ms_mean', 'pass_ms_worst', 'slow', 'fps',
    'refresh_ms', 'gather_ms', 'looks_ms', 'tell_ms', 'physics_ms', 'process_ms', 'rollback_ms', 'rollback_ticks',
    'memory_mb', 'nodes'];
  console.log('     ' + columns.map((name) => name.replace('_ms', '').padStart(8)).join(''));
  for (const load of loads) {
    console.log('     ' + columns.map((name) => String(Number(load[name] ?? 0).toFixed(name.endsWith('_ms') ? 1 : 0)).padStart(8)).join(''));
  }
  check(busy.length >= 3, `the server said how hard it worked with sixteen or more in (${busy.length} times)`);
  const tickRate = busy.reduce((sum, load) => sum + load.ticks / load.seconds, 0) / Math.max(1, busy.length);
  check(tickRate >= 28.5, `the tick rate held at thirty a second (${tickRate.toFixed(1)})`);
  const mean = busy.reduce((sum, load) => sum + load.pass_ms_mean, 0) / Math.max(1, busy.length);
  check(mean < 33.3, `a pass fit inside a tick on average (${mean.toFixed(2)} ms of 33.3)`);
  const slow = busy.reduce((sum, load) => sum + load.slow, 0);
  const passes = busy.reduce((sum, load) => sum + load.passes, 0);
  const headroom = mean < 33.3 / 2 && slow <= passes * 0.02;
  console.log(
    `${headroom ? 'met ' : 'not '} headroom, the target: a pass well inside a tick (${mean.toFixed(1)} ms of 16.7) and almost none over (${slow} of ${passes}, of at most ${Math.floor(passes * 0.02)})`,
  );
  // A soak, ten minutes or more (LOAD_SECONDS): what the server holds must settle, not keep
  // growing. Measured from a fifth of the way in, once everybody is in and the floor is known,
  // to the last busy line.
  if (SECONDS >= 600 && busy.length >= 10) {
    const settled = busy[Math.floor(busy.length / 5)];
    const last = busy.at(-1);
    const memoryGrowth = (last.memory_mb - settled.memory_mb) / Math.max(1, settled.memory_mb);
    const nodeGrowth = (last.nodes - settled.nodes) / Math.max(1, settled.nodes);
    check(
      memoryGrowth < 0.25,
      `over ${Math.round(SECONDS / 60)} minutes, memory settled (${settled.memory_mb} MB, then ${last.memory_mb} MB)`,
    );
    check(nodeGrowth < 0.1, `and the nodes held did not pile up (${settled.nodes}, then ${last.nodes})`);
  }

  const stayers = NAMES.filter((name) => name !== FLOODER && !DROPPED.includes(name));
  const finished = (child) => events(child).find((e) => e.event === 'finished')?.how;
  check(
    stayers.every((name) => finished(probes.get(name)) === 'done'),
    `everybody else stayed in to the end (${stayers.filter((name) => finished(probes.get(name)) !== 'done').join(', ') || 'all did'})`,
  );
  const rates = stayers.map((name) => {
    const moved = events(probes.get(name)).filter((e) => e.event === 'moved');
    const span = (moved.at(-1)?.t ?? 0) - (moved[0]?.t ?? 0);
    return moved.length / Math.max(1, span);
  });
  const slowest = Math.min(...rates);
  check(slowest >= 10, `each was told how what they saw moved at ten times a second or more (slowest ${slowest.toFixed(1)})`);
  check(
    finished(probes.get(FLOODER)) === 'lost' &&
      server.lines.some((line) => line.includes(`${FLOODER} flooded the server, and was let go`)),
    `${FLOODER}, flooding, was let go`,
  );
  for (const name of DROPPED) {
    const back = replacements.get(name);
    const before = lastSeen.get(name);
    const after = events(back).find((e) => e.event === 'position');
    const gap = before && after ? Math.hypot(after.x - before.x, after.y - before.y) : Infinity;
    const start = cameIn.get(name);
    const fromStart = start && after ? Math.hypot(after.x - start.x, after.y - start.y) : 0;
    // Held players can be struck, and a blow moves them: near where they were, and nowhere near
    // where they first came in, which is where somebody new would stand.
    check(
      events(back).some((e) => e.event === 'welcome') && gap < 64 && fromStart > 100,
      `${name}, back on a fresh ticket at once, stood where they were held (${gap.toFixed(0)} px off, ${fromStart.toFixed(0)} from where they came in)`,
    );
  }
  check(
    server.lines.filter((line) => line.includes('is back on a new connection')).length +
      server.lines.filter((line) => line.includes('came back')).length >=
      DROPPED.length,
    'the server took each back, the old connection let go',
  );
  const everyone = [server, ...probes.values(), ...replacements.values()];
  // What a connection let go had already sent, in the same batch as its cut, arrives for a peer
  // the engine no longer knows, and it says so each time: the flooder's, and the dead connections
  // taken over. Counted apart, and bounded.
  const cutNoise = (line) => line.includes('!connected_peers.has(sender)');
  const errors = everyone.flatMap((child) =>
    child.lines.filter(
      (line) =>
        (line.includes('SCRIPT ERROR') || line.startsWith('ERROR:')) &&
        !line.includes('resources still in use at exit') &&
        !cutNoise(line),
    ),
  );
  const noise = server.lines.filter(cutNoise).length;
  check(noise <= 500, `what connections let go still sent was dropped soon after (${noise} pieces)`);
  check(errors.length === 0, `no script errors anywhere (${errors.length})`);
  if (errors.length > 0) console.log(errors.slice(0, 12).join('\n'));
  if (process.env.LOAD_DUMP) console.log(server.lines.join('\n'));
} finally {
  server.kill();
  for (const child of [...probes.values(), ...replacements.values()]) child.kill();
}

if (failures.length > 0) {
  console.log(`\nINSTANCE LOAD FAIL: ${failures.length} check(s)`);
  process.exit(1);
}
console.log('\nINSTANCE LOAD PASS');
