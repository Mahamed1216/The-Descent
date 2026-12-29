// Plays the whole way in, end to end (decision 0054): node game/tools/play_smoke.mjs
//
// Starts the service with its local launcher and a thirty second window, against the local
// PostgreSQL and Redis (`docker compose up -d` in services/game-api), and checks:
// - a player with no name is asked for one before anything else;
// - two players who press PLAY close together are seated in the same instance, at entrances far
//   apart, each in a party of their own;
// - a player whose connection drops gets the same instance back, and stands where they were held;
// - once its window has shut, the instance takes nobody new and the next player starts another;
// - the service follows each seat by what the instance server reports;
// - and from milestone 11d (decision 0055): a player carries packed gear in, opens a chest the
//   service rolls, picks up what it held and goes out through the gate, the stash holding it all
//   afterwards; a player who walks away loses what they carried to the floor, and an insured item
//   nobody took goes home when the instance ends;
// - and from milestone 11e (decision 0056): two players who make a party in the menu go down
//   together, into the same instance at the same entrance;
// - and from milestone 11f (decision 0057): there, what one says reaches the other with the
//   service's slurs hidden, and the other blocks and reports them, both kept by the service.

import { spawn, execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SERVICE = join(ROOT, 'services', 'game-api');
const GODOT =
  process.env.GODOT ?? join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const API_PORT = 18400 + Math.floor(Math.random() * 500);
const API = `http://127.0.0.1:${API_PORT}`;
const WINDOW_SECONDS = 30;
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
  // One hop is trusted, so each player here can come from an address of its own: the service lets
  // five devices an hour in from any one address.
  TRUST_PROXY: '1',
  INSTANCE_TICKET_SECRET: randomBytes(32).toString('hex'),
  INSTANCE_LAUNCHER: 'local',
  INSTANCE_PORTS: '17300-17349',
  INSTANCE_JOIN_WINDOW_SECONDS: String(WINDOW_SECONDS),
  INSTANCE_API_URL: API,
  INSTANCE_GODOT: GODOT,
  // A test player may be stood beside what it needs to reach (decision 0055); never on testnet.
  INSTANCE_TEST_HOOKS: '1',
  LOG_LEVEL: 'warn',
};

const failures = [];
function check(ok, what) {
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`);
  if (!ok) failures.push(what);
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
    '--path',
    join(ROOT, 'game'),
    'res://tools/instance_probe.tscn',
    '--',
    `--join=${seat.host}:${seat.port}`,
    `--ticket=${seat.ticket}`,
    `--steps=${steps}`,
  ]);
}

function events(child) {
  return child.lines
    .filter((line) => line.startsWith('PROBE '))
    .map((line) => JSON.parse(line.slice('PROBE '.length)));
}

const wait = (ms) => new Promise((done) => setTimeout(done, ms));

async function until(test, seconds, what) {
  const deadline = Date.now() + seconds * 1000;
  while (Date.now() < deadline) {
    if (await test()) return true;
    await wait(200);
  }
  console.log(`     gave up waiting for ${what}`);
  return false;
}

let address = Math.floor(Math.random() * 200);
async function register(name) {
  address += 1;
  const response = await fetch(`${API}/v1/auth/device`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-forwarded-for': `10.77.${address % 250}.9` },
    body: '{}',
  });
  if (response.status !== 201) throw new Error(`could not register: ${response.status}`);
  const player = await response.json();
  if (name !== null) {
    const named = await fetch(`${API}/v1/account/username`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        authorization: `Bearer ${player.access_token}`,
      },
      body: JSON.stringify({ username: name }),
    });
    if (named.status !== 200) throw new Error(`could not name ${name}: ${named.status}`);
    // Nobody goes down without a character (decision 0069): a Knight, its kit in the stash.
    const made = await fetch(`${API}/v1/characters`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        authorization: `Bearer ${player.access_token}`,
      },
      body: JSON.stringify({ classId: 'knight' }),
    });
    if (made.status !== 200) throw new Error(`could not make ${name} a character: ${made.status}`);
  }
  return player;
}

async function play(player) {
  const response = await fetch(`${API}/v1/play`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${player.access_token}` },
    body: '{}',
  });
  return { status: response.status, body: await response.json() };
}

function sql(query) {
  const out = execFileSync('docker', [
    'exec',
    'descent-postgres',
    'psql',
    '-U',
    'descent',
    '-d',
    'descent',
    '-tAc',
    query,
  ]);
  return out.toString().trim();
}

/** Puts an item of the game's in [player]'s stash at [x], on a row below the kit the character
 *  was given, and answers its id. */
function stashItem(player, x, definition = 'iron_sword') {
  return sql(
    `INSERT INTO items (account_id, definition, rarity, quality, condition, location, stash_x, stash_y, minted_from)
     VALUES ('${player.account_id}', '${definition}', 1, 0.5, 1.0, 'stash', ${x}, 6, 'smoke') RETURNING id`,
  )
    .split('\n')[0]
    .trim();
}

async function playCarrying(player, carry, safeBox = []) {
  const response = await fetch(`${API}/v1/play`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${player.access_token}` },
    body: JSON.stringify({ carry, safe_box: safeBox }),
  });
  return { status: response.status, body: await response.json() };
}

function seatState(accountId) {
  const out = execFileSync('docker', [
    'exec',
    'descent-postgres',
    'psql',
    '-U',
    'descent',
    '-d',
    'descent',
    '-tAc',
    `SELECT state FROM instance_seats WHERE account_id = '${accountId}' ORDER BY updated_at DESC LIMIT 1`,
  ]);
  return out.toString().trim();
}

/** Names nobody in the development database has: consonants without a K spell nothing listed. */
function fresh(prefix) {
  let name = prefix;
  for (let index = 0; index < 6; index += 1) name += 'bcdfghjlmnpqrstvwxz'[Math.floor(Math.random() * 19)];
  return name;
}

const migrate = run(process.execPath, ['--import', 'tsx', 'src/migrate.ts'], { cwd: SERVICE, env });
if ((await migrate.done) !== 0) {
  console.log(migrate.lines.join('\n'));
  throw new Error('the migrations did not run: is the local database up?');
}
const service = run(process.execPath, ['--import', 'tsx', 'src/index.ts'], { cwd: SERVICE, env });
const probes = [];
try {
  const up = await until(
    async () => (await fetch(`${API}/health`).catch(() => null))?.status === 200,
    60,
    'the service',
  );
  if (!up) {
    console.log(service.lines.slice(-30).join('\n'));
    throw new Error('the service did not start');
  }

  const nameless = await register(null);
  const refused = await play(nameless);
  check(refused.status === 409 && refused.body.error === 'needs_name', 'a player with no name is asked for one');

  const [ash, birch] = [await register(fresh('Ash')), await register(fresh('Birch'))];
  const [ashSeat, birchSeat] = await Promise.all([play(ash), play(birch)]);
  check(ashSeat.status === 200 && birchSeat.status === 200, 'two players are seated');
  check(ashSeat.body.instance_id === birchSeat.body.instance_id, 'pressing PLAY together, they share an instance');
  const started = Date.now();

  // A walks off before dropping, so where they are held is not where they came in.
  const a = probe(ashSeat.body, 'wait:1,steer:1:0.4:1.2,wait:60,quit');
  const b = probe(birchSeat.body, 'wait:20,leave');
  probes.push(a, b);
  const welcomed = await until(
    () => events(a).some((e) => e.event === 'welcome') && events(b).some((e) => e.event === 'synced'),
    40,
    'both to come in',
  );
  check(welcomed, 'both came in with their tickets');
  const where = (child) => {
    const first = events(child).find((e) => e.event === 'position');
    return first ? { x: first.x, y: first.y } : null;
  };
  await until(() => where(a) !== null && where(b) !== null, 10, 'their positions');
  const [atA, atB] = [where(a), where(b)];
  const apart = atA && atB ? Math.hypot(atA.x - atB.x, atA.y - atB.y) : 0;
  console.log(`     they came in ${apart.toFixed(0)} px apart`);
  check(apart > 700, 'each party came in at an entrance of its own, far apart');

  // A's connection drops once they have walked and stood still: the process simply stops, as a
  // crash or a pulled cable would.
  await until(() => events(a).some((e) => e.event === 'step' && e.step.startsWith('wait:60')), 30, 'the walk');
  await wait(1500);
  const heldAt = events(a).filter((e) => e.event === 'position').pop();
  const walked = heldAt && atA ? Math.hypot(heldAt.x - atA.x, heldAt.y - atA.y) : 0;
  check(walked > 40, `A walked off before dropping (${walked.toFixed(0)} px)`);
  a.kill();
  await a.done;
  await until(() => seatState(ash.account_id) === 'dropped', 10, 'the drop to be reported');
  check(seatState(ash.account_id) === 'dropped', 'the service heard the drop from the instance');
  const back = await play(ash);
  check(
    back.status === 200 && back.body.instance_id === ashSeat.body.instance_id && back.body.rejoining === true,
    'the dropped player gets the same instance back',
  );
  const a2 = probe(back.body, 'wait:4,leave');
  probes.push(a2);
  await until(() => events(a2).some((e) => e.event === 'position'), 30, 'the return');
  const returned = events(a2).find((e) => e.event === 'position');
  const drift =
    returned && heldAt ? Math.hypot(returned.x - heldAt.x, returned.y - heldAt.y) : Infinity;
  check(drift < 4, `they stand again where they were held (${drift.toFixed(1)} px off)`);
  await until(() => seatState(ash.account_id) === 'in', 10, 'the return to be reported');
  check(seatState(ash.account_id) === 'in', 'the service heard them come back');
  await a2.done;
  await until(() => seatState(ash.account_id) === 'gone', 10, 'the leaving to be reported');
  check(seatState(ash.account_id) === 'gone', 'leaving on purpose lets the seat go at once');

  // Once the window has shut, nobody new comes in.
  const left = WINDOW_SECONDS * 1000 - (Date.now() - started) + 2000;
  if (left > 0) await wait(left);
  const cedar = await register(fresh('Cedar'));
  const late = await play(cedar);
  check(
    late.status === 200 && late.body.instance_id !== ashSeat.body.instance_id,
    'after the window, the next player starts another instance',
  );
  const c = probe(late.body, 'wait:3,leave');
  probes.push(c);
  await c.done;
  check(events(c).some((e) => e.event === 'welcome'), 'and comes in to it');

  // Fern goes down carrying a sword from the stash, opens the nearest chest, takes what it held
  // and walks out through the gate: the service rolled the chest and keeps everything.
  const fern = await register(fresh('Fern'));
  const sword = stashItem(fern, 0);
  const fernSeat = await playCarrying(fern, [sword]);
  check(fernSeat.status === 200, `Fern goes down carrying a sword (${fernSeat.status})`);
  check(sql(`SELECT location FROM items WHERE id = '${sword}'`) === 'run', 'the sword left the stash for the run');
  const f = probe(
    fernSeat.body,
    'wait:1,warp:container,wait:1.5,use:container,wait:2,use:item,wait:2,use:item,wait:2,warp:exit,wait:1.5,use:exit,wait:4,quit',
  );
  probes.push(f);
  await f.done;
  const fernSaw = events(f);
  check(
    fernSaw.some((e) => e.event === 'pack' && e.items >= 2),
    'the instance server knew what Fern brought, with the draught every run is issued',
  );
  const opened = Number(sql(`SELECT count(*) FROM instance_claims WHERE account_id = '${fern.account_id}'`));
  check(opened >= 1, `the chest Fern opened was claimed from the service (${opened})`);
  const fernEnd = fernSaw.find((e) => e.event === 'ended');
  check(fernEnd?.outcome === 'extracted', `Fern went out through the gate (${fernEnd?.outcome})`);
  await until(
    () => sql(`SELECT state FROM runs WHERE account_id = '${fern.account_id}' ORDER BY started_at DESC LIMIT 1`) === 'extracted',
    15,
    "Fern's run to be settled",
  );
  check(sql(`SELECT location FROM items WHERE id = '${sword}'`) === 'stash', 'the sword came home');
  const picked = fernSaw.filter((e) => e.event === 'pack').map((e) => e.items);
  const home = Number(sql(`SELECT count(*) FROM items WHERE account_id = '${fern.account_id}' AND location = 'stash'`));
  console.log(`     Fern carried ${picked.join(' then ')} things; ${home} are in the stash now`);
  check(home >= 1 + Math.max(0, Math.max(...picked) - 2), 'everything Fern picked up and carried out is in the stash');

  // Gale goes down with an insured ring and walks away at once: a death. The ring lies where
  // Gale stood until the instance ends, and nobody having taken it, it goes home under its cover.
  const gale = await register(fresh('Gale'));
  const ring = stashItem(gale, 0);
  sql(`INSERT INTO insurance_policies (account_id, item_id, premium) VALUES ('${gale.account_id}', '${ring}', 0)`);
  const galeSeat = await playCarrying(gale, [ring]);
  check(galeSeat.status === 200, 'Gale goes down carrying an insured ring');
  const g = probe(galeSeat.body, 'wait:2,leave');
  probes.push(g);
  await g.done;
  await until(() => sql(`SELECT location FROM items WHERE id = '${ring}'`) === 'floor', 15, 'the ring to fall');
  check(sql(`SELECT location FROM items WHERE id = '${ring}'`) === 'floor', 'walking away left the ring where Gale stood');
  check(
    sql(`SELECT cause FROM instance_kills WHERE victim = '${gale.account_id}'`) === 'abandoned',
    'the service recorded the run as walked away from',
  );
  await until(
    () => sql(`SELECT status FROM instances WHERE id = '${galeSeat.body.instance_id}'`) === 'ended',
    WINDOW_SECONDS + 30,
    'the instance to end',
  );
  check(sql(`SELECT location FROM items WHERE id = '${ring}'`) === 'stash', 'nobody took the ring, so it went home under its cover');

  // Hale invites Iris by name in the menu; Iris accepts; both press PLAY, apart.
  const [hale, iris] = [await register(fresh('Hale')), await register(fresh('Iris'))];
  const asked = await fetch(`${API}/v1/party/invites`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${hale.access_token}` },
    body: JSON.stringify({ username: sql(`SELECT username FROM accounts WHERE id = '${iris.account_id}'`) }),
  });
  check(asked.status === 201, `Hale invites Iris by name (${asked.status})`);
  const { invitation } = await asked.json();
  const joined = await fetch(`${API}/v1/party/invites/${invitation}/accept`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: `Bearer ${iris.access_token}` },
    body: '{}',
  });
  check(joined.status === 200, 'Iris accepts, and they are a party');
  const haleSeat = await play(hale);
  await wait(1500);
  const irisSeat = await play(iris);
  check(
    haleSeat.status === 200 && irisSeat.status === 200 && haleSeat.body.instance_id === irisSeat.body.instance_id,
    'the party goes down together, into one instance',
  );
  // A word the service hides from everybody, read from its list rather than written here.
  const slur = JSON.parse(readFileSync(join(SERVICE, 'content', 'names.json'), 'utf8')).offensive[0];
  const h = probe(haleSeat.body, `wait:3,say:${slur},wait:1.5,say:are_you_there,wait:5,leave`);
  const i = probe(irisSeat.body, 'wait:7,report,wait:1,block,wait:2,leave');
  probes.push(h, i);
  await until(() => events(h).some((e) => e.event === 'position') && events(i).some((e) => e.event === 'position'), 40, 'the party to come in');
  const at = (child) => events(child).find((e) => e.event === 'position');
  const [hp, ip] = [at(h), at(i)];
  const gap = hp && ip ? Math.hypot(hp.x - ip.x, hp.y - ip.y) : Infinity;
  console.log(`     the party came in ${gap.toFixed(0)} px apart`);
  check(gap < 200, 'at the same entrance');
  await Promise.all([h.done, i.done]);
  const irisHeard = events(i).filter((e) => e.event === 'heard');
  check(
    irisHeard.some((e) => e.text === '*'.repeat(slur.length)) &&
      !irisHeard.some((e) => e.text.includes(slur)),
    "Hale's slur reached Iris as stars, the words to hide asked of the service",
  );
  check(
    irisHeard.some((e) => e.text === 'are you there' && e.name !== undefined),
    'and the rest as said, named, since they stood in the same light',
  );
  check(
    events(i).some((e) => e.event === 'words' && e.strong > 0),
    'Iris was given the milder words to hide, from the service',
  );
  check(
    sql(`SELECT count(*) FROM account_blocks WHERE blocker = '${iris.account_id}' AND blocked = '${hale.account_id}'`) === '1',
    'Iris blocked Hale in the dark, and the service keeps it',
  );
  const report = sql(
    `SELECT jsonb_array_length(lines) || ' ' || (lines::text LIKE '%are you there%')
       FROM chat_reports WHERE reporter = '${iris.account_id}' AND reported = '${hale.account_id}'`,
  );
  check(report === '2 true', `Iris's report keeps the two lines Hale said to her (${report})`);

  const errors = probes.flatMap((child) => child.lines.filter((line) => line.includes('SCRIPT ERROR')));
  check(errors.length === 0, `no script errors in any player (${errors.length})`);
  if (errors.length > 0) console.log(errors.slice(0, 10).join('\n'));
} finally {
  for (const child of probes) child.kill();
  service.kill();
  // The service cannot stop its instance servers when it is killed outright, as it is here: they
  // end themselves once empty after their window, and anything left is stopped now.
  try {
    execFileSync('powershell.exe', [
      '-NoProfile',
      '-Command',
      "Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { $_.CommandLine -like '*instance_server.tscn*--port=173*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }",
    ]);
  } catch {
    // Nothing left to stop.
  }
}

if (failures.length > 0) {
  console.log(`\nPLAY SMOKE FAIL: ${failures.length} check(s)`);
  process.exit(1);
}
console.log('\nPLAY SMOKE PASS');
