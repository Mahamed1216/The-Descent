// Runs an instance server and scripted players against it, and judges what each was told
// (decision 0053): node game/tools/instance_smoke.mjs
//
// The floor's lamps are put out, so the only light is what the players carry. Two players of one
// party come in together at its entrance with their torches lit and must see each other; both put their torches out and
// must lose each other; one then sprints with steering a modified client would send, and must
// move no faster than a sprint; and it asks to open the nearest door it was shown, which the
// server must answer. A third player with a forged ticket must not get in.
//
// Tickets are minted here as the service will mint them (milestone 11c): HMAC-SHA256 under a
// secret made fresh for the run and handed to the server in its environment.

import { spawn } from 'node:child_process';
import { createHmac, randomBytes } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const GODOT =
  process.env.GODOT ?? join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const PORT = 17000 + Math.floor(Math.random() * 2000);
const SECRET = randomBytes(32).toString('hex');
const INSTANCE = `smoke-${randomBytes(4).toString('hex')}`;
const SEED = Number(process.env.SMOKE_SEED ?? 4242);

// The fastest a delver may go: base speed times the sprint multiplier, in pixels a second.
const SPRINT_SPEED = 116 * 1.6;

function mint(fields, secret = SECRET) {
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    v: 1,
    acct: fields.account,
    name: fields.name,
    party: fields.party ?? '',
    inst: fields.instance ?? INSTANCE,
    iat: now,
    exp: now + 120,
  };
  const body = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const signature = createHmac('sha256', secret).update(body).digest('base64url');
  return `${body}.${signature}`;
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

function probe(name, steps, ticket) {
  return godot([
    'res://tools/instance_probe.tscn',
    '--',
    `--join=127.0.0.1:${PORT}`,
    `--ticket=${ticket}`,
    `--steps=${steps}`,
  ]);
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

const failures = [];
function check(ok, what) {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
  if (!ok) failures.push(what);
}

const server = godot(
  [
    'res://src/scenes/net/instance_server.tscn',
    '--',
    `--instance=${INSTANCE}`,
    `--seed=${SEED}`,
    `--port=${PORT}`,
    '--lights=off',
  ],
  { DESCENT_INSTANCE_SECRET: SECRET },
);

try {
  if (!(await waitFor(server, 'INSTANCE READY', 60))) {
    console.log(server.lines.join('\n'));
    throw new Error('the instance server did not start');
  }
  // Lit for three seconds and dark for four; then, lit again, one sprints with steering fifty
  // times too long while the other watches, asks for the nearest door by torchlight, and both stop.
  const a = probe(
    'a',
    'wait:3,torch:off,wait:4,torch:on,wait:0.5,steer:50:0:1.5:sprint,wait:1,door,wait:2,quit',
    mint({ account: 'acct-a', name: 'Ash', party: 'party-ab' }),
  );
  const b = probe(
    'b',
    'wait:3,torch:off,wait:4,torch:on,wait:6,quit',
    mint({ account: 'acct-b', name: 'Birch', party: 'party-ab' }),
  );
  const forged = probe('c', 'wait:2,quit', mint({ account: 'acct-c', name: 'Crow' }, 'x'.repeat(64)));
  // The game itself, headless, as a player would run it: it must come in, walk and leave cleanly.
  // It comes in once the others' dark is over, since its torch is lit until its steps begin and
  // its light would rightly show them to each other.
  await new Promise((done) => setTimeout(done, 9000));
  const game = godot([
    '--',
    `--join=127.0.0.1:${PORT}`,
    `--ticket=${mint({ account: 'acct-d', name: 'Dusk' })}`,
    '--steps=wait:2,torch:off,steer:-1:0:1,wait:1,door,wait:1,quit',
  ]);
  await Promise.all([a.done, b.done, forged.done, game.done]);

  const seenByA = events(a);
  const seenByB = events(b);
  for (const [who, seen, other] of [
    ['A', seenByA, 'Birch'],
    ['B', seenByB, 'Ash'],
  ]) {
    const welcome = seen.find((event) => event.event === 'welcome');
    check(welcome !== undefined, `${who} was let in and welcomed`);
    const allowed = ['peer', 'x', 'y', 'name', 'floor', 'biome', 'tile'];
    check(
      welcome !== undefined && welcome.facts.every((key) => allowed.includes(key)),
      `${who} was told nothing of the floor beyond which and how deep (${welcome?.facts})`,
    );
    const synced = seen.find((event) => event.event === 'synced');
    const darkFrom = (synced?.t ?? 0) + 3.8;
    const darkUntil = (synced?.t ?? 0) + 6.8;
    const metLit = seen.find(
      (event) =>
        event.event === 'appeared' &&
        event.t < darkFrom &&
        event.things.some((thing) => thing.kind === 'delver' && thing.name === other),
    );
    check(metLit !== undefined, `${who} saw ${other} while both carried a lit torch`);
    const otherId = metLit?.things.find((thing) => thing.name === other)?.id;
    const lost = seen.find(
      (event) => event.event === 'vanished' && event.ids.includes(otherId) && event.t < darkFrom + 1,
    );
    check(lost !== undefined, `${who} lost the other once both torches were out`);
    const leaked = seen.filter(
      (event) =>
        event.t > darkFrom &&
        event.t < darkUntil &&
        ['appeared', 'changed', 'moved'].includes(event.event) &&
        (event.things ?? event.ids.map((id) => ({ id }))).some((thing) => thing.id === otherId),
    );
    check(leaked.length === 0, `${who} was told nothing of the other in the dark (${leaked.length})`);
  }

  // The sprint, as the server told B where A was: whatever A's steering said, no faster than a
  // sprint. Measured between the server's own reports, network ticks apart.
  const firstMeeting = seenByB.find(
    (event) => event.event === 'appeared' && event.things.some((thing) => thing.name === 'Ash'),
  );
  const aId = firstMeeting?.things.find((thing) => thing.name === 'Ash')?.id;
  const reports = seenByB
    .filter((event) => event.event === 'moved')
    .flatMap((event) =>
      event.things
        .filter((thing) => thing.id === aId)
        .map((thing) => ({ ...thing, tick: event.tick })),
    );
  // Over windows of a second or more, with a step's worth to spare: the server winds a delver back
  // when its input arrives late and runs the ticks since again, so a report can lag its tick and
  // the next catch it up, without the delver ever going faster than a sprint over time. A delver
  // that really went faster, as the deliberate break to trust the steering did at 900 px/s, is
  // far past it.
  const SPARE_PX = 24;
  let worst = -Infinity;
  let moved = 0;
  for (let index = 1; index < reports.length; index += 1) {
    moved += Math.hypot(
      reports[index].x - reports[index - 1].x,
      reports[index].y - reports[index - 1].y,
    );
  }
  for (let from = 0; from < reports.length; from += 1) {
    const to = reports.findIndex(
      (report, index) => index > from && report.tick - reports[from].tick >= 30,
    );
    if (to === -1) break;
    const seconds = (reports[to].tick - reports[from].tick) / 30;
    const distance = Math.hypot(reports[to].x - reports[from].x, reports[to].y - reports[from].y);
    worst = Math.max(worst, distance - SPRINT_SPEED * seconds);
  }
  console.log(
    `     B saw A move ${moved.toFixed(0)} px, at most ${worst.toFixed(0)} px past a sprint`,
  );
  check(moved > 20, 'B watched A sprint');
  check(worst <= SPARE_PX, 'A, steering fifty times too long, went no faster than a sprint');

  const asked = seenByA.find((event) => event.event === 'asked_door');
  if (asked && asked.id !== -1) {
    const answered = seenByA.some(
      (event) =>
        event.t > asked.t &&
        (event.event === 'told' ||
          (event.event === 'changed' && event.things.some((thing) => thing.id === asked.id))),
    );
    check(answered, `the server answered A's door (${asked.distance.toFixed(0)} px away)`);
  } else {
    console.log('     A was shown no door, so asked for none');
  }

  const crow = events(forged);
  check(
    crow.some((event) => event.event === 'refused') && !crow.some((event) => event.event === 'welcome'),
    'a forged ticket was refused',
  );
  check(
    game.lines.some((line) => line.includes('in as Dusk')) && game.exitCode === 0,
    'the game itself came in, walked its steps and left cleanly',
  );
  check(server.exitCode === null, 'the instance server is still running');
  // The engine's own count of what was still held at exit is left out: the offline game prints
  // the same two lines on quitting from its menu.
  const errors = [server, a, b, forged, game].flatMap((child) =>
    child.lines.filter(
      (line) =>
        (line.includes('SCRIPT ERROR') || line.startsWith('ERROR:')) &&
        !line.includes('resources still in use at exit'),
    ),
  );
  check(errors.length === 0, `no script errors anywhere (${errors.length})`);
  if (errors.length > 0) console.log(errors.slice(0, 10).join('\n'));
  if (failures.length > 0 && process.env.SMOKE_VERBOSE) {
    const noisy = (line) => /ERROR|WARN|error|Instance|SCRIPT/.test(line);
    console.log('--- server\n' + server.lines.filter(noisy).slice(0, 60).join('\n'));
    console.log('--- A\n' + a.lines.filter(noisy).slice(0, 60).join('\n'));
  }
} finally {
  server.kill();
}

if (failures.length > 0) {
  console.log(`\nINSTANCE SMOKE FAIL: ${failures.length} check(s)`);
  process.exit(1);
}
console.log('\nINSTANCE SMOKE PASS');
