// Cuts the filmed walkthrough into the film (Phase 13 playtest pass):
//   node game/tools/film/compose_walkthrough.mjs <dir with walkthrough_raw.mp4 and marks.json>
//
// Three parts, by the marks the game printed while it was filmed (record_walkthrough.mjs):
// - the camp and the party, from the first picture to just after the player goes down;
// - the arrival, from the fade up on the entrance to the cut to black;
// - the fight, from the fade up beside the creature to the end card.
// Under them the game's own music, all CC0 (assets/audio/CREDITS.md): the main menu's Dark Intro
// running into the camp's Dark Shrine Loop, the dungeon's ambience, and the fight music. Writes
// walkthrough.mp4 at 1080p and walkthrough_720p.mp4, small enough to send.

import { execFileSync } from 'node:child_process';
import { readFileSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
const FFMPEG = join(ROOT, 'tools', 'ffmpeg', 'ffmpeg-9.0.2-essentials_build', 'bin', 'ffmpeg.exe');
const AUDIO = join(ROOT, 'game', 'assets', 'audio');
const DIR = process.argv[2];
if (DIR === undefined) throw new Error('say which directory holds walkthrough_raw.mp4 and marks.json');
const marks = JSON.parse(readFileSync(join(DIR, 'marks.json'), 'utf8'));
const mark = (name) => {
  const key = Object.keys(marks).find((k) => k === name || k.startsWith(`${name} `));
  if (key === undefined) throw new Error(`no ${name} mark`);
  return marks[key];
};

const parts = [
  { from: mark('rolling'), to: mark('descend') + 2.2, music: 'camp' },
  { from: mark('together') + 0.9, to: mark('cut') + 0.1, music: 'dungeon' },
  { from: mark('fight') - 0.2, to: mark('end') + 0.2, music: 'fight' },
];

function ffmpeg(args) {
  execFileSync(FFMPEG, ['-y', '-loglevel', 'error', ...args], { stdio: 'inherit' });
}

/** The music under a part [seconds] long, as a wav. */
function music(kind, seconds, out) {
  const fadeOut = Math.max(0, seconds - (kind === 'fight' ? 2.5 : 1.0));
  if (kind === 'camp') {
    ffmpeg([
      '-i', join(AUDIO, 'music', 'dark_intro.ogg'),
      '-stream_loop', '-1', '-i', join(AUDIO, 'music', 'dark_shrine_loop.ogg'),
      '-filter_complex',
      `[0:a]atrim=0:14,volume=0.8[a];[1:a]atrim=0:${seconds},volume=0.7[b];` +
        `[a][b]acrossfade=d=4[m];[m]atrim=0:${seconds},afade=t=in:d=1,afade=t=out:st=${fadeOut}:d=1[o]`,
      '-map', '[o]', '-ar', '48000', '-ac', '2', out,
    ]);
  } else {
    const file =
      kind === 'dungeon'
        ? join(AUDIO, 'ambience', 'dungeon_ambient_1.ogg')
        : join(AUDIO, 'music', 'epic_boss_battle.wav');
    const level = kind === 'dungeon' ? 1.0 : 0.6;
    ffmpeg([
      '-stream_loop', '-1', '-i', file,
      '-filter_complex',
      `[0:a]atrim=0:${seconds},volume=${level},afade=t=in:d=${kind === 'fight' ? 0.4 : 1.2},` +
        `afade=t=out:st=${fadeOut}:d=${kind === 'fight' ? 2.5 : 0.8}[o]`,
      '-map', '[o]', '-ar', '48000', '-ac', '2', out,
    ]);
  }
}

const pieces = [];
parts.forEach((part, index) => {
  const seconds = part.to - part.from;
  const video = join(DIR, `part${index}.mp4`);
  const sound = join(DIR, `part${index}.wav`);
  ffmpeg([
    '-ss', part.from.toFixed(2), '-t', seconds.toFixed(2), '-i', join(DIR, 'walkthrough_raw.mp4'),
    '-vf', `fade=t=in:st=0:d=0.4,fade=t=out:st=${(seconds - 0.4).toFixed(2)}:d=0.4`,
    '-an', '-c:v', 'libx264', '-preset', 'medium', '-crf', '16', '-pix_fmt', 'yuv420p', video,
  ]);
  music(part.music, seconds, sound);
  pieces.push({ video, sound });
  console.log(`part ${index}: ${part.from.toFixed(1)} s to ${part.to.toFixed(1)} s (${seconds.toFixed(1)} s)`);
});

const inputs = pieces.flatMap((piece) => ['-i', piece.video, '-i', piece.sound]);
const joined = pieces.map((_piece, index) => `[${index * 2}:v][${index * 2 + 1}:a]`).join('');
const film = join(DIR, 'walkthrough.mp4');
ffmpeg([
  ...inputs,
  '-filter_complex', `${joined}concat=n=${pieces.length}:v=1:a=1[v][a]`,
  '-map', '[v]', '-map', '[a]',
  '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-pix_fmt', 'yuv420p',
  '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', film,
]);
ffmpeg([
  '-i', film, '-vf', 'scale=1280:720:flags=lanczos',
  '-c:v', 'libx264', '-preset', 'slow', '-crf', '24', '-pix_fmt', 'yuv420p',
  '-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart', join(DIR, 'walkthrough_720p.mp4'),
]);
for (const piece of pieces) {
  rmSync(piece.video, { force: true });
  rmSync(piece.sound, { force: true });
}
console.log(`wrote ${film} and walkthrough_720p.mp4`);
