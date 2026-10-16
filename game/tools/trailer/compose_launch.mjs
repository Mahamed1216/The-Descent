// Puts the launch trailer together (13 October 2026), with a score of its own:
//   node game/tools/trailer/compose_launch.mjs <work folder>
//
// From the work folder: open.avi and close.avi with the open.log and close.log their recording
// printed (each cut's MARK line, when it falls in seconds of film), and online_raw.mp4 with the
// online_raw.json record_online.mjs wrote (when Rook struck, when he ran).
//
// The score is not the first trailers' music. Under the game's own sounds it lays:
// - a drone and the camp's Dark Shrine theme, quiet through the cold open and rising with the
//   descent;
// - a heartbeat, from the first blow, quickening through the fight and the floors;
// - risers into each line on black, and booms on the cuts that hit: the torch catching again, the
//   title;
// - the game's own sounds where the picture has none of its own: a torch catching, a roar, bells
//   on each floor of the descent, coins, the blade and the fall in the betrayal, a ringing after.
// Synthesised layers are written here as a wave file; everything else is the game's CC0 audio.
//
// Writes trailer/the_descent_launch_trailer.mp4: H.264 and AAC, 1080p30.

import { spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(fileURLToPath(new URL('.', import.meta.url)), '..', '..', '..');
const BIN = join(ROOT, 'tools', 'ffmpeg', 'ffmpeg-9.0.2-essentials_build', 'bin');
const AUDIO = join(ROOT, 'game', 'assets', 'audio');
const WORK = process.argv[2];
const OUT = join(ROOT, 'trailer', 'the_descent_launch_trailer.mp4');
const RATE = 48000;

if (!WORK) throw new Error('Name the work folder holding the recorded parts.');

function duration(file) {
  const probe = spawnSync(join(BIN, 'ffprobe.exe'), ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', file], { encoding: 'utf8' });
  return Number(probe.stdout.trim());
}

function marks(log) {
  const found = {};
  for (const line of readFileSync(log, 'utf8').split(/\r?\n/)) {
    const match = line.match(/^MARK (\S+) ([\d.]+)/);
    if (!match) continue;
    found[match[1]] = found[match[1]] ?? [];
    found[match[1]].push(Number(match[2]));
  }
  return found;
}

const open = duration(join(WORK, 'open.avi'));
const close = duration(join(WORK, 'close.avi'));
const openMarks = marks(join(WORK, 'open.log'));
const closeMarks = marks(join(WORK, 'close.log'));
const moments = JSON.parse(readFileSync(join(WORK, 'online_raw.json'), 'utf8'));
// The betrayal: the party walking, the blow, the run, and Ash going to the body.
const cutFrom = Math.max(0, moments.strike - 4.6);
const cutTo = moments.run + 3.6;
const online = cutTo - cutFrom;
const total = open + online + close;
const first = (name, list = openMarks) => (list[name] ? list[name][0] : -1);
const strikeAt = open + (moments.strike - cutFrom) + 0.5;
const runAt = open + (moments.run - cutFrom);
const titleAt = open + online + first('title', closeMarks);
const torchCardAt = open + online + first('card', closeMarks);
const floors = Object.keys(openMarks).filter((name) => name.startsWith('floor_')).map((name) => openMarks[name][0]).sort((a, b) => a - b);
const cards = openMarks.card ?? [];

// --- The synthesised score --------------------------------------------------------------------

const length = Math.ceil(total * RATE);
const left = new Float32Array(length);
const right = new Float32Array(length);
let seed = 12345;
const random = () => {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return seed / 4294967296 - 0.5;
};

function add(at, samples, gainL = 1, gainR = gainL) {
  const start = Math.floor(at * RATE);
  for (let i = 0; i < samples.length; i++) {
    const j = start + i;
    if (j < 0 || j >= length) continue;
    left[j] += samples[i] * gainL;
    right[j] += samples[i] * gainR;
  }
}

function boom(seconds = 2.2, from = 90, to = 28, level = 0.9) {
  const n = Math.floor(seconds * RATE);
  const out = new Float32Array(n);
  let phase = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    const frequency = to + (from - to) * Math.exp(-t * 5);
    phase += (2 * Math.PI * frequency) / RATE;
    out[i] = Math.sin(phase) * Math.exp(-t * 2.2) * level * Math.min(1, t * 200);
  }
  return out;
}

function thump(level = 0.7) {
  const n = Math.floor(0.22 * RATE);
  const out = new Float32Array(n);
  let phase = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    phase += (2 * Math.PI * (55 + 40 * Math.exp(-t * 30))) / RATE;
    out[i] = Math.sin(phase) * Math.exp(-t * 16) * level * Math.min(1, t * 400);
  }
  return out;
}

function riser(seconds, level = 0.35) {
  const n = Math.floor(seconds * RATE);
  const out = new Float32Array(n);
  let low = 0;
  let phase = 0;
  for (let i = 0; i < n; i++) {
    const t = i / n;
    const cutoff = 0.02 + 0.5 * t * t;
    low += (random() - low) * cutoff;
    phase += (2 * Math.PI * (120 + 900 * t * t)) / RATE;
    out[i] = (low * 1.6 + Math.sin(phase) * 0.25) * t * t * level;
  }
  return out;
}

function drone(seconds, level = 0.22, base = 41) {
  const n = Math.floor(seconds * RATE);
  const out = new Float32Array(n);
  let low = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    const swell = 0.6 + 0.4 * Math.sin(2 * Math.PI * 0.07 * t);
    low += (random() - low) * 0.004;
    const tone = Math.sin(2 * Math.PI * base * t) + 0.5 * Math.sin(2 * Math.PI * base * 1.5 * t + 0.4) + 0.25 * Math.sin(2 * Math.PI * base * 2.01 * t);
    const fade = Math.min(1, t / 2.5, (seconds - t) / 1.5);
    out[i] = (tone * 0.5 + low * 3) * swell * level * Math.max(0, fade);
  }
  return out;
}

function ring(seconds, level = 0.05) {
  const n = Math.floor(seconds * RATE);
  const out = new Float32Array(n);
  for (let i = 0; i < n; i++) {
    const t = i / RATE;
    out[i] = Math.sin(2 * Math.PI * 3150 * t) * level * Math.min(1, t * 4) * Math.exp(-t * 0.9);
  }
  return out;
}

// The cold open's drone, until the torch is put out; then again under the betrayal and the end.
const douse = first('douse');
add(0, drone(douse + 0.05, 0.2));
add(first('relight'), drone(cards[0] - first('relight') + 1.0, 0.12, 36));
add(cards[cards.length - 1] ?? open - 3, drone(online + (open - (cards[cards.length - 1] ?? open - 3)) + 1.0, 0.16, 38));
add(open + online, drone(titleAt - (open + online) + 0.2, 0.15, 34));
// The torch catching again on the dead all round: the hit.
add(first('relight'), boom(2.6, 110, 26, 1.0));
// The heartbeat, from the first blow to the hoard, quickening.
const beatFrom = first('fight');
const beatTo = first('hoard');
for (let t = beatFrom; t < beatTo; ) {
  const along = (t - beatFrom) / Math.max(1, beatTo - beatFrom);
  const interval = 60 / (66 + 62 * along);
  add(t, thump(0.55 + 0.25 * along));
  add(t + 0.17, thump(0.38 + 0.2 * along));
  t += interval;
}
// Risers into each line on black, and into the title.
for (const at of cards) add(Math.max(0, at - 2.2), riser(2.2, 0.3));
add(torchCardAt - 0.4 - 2.4, riser(2.4, 0.28));
add(titleAt - 2.6, riser(2.4, 0.42));
// The descent: a boom on every floor.
for (const at of floors) add(at, boom(1.2, 140, 40, 0.75));
// The betrayal: a boom under the blow, and a ringing after.
add(strikeAt, boom(1.8, 95, 30, 0.8));
add(strikeAt + 0.3, ring(4.5, 0.035));
// The title.
add(titleAt, boom(4.5, 75, 22, 1.1));

function wave(path) {
  const frames = length;
  const buffer = Buffer.alloc(44 + frames * 4);
  buffer.write('RIFF', 0);
  buffer.writeUInt32LE(36 + frames * 4, 4);
  buffer.write('WAVE', 8);
  buffer.write('fmt ', 12);
  buffer.writeUInt32LE(16, 16);
  buffer.writeUInt16LE(1, 20);
  buffer.writeUInt16LE(2, 22);
  buffer.writeUInt32LE(RATE, 24);
  buffer.writeUInt32LE(RATE * 4, 28);
  buffer.writeUInt16LE(4, 32);
  buffer.writeUInt16LE(16, 34);
  buffer.write('data', 36);
  buffer.writeUInt32LE(frames * 4, 40);
  for (let i = 0; i < frames; i++) {
    buffer.writeInt16LE(Math.max(-32767, Math.min(32767, Math.round(left[i] * 26000))), 44 + i * 4);
    buffer.writeInt16LE(Math.max(-32767, Math.min(32767, Math.round(right[i] * 26000))), 46 + i * 4);
  }
  writeFileSync(path, buffer);
}

const scorePath = join(WORK, 'score.wav');
wave(scorePath);

// --- The game's own sounds, where the picture needs them ------------------------------------

const cues = [
  ['sfx/rpg/spell_fire_02.ogg', first('ignite'), 0.9],
  ['synth/fire_loop.wav', first('ignite') + 0.2, 0.35],
  ['sfx/creatures/howl.ogg', first('douse') + 0.4, 0.35],
  ['sfx/impact/impactBell_heavy_000.ogg', first('relight'), 1.0],
  ['sfx/rpg/creature_roar_01.ogg', first('relight') + 0.15, 0.8],
  ['sfx/impact/impactPunch_heavy_001.ogg', first('fight_front'), 0.7],
  ['sfx/impact/impactPunch_heavy_003.ogg', first('fight_above'), 0.7],
  ['sfx/rpg/item_coins_03.ogg', first('hoard') + 0.3, 0.7],
  ['sfx/rpg/item_gem_02.ogg', first('hoard') + 1.1, 0.5],
  ['sfx/rpg/blade_02.ogg', strikeAt - 0.12, 1.0],
  ['sfx/impact/impactPunch_heavy_002.ogg', strikeAt, 0.9],
  ['sfx/impact/impactSoft_heavy_001.ogg', strikeAt + 0.7, 0.8],
  ['sfx/foley/footstep04.ogg', runAt + 0.2, 0.5],
  ['sfx/foley/footstep06.ogg', runAt + 0.5, 0.42],
  ['sfx/foley/footstep02.ogg', runAt + 0.8, 0.34],
  ['sfx/foley/footstep08.ogg', runAt + 1.1, 0.26],
  ['sfx/impact/impactBell_heavy_003.ogg', titleAt, 1.0],
];
floors.forEach((at, index) => cues.push([`sfx/impact/impactBell_heavy_00${index % 5}.ogg`, at, 0.55]));

// --- Picture and sound together -------------------------------------------------------------

const inputs = ['-i', join(WORK, 'open.avi'), '-i', join(WORK, 'online_raw.mp4'), '-i', join(WORK, 'close.avi'), '-i', join(AUDIO, 'music', 'dark_shrine_loop.ogg'), '-i', join(AUDIO, 'ambience', 'dungeon_ambient_1.ogg'), '-i', scorePath];
for (const [path] of cues) inputs.push('-i', join(AUDIO, path));
const video = [
  '[0:v]fps=30,scale=1920:1080,setsar=1,format=yuv420p[v0]',
  `[1:v]trim=start=${cutFrom.toFixed(3)}:end=${cutTo.toFixed(3)},setpts=PTS-STARTPTS,fps=30,scale=1920:1080:flags=lanczos,setsar=1,format=yuv420p[v1]`,
  '[2:v]fps=30,scale=1920:1080,setsar=1,format=yuv420p[v2]',
  '[v0][v1][v2]concat=n=3:v=1:a=0[v]',
];
const shrineEnd = titleAt - 0.8;
const audio = [
  '[0:a]aresample=48000,aformat=channel_layouts=stereo[a0]',
  `aevalsrc=exprs=0|0:d=${online.toFixed(3)}:s=48000[quiet]`,
  '[2:a]aresample=48000,aformat=channel_layouts=stereo[a2]',
  '[a0][quiet][a2]concat=n=3:v=0:a=1,volume=0.8[sounds]',
  `[3:a]aresample=48000,aformat=channel_layouts=stereo,aloop=loop=1:size=${Math.round(56.6 * RATE)},atrim=0:${shrineEnd.toFixed(3)},afade=t=in:st=0:d=6,afade=t=out:st=${(shrineEnd - 2.5).toFixed(3)}:d=2.5,volume=0.75[shrine]`,
  `[4:a]aresample=48000,aformat=channel_layouts=stereo,aloop=loop=-1:size=${Math.round(40 * RATE)},atrim=0:${total.toFixed(3)},volume=0.35[air]`,
  '[5:a]aresample=48000,aformat=channel_layouts=stereo[score]',
];
const mixed = ['[sounds]', '[shrine]', '[air]', '[score]'];
cues.forEach(([, at, level], index) => {
  const delay = Math.max(0, Math.round(at * 1000));
  audio.push(`[${6 + index}:a]aresample=48000,aformat=channel_layouts=stereo,adelay=${delay}|${delay},volume=${level}[c${index}]`);
  mixed.push(`[c${index}]`);
});
audio.push(`${mixed.join('')}amix=inputs=${mixed.length}:normalize=0:duration=longest,afade=t=out:st=${(total - 1.5).toFixed(3)}:d=1.5,alimiter=limit=0.89:level=disabled[a]`);

const args = ['-v', 'error', '-y', ...inputs, '-filter_complex', [...video, ...audio].join(';'), '-map', '[v]', '-map', '[a]', '-t', total.toFixed(3), '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-profile:v', 'high', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', OUT];
const made = spawnSync(join(BIN, 'ffmpeg.exe'), args, { encoding: 'utf8', stdio: 'inherit' });
if (made.status !== 0) process.exit(made.status ?? 1);
console.log(`${OUT}: ${total.toFixed(1)} s (open ${open.toFixed(1)}, online ${online.toFixed(1)}, close ${close.toFixed(1)})`);
