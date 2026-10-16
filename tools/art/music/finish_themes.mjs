// Turns the fight themes fight_themes.py made into the game's music (decision 0067):
//   node tools/art/music/finish_themes.mjs <seed> [biome ...]
//
// For each art_review/music/<biome>_<seed>.wav (or .flac, from the demo): cut to loop seamlessly (its last seconds laid over
// its first, so the end runs into the beginning), levelled to the same loudness as the rest of the
// music once the bank's cue volume is applied, limited below full scale, and written as
// game/assets/audio/music/fight_<biome>.ogg with a .import that loops it.

import { spawnSync } from 'node:child_process';
import { existsSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(fileURLToPath(new URL('.', import.meta.url)), '..', '..', '..');
const BIN = join(ROOT, 'tools', 'ffmpeg', 'ffmpeg-9.0.2-essentials_build', 'bin');
const MADE = join(ROOT, 'art_review', 'music');
const MUSIC = join(ROOT, 'game', 'assets', 'audio', 'music');
// Each theme is levelled to this, and its cue played 4 dB down: -18 LUFS, as the first fight music
// is heard (-6.8 LUFS played 11 dB down).
const LOUDNESS = -14;
const CEILING = 0.84; // -1.5 dBFS
// How long the end is laid over the beginning, in seconds.
const OVERLAP = 3;
const BIOMES = ['warrens', 'fortress', 'abyss', 'crypt', 'void', 'city'];

const seed = process.argv[2];
if (!seed) throw new Error('Name the seed the themes were made with.');
const asked = process.argv.length > 3 ? process.argv.slice(3) : BIOMES;

function run(tool, args) {
  const done = spawnSync(join(BIN, tool), args, { encoding: 'utf8' });
  if (done.status !== 0) throw new Error(`${tool} failed: ${done.stderr.slice(-800)}`);
  return done.stdout + done.stderr;
}

function loudness(file) {
  const said = run('ffmpeg.exe', ['-hide_banner', '-i', file, '-af', 'ebur128=framelog=quiet', '-f', 'null', '-']);
  return Number(said.match(/^\s+I:\s+(-?[\d.]+) LUFS/m)[1]);
}

for (const biome of asked) {
  const source = ['wav', 'flac'].map((kind) => join(MADE, `${biome}_${seed}.${kind}`)).find(existsSync);
  if (!source) {
    console.log(`${biome}: nothing made with seed ${seed}`);
    continue;
  }
  const length = Number(run('ffprobe.exe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', source]).trim());
  const looped = join(MADE, `${biome}_${seed}_loop.wav`);
  run('ffmpeg.exe', [
    '-v', 'error', '-y', '-i', source, '-filter_complex',
    [
      `[0:a]asplit=3[a][b][c]`,
      `[a]atrim=0:${OVERLAP},asetpts=PTS-STARTPTS[head]`,
      `[b]atrim=${OVERLAP}:${(length - OVERLAP).toFixed(3)},asetpts=PTS-STARTPTS[body]`,
      `[c]atrim=${(length - OVERLAP).toFixed(3)},asetpts=PTS-STARTPTS[tail]`,
      `[tail][head]acrossfade=d=${OVERLAP}:c1=tri:c2=tri[seam]`,
      `[body][seam]concat=n=2:v=0:a=1[out]`,
    ].join(';'),
    '-map', '[out]', '-ar', '48000', '-ac', '2', looped,
  ]);
  const gain = LOUDNESS - loudness(looped);
  const out = join(MUSIC, `fight_${biome}.ogg`);
  run('ffmpeg.exe', [
    '-v', 'error', '-y', '-i', looped,
    '-af', `volume=${gain.toFixed(2)}dB,alimiter=limit=${CEILING}:level=disabled`,
    '-c:a', 'libvorbis', '-q:a', '6', out,
  ]);
  writeFileSync(
    `${out}.import`,
    [
      '[remap]',
      '',
      'importer="oggvorbisstr"',
      'type="AudioStreamOggVorbis"',
      '',
      '[deps]',
      '',
      `source_file="res://assets/audio/music/fight_${biome}.ogg"`,
      '',
      '[params]',
      '',
      'loop=true',
      'loop_offset=0',
      'bpm=0',
      'beat_count=0',
      'bar_beats=4',
      '',
    ].join('\n'),
  );
  console.log(`${biome}: fight_${biome}.ogg, ${(length - OVERLAP).toFixed(1)} s, ${loudness(out).toFixed(1)} LUFS`);
}
