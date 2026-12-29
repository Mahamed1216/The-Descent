// Films the game online from choosing a class to the first fight (Phase 13 playtest pass):
//   node game/tools/film/record_walkthrough.mjs [out dir]
//
// The service runs with its local launcher against the local PostgreSQL and Redis
// (`docker compose up -d` in services/game-api), as play_smoke.mjs runs it, and the real game
// signs in to it as a new player. walkthrough.tscn stands in for that player's hands (see
// walkthrough.gd): a Knight chosen, dressed and made, two friends called into a party, the kit
// packed, and down. The friends are made here: a Ranger and a Mystic with looks of their own, who
// accept the invitations, go down carrying their kits while the player packs, and are played by
// the instance probe: they put their kits on and wait at the entrance; when the player says
// "Together" to the party they follow, and when the player says "Stay close" they close in and
// fight beside them. The server's test hooks stand the three beside a creature
// during a cut to black; they never run on a public server.
//
// The screen is filmed with ffmpeg (a game playing over a network runs in real time, which the
// movie maker cannot film), and cut by the marks the game prints into three parts: the camp and
// the party, the arrival, and the fight. The game's own music goes under it, all CC0. Writes
// walkthrough_raw.mp4, walkthrough.mp4 (1080p) and walkthrough_720p.mp4 into the out dir.

import { spawn, execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync, rmSync, existsSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const SERVICE = join(ROOT, 'services', 'game-api');
const GODOT = join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const FFMPEG = join(ROOT, 'tools', 'ffmpeg', 'ffmpeg-9.0.2-essentials_build', 'bin', 'ffmpeg.exe');
const MUSIC = join(ROOT, 'game', 'assets', 'audio');
const OUT = process.argv[2] ?? join(ROOT, 'trailer', 'walkthrough');
const API_PORT = 19400 + Math.floor(Math.random() * 300);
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
  INSTANCE_PORTS: '17400-17419',
  INSTANCE_JOIN_WINDOW_SECONDS: '180',
  INSTANCE_API_URL: API,
  INSTANCE_GODOT: GODOT,
  INSTANCE_TEST_HOOKS: '1',
  LOG_LEVEL: 'warn',
};

/** The three of them: names tried in turn until one is free, each class and look. */
const LEADER = { names: ['Corvin', 'Edric', 'Tamsin', 'Bram', 'Hale', 'Ansel'], classId: 'knight' };
const FRIENDS = [
  {
    names: ['Ivy', 'Fennel', 'Linden', 'Talia', 'Rowan', 'Briar'],
    classId: 'ranger',
    look: { cloth: 2, leather: 1, metal: 3, skin: 3 },
  },
  {
    names: ['Mira', 'Selene', 'Isolde', 'Vesper', 'Ione', 'Neve'],
    classId: 'mystic',
    look: { cloth: 7, leather: 2, metal: 0, skin: 1 },
  },
];

function run(command, args, options = {}, echo = null) {
  const child = spawn(command, args, { stdio: ['pipe', 'pipe', 'pipe'], ...options });
  child.lines = [];
  child.times = [];
  const take = (chunk) => {
    for (const line of chunk.toString().split(/\r?\n/)) {
      child.lines.push(line);
      child.times.push(Date.now());
      if (echo !== null && echo.test(line)) console.log(line);
    }
  };
  child.stdout.on('data', take);
  child.stderr.on('data', take);
  child.done = new Promise((done) => child.on('exit', done));
  return child;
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

function sql(query) {
  return execFileSync('docker', ['exec', 'descent-postgres', 'psql', '-U', 'descent', '-d', 'descent', '-tAc', query])
    .toString()
    .trim();
}

/** The first of [names] nobody in the development database has. */
function freeName(names) {
  for (const name of names) {
    if (sql(`SELECT count(*) FROM accounts WHERE lower(username) = lower('${name}')`) === '0') return name;
  }
  return `${names[0]}${Math.floor(Math.random() * 90 + 10)}`;
}

let address = Math.floor(Math.random() * 200);
async function call(player, method, path, body) {
  const response = await fetch(`${API}${path}`, {
    method,
    headers: {
      // A body only when there is one: the service refuses an empty one sent as JSON.
      ...(body === undefined ? {} : { 'content-type': 'application/json' }),
      ...(player === null
        ? { 'x-forwarded-for': `10.91.${address % 250}.5` }
        : { authorization: `Bearer ${player.access_token}` }),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  return { status: response.status, body: text === '' ? {} : JSON.parse(text) };
}

/** A mark the game printed, as the wall-clock time it arrived, or null. */
function markAt(child, what) {
  const index = child.lines.findIndex((line) => /^FILM [\d.]+ /.test(line) && line.includes(` ${what}`));
  return index < 0 ? null : child.times[index];
}

mkdirSync(OUT, { recursive: true });
const RAW = join(OUT, 'walkthrough_raw.mp4');

// The game's settings for the film, kept apart from a player's: no hints, drawn at its best across
// the whole screen, no voice; and a fresh install's sign-in and profile.
const testSaves = join(process.env.APPDATA ?? '', 'Godot', 'app_userdata', 'The Descent', 'test_saves');
mkdirSync(testSaves, { recursive: true });
const settingsPath = join(testSaves, 'settings.json');
writeFileSync(
  settingsPath,
  JSON.stringify({ hints_enabled: false, quality: 2, view_3d: true, voice_enabled: false, window_mode: 1 }),
);
const sessionPath = join(testSaves, 'session.cfg');
for (const stale of ['session.cfg', 'profile.save.json']) rmSync(join(testSaves, stale), { force: true });

const migrate = run(process.execPath, ['--import', 'tsx', 'src/migrate.ts'], { cwd: SERVICE, env });
if ((await migrate.done) !== 0) throw new Error('the migrations did not run: is the local database up?');
const service = run(process.execPath, ['--import', 'tsx', 'src/index.ts'], { cwd: SERVICE, env });
const children = [];
let film = null;
try {
  if (!(await until(async () => (await fetch(`${API}/health`).catch(() => null))?.status === 200, 60))) {
    throw new Error('the service did not start');
  }
  const leader = freeName(LEADER.names);
  // The player's own install is registered here, from an address of its own, and handed to the
  // game as the session it keeps: the service lets one address register only five devices an hour,
  // and a sixth take would have played offline.
  address += 1;
  const own = (await call(null, 'POST', '/v1/auth/device', {})).body;
  if (typeof own.refresh_token !== 'string') throw new Error('could not register the player');
  writeFileSync(sessionPath, `[session]\n\nrefresh_token="${own.refresh_token}"\n`);
  const friends = [];
  for (const plan of FRIENDS) {
    address += 1;
    const player = (await call(null, 'POST', '/v1/auth/device', {})).body;
    player.name = freeName(plan.names);
    const named = await call(player, 'POST', '/v1/account/username', { username: player.name });
    if (named.status !== 200) throw new Error(`could not name ${player.name}: ${named.status}`);
    const made = await call(player, 'POST', '/v1/characters', { classId: plan.classId, look: plan.look });
    if (made.status !== 200) throw new Error(`could not make ${player.name} a ${plan.classId}`);
    const stash = await call(player, 'GET', '/v1/stash');
    player.kit = (stash.body.items ?? []).filter((item) => item.kitOf !== undefined).map((item) => item.id);
    friends.push(player);
  }
  console.log(`the party: ${leader} (knight), ${friends.map((f) => f.name).join(', ')}`);

  const game = run(
    GODOT,
    [
      '--path', join(ROOT, 'game'),
      '--resolution', '1920x1080',
      '--always-on-top',
      '--audio-driver', 'Dummy',
      'res://tools/film/walkthrough.tscn',
      '--',
      `--name=${leader}`,
      `--friends=${friends.map((f) => f.name).join(',')}`,
      `--class=${LEADER.classId}`,
    ],
    { env: { ...process.env, DESCENT_API_URL: API } },
    /^FILM |SCRIPT ERROR/,
  );
  children.push(game);
  // Filmed from the start; the cut keeps only what the marks say.
  film = run(FFMPEG, [
    '-y', '-f', 'gdigrab', '-framerate', '30', '-draw_mouse', '0',
    '-offset_x', '0', '-offset_y', '0', '-video_size', '1920x1080', '-i', 'desktop',
    '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '14', '-pix_fmt', 'yuv420p', RAW,
  ]);
  const filmed = Date.now();

  // The friends answer the invitations as they come.
  let accepting = true;
  const answering = (async () => {
    while (accepting) {
      for (const friend of friends) {
        const state = await call(friend, 'GET', '/v1/party').catch(() => null);
        const invitation = state?.body?.invitations?.[0];
        if (invitation !== undefined) {
          const joined = await call(friend, 'POST', `/v1/party/invites/${invitation.id}/accept`, {});
          console.log(`${friend.name} answered an invitation: ${joined.status} ${JSON.stringify(joined.body).slice(0, 80)}`);
        }
      }
      await wait(1000);
    }
  })();

  // Down the friends go once the party is made, carrying their kits: the instance is theirs
  // already when the player comes down, and the player is seated beside them at once.
  const packing = await until(() => markAt(game, 'party ready') !== null || game.exitCode !== null, 600);
  accepting = false;
  await answering;
  if (!packing || markAt(game, 'party ready') === null) {
    console.log(game.lines.filter((line) => /FILM|ERROR/.test(line)).slice(-20).join('\n'));
    throw new Error('the party was never made');
  }
  for (const friend of friends) {
    const seat = await call(friend, 'POST', '/v1/play', { carry: friend.kit, safe_box: [] });
    if (seat.status !== 200) throw new Error(`${friend.name} could not go down: ${JSON.stringify(seat.body)}`);
    // Kits on, then waiting at the entrance until the player says "Together"; following; and
    // closing in to fight when the player says "Stay close".
    const steps = [
      'wait:1', 'torch:on', 'wear:torch', 'await:240', 'wait:0.5', `warp:player:${leader}`, 'wait:0.4',
      'seek:delver:9', 'await:120', 'wait:1.3', `warp:player:${leader}`, 'wait:0.5', 'fight:28', 'wait:4', 'quit',
    ].join(',');
    const child = run(GODOT, [
      '--headless', '--max-fps', '30', '--path', join(ROOT, 'game'), 'res://tools/instance_probe.tscn', '--',
      `--join=${seat.body.host}:${seat.body.port}`, `--ticket=${seat.body.ticket}`, `--steps=${steps}`,
      '--release-on=Together|close', '--limit=400',
    ]);
    children.push(child);
  }

  await Promise.race([game.done, wait(900_000)]);
  await wait(500);
  film.stdin.write('q');
  await film.done;
  const marks = {};
  for (const line of game.lines) {
    const match = /^FILM ([\d.]+) (.+)$/.exec(line);
    if (match) marks[match[2]] = (game.times[game.lines.indexOf(line)] - filmed) / 1000;
  }
  writeFileSync(join(OUT, 'marks.json'), JSON.stringify(marks, null, 2));
  console.log(JSON.stringify(marks));
  const errors = game.lines.filter((line) => /SCRIPT ERROR/.test(line));
  if (errors.length > 0) console.log(`script errors in the game: ${errors.length}\n${errors.slice(0, 6).join('\n')}`);
  for (const [index, child] of children.slice(1).entries()) {
    writeFileSync(join(OUT, `friend${index + 1}.log`), child.lines.join('\n'));
    const steps = child.lines.filter((line) => line.includes('"event":"step"')).length;
    const heard = child.lines.filter((line) => line.includes('"event":"heard"')).length;
    console.log(`friend ${index + 1}: ${steps} steps taken, ${heard} lines heard`);
  }
} finally {
  for (const child of children) child.kill();
  if (film !== null && film.exitCode === null) film.kill();
  service.kill();
  rmSync(settingsPath, { force: true });
  rmSync(sessionPath, { force: true });
  try {
    execFileSync('powershell', [
      '-NoProfile', '-Command',
      "Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { $_.CommandLine -match 'instance_server.tscn.*--port=174[01]' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }",
    ]);
  } catch {
    // Nothing left to stop.
  }
}
console.log(`filmed to ${RAW}${existsSync(RAW) ? '' : ' (missing)'}`);
