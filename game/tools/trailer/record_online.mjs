// Films the launch trailer's online scene from a real instance, with real players in it
// (13 October 2026): node game/tools/trailer/record_online.mjs <out.mp4>
//
// A betrayal, a single blow and a run. The floor's own lamps are out, so the only light is what
// the three of them carry. Ash, played by the game itself, stands at the entrance. Wren and Rook,
// of Ash's own party, come up beside Ash and walk on together, Rook a step behind; Wren stops,
// and Rook strikes once. Wren falls. Rook puts out his torch and sprints off into the dark, gone
// past the edge of Ash's light with the skulls the killing earns him; Ash goes to the body.
//
// Wren and Rook are the instance probes, scripted. Wren is left hurt by the server's test hooks
// first (warp:wound), so one blow ends it, as it would a delver who had already fought. Ash's view
// is filmed off the screen with ffmpeg, since a game playing over a network has to run in real
// time and the movie maker does not; the game draws borderless across the whole screen, so the
// picture is the full 1920 by 1080.

import { spawn } from 'node:child_process';
import { createHmac, randomBytes } from 'node:crypto';
import { mkdirSync, writeFileSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const GODOT = join(ROOT, 'tools', 'godot', 'Godot_v4.7.1-stable_win64_console.exe');
const FFMPEG = join(ROOT, 'tools', 'ffmpeg', 'ffmpeg-9.0.2-essentials_build', 'bin', 'ffmpeg.exe');
const OUT = process.argv[2] ?? join(ROOT, 'trailer', 'online_raw.mp4');
const PORT = 17500 + Math.floor(Math.random() * 200);
const SECRET = randomBytes(32).toString('hex');
const INSTANCE = `trailer-${randomBytes(4).toString('hex')}`;
const PARTY = 'party-arw';
const SECONDS = 30;

function mint(account, name) {
  const now = Math.floor(Date.now() / 1000);
  const body = Buffer.from(
    JSON.stringify({ v: 1, acct: account, name, party: PARTY, inst: INSTANCE, iat: now, exp: now + 300 }),
  ).toString('base64url');
  return `${body}.${createHmac('sha256', SECRET).update(body).digest('base64url')}`;
}

function run(command, args, env = {}) {
  const child = spawn(command, args, { env: { ...process.env, ...env }, stdio: ['ignore', 'pipe', 'pipe'] });
  child.lines = [];
  child.times = [];
  const take = (chunk) => {
    for (const line of chunk.toString().split(/\r?\n/)) {
      child.lines.push(line);
      child.times.push(Date.now());
    }
  };
  child.stdout.on('data', take);
  child.stderr.on('data', take);
  child.done = new Promise((resolve) => child.on('exit', resolve));
  return child;
}

async function waitFor(child, text, seconds) {
  const until = Date.now() + seconds * 1000;
  while (Date.now() < until) {
    if (child.lines.some((line) => line.includes(text))) return true;
    if (child.exitCode !== null) return false;
    await new Promise((done) => setTimeout(done, 100));
  }
  return false;
}

function probe(steps, ticket) {
  return run(GODOT, [
    '--headless',
    '--path',
    join(ROOT, 'game'),
    'res://tools/instance_probe.tscn',
    '--',
    `--join=127.0.0.1:${PORT}`,
    `--ticket=${ticket}`,
    `--steps=${steps}`,
  ]);
}

// The game's settings for a scripted run, which keeps its own: no hints over the scene, drawn at
// its best across the whole screen, and nothing asked.
const testSaves = join(process.env.APPDATA ?? '', 'Godot', 'app_userdata', 'The Descent', 'test_saves');
mkdirSync(testSaves, { recursive: true });
const settingsPath = join(testSaves, 'settings.json');
writeFileSync(
  settingsPath,
  JSON.stringify({ hints_enabled: false, quality: 2, view_3d: true, voice_enabled: false, window_mode: 1 }),
);

const server = run(
  GODOT,
  [
    '--headless',
    '--path',
    join(ROOT, 'game'),
    'res://src/scenes/net/instance_server.tscn',
    '--',
    `--instance=${INSTANCE}`,
    '--seed=20261003',
    `--port=${PORT}`,
    '--lights=off',
    '--test-hooks',
  ],
  { DESCENT_INSTANCE_SECRET: SECRET },
);

try {
  if (!(await waitFor(server, 'INSTANCE READY', 60))) throw new Error('the instance did not start');
  // Ash stands still until a body is there to go to, then goes to it; and stays in the game
  // well past the end of the film.
  const ash = run(GODOT, [
    '--path',
    join(ROOT, 'game'),
    '--resolution',
    '1920x1080',
    // Above anything else on the desktop, a notification or an advert, for as long as it films.
    '--always-on-top',
    '--audio-driver',
    'Dummy',
    '--',
    `--join=127.0.0.1:${PORT}`,
    `--ticket=${mint('acct-ash', 'Ash')}`,
    '--view-width=11',
    '--steps=torch:on,wait:2,seek:remains:80,wait:5,quit',
  ]);
  if (!(await waitFor(ash, 'in as Ash', 60))) throw new Error('the game did not come in');
  // Both come in, stand beside Ash and are hurt first, before the film starts; then walk off
  // together across Ash's light, Rook a step behind Wren and always nearer Wren than Ash; Wren stops;
  // Rook closes, strikes once, and runs.
  const wren = probe(
    [
      'torch:on', 'warp:player:Ash', 'wait:1.2', 'warp:wound:6', 'wait:9',
      'say:stay_close', 'wait:1.2', 'steer:0.6:0:0.8', 'wait:40', 'quit',
    ].join(','),
    mint('acct-wren', 'Wren'),
  );
  const rook = probe(
    [
      'torch:on', 'wait:0.6', 'warp:player:Wren', 'wait:10.8', 'steer:0.6:0:0.8',
      'seek:delver:1.0', 'attack:0.05', 'wait:0.55', 'torch:off',
      'steer:1:0.45:3.5:sprint', 'wait:30', 'quit',
    ].join(','),
    mint('acct-rook', 'Rook'),
  );
  if (!(await waitFor(wren, '"synced"', 90)) || !(await waitFor(rook, '"synced"', 90))) {
    throw new Error('the probes did not come in');
  }
  // A moment for the warps to land and the floor to settle round them.
  await new Promise((done) => setTimeout(done, 2500));
  const filmed = Date.now();
  const film = run(FFMPEG, [
    '-y',
    '-f', 'gdigrab',
    '-framerate', '30',
    '-draw_mouse', '0',
    '-offset_x', '0',
    '-offset_y', '0',
    '-video_size', '1920x1080',
    '-i', 'desktop',
    '-t', String(SECONDS),
    '-c:v', 'libx264',
    '-preset', 'ultrafast',
    '-crf', '14',
    '-pix_fmt', 'yuv420p',
    OUT,
  ]);
  await film.done;
  console.log(`filmed ${SECONDS} s to ${OUT}`);
  ash.kill();
  wren.kill();
  rook.kill();
  const judged = server.lines.filter((line) => /run ended|skull|betrayal|killed by|refused/i.test(line));
  console.log(judged.slice(-6).join('\n'));
  // What Wren was told of her own health, and how her run ended, for judging the take.
  const told = wren.lines.filter((line) => /"vitals"|"ended"/.test(line)).map((line) => line.replace(/^PROBE /, ''));
  console.log(told.slice(0, 3).concat(told.slice(-3)).join('\n'));
  // When Rook's blow fell and when he ran, in seconds of the film, for the cut.
  const at = (child, text) => {
    const index = child.lines.findIndex((line) => line.includes(text));
    return index < 0 ? -1 : (child.times[index] - filmed) / 1000;
  };
  const moments = { strike: at(rook, '"attack:0.05"'), run: at(rook, '"torch:off"') };
  writeFileSync(OUT.replace(/\.mp4$/, '.json'), JSON.stringify(moments));
  console.log(`rook struck at ${moments.strike.toFixed(2)} s and ran at ${moments.run.toFixed(2)} s`);
} finally {
  server.kill();
  rmSync(settingsPath, { force: true });
}
