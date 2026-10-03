# 0033: The descent is heard

Date: 2026-10-03
Status: Accepted. Milestone A1, the game's audio.

## Context

The game was silent. The design already treats sound as a gameplay signal: plate is louder
than leather, and creatures hear steps through walls. But the floor never created the
`NoiseBus` that carries those noises, so in the real game no creature heard anything. Only
the tests ever made one.

The owner asked for monster noises, fighting noises, ambience, music and menu sound, and
asked for existing sources to be found rather than made from nothing.

## Decision

### Recordings, all CC0

The recordings are CC0 packs, downloaded with the owner's approval and credited in
`game/assets/audio/CREDITS.md`:

- rubberduck's RPG and creature packs (OpenGameArt).
- Kenney's Impact Sounds and RPG Audio.
- Two dungeon ambience loops.
- Three music tracks: Dark Intro for the menu, Dark Shrine Loop for the camp, and Juhani
  Junkala's seamlessly looping Epic Boss Battle for fights.

Packs that require credit (CC-BY) were left out on purpose, so the game carries no
attribution obligation. The few sounds no recording covers are made in code by
`SoundSynth` (`tools/audio/synth_sounds.gd`): a fire's crackle and a rift's hum, which have to
loop without a seam, and a gas vent's hiss. sfxr ports (gdfxr, godot-sfxr) were considered and
not added. They make retro bleeps that suit nothing here, and they would be a dependency for
three sounds.

### Cues, not files

Everything is asked for by cue id from `SoundBank` (`src/resources/audio/sound_bank.tres`).
A `SoundCue` holds every take of a sound, its volume, a pitch range so repeats differ, its
bus, how far it carries, and the least gap between two plays. Which recording a hit or a roar
uses is changed in the bank alone.

Creatures speak through `EnemyDefinition.voice`. A voice's cues are `<voice>_alert`,
`_attack`, `_hurt`, `_death`, and optionally `_step`. A voice without a cue falls back on the
generic creature, and a test holds every creature to having all four lines. There are
fourteen voices: skeleton, rat, human, bloat, spider, soldier, drake, lizard, witch, horror,
stone, keeper and revenant, plus the generic creature.

### One listener per floor

`FloorAudio` touches no rule. It plays what is already announced:

- Steps, swings, impacts, alarms and blinks on the `NoiseBus`.
- Blows, blocks, parries, guard breaks and deaths on each `Combatant`.
- Doors, loot, gold, candles and traps on their own signals.

So the player hears the same noise a creature hears, and plate steps play louder because the
noise itself is louder. Sounds play from where they happened (`AudioStreamPlayer2D` under the
Camera2D that follows the player). Each wall between a sound and the player takes 6 dB, up to
three walls, so a fight next door is heard muffled. A sound beyond its cue's reach is not
played at all.

Fires and rifts hum where they are (`fire_loop`, `rift_hum`). Each biome has an ambience bed
(`FloorConfig.ambience`).

### Music for a fight worth it

The fight music comes up when enough creature health is chasing or striking the player from
within 640 pixels: 120, which is a bone hulk alone or three skeleton warriors, but never a
pair of rats. It fades out eight seconds after the fight ends. Music and ambience crossfade
on two players each, and each player has one fade at a time, so a quick change never stops
the track it just started.

The menu plays Dark Intro, with interface clicks on moving and choosing. The camp plays Dark
Shrine Loop.

### Hearing switched on

The floor now creates its `NoiseBus` before anything that listens to it is built. With it,
two problems hidden while it was absent were fixed:

- `Hearing.is_audible` checks distance before walls. No wall can make a noise louder, so a
  creature never tests walls for a noise it could not hear in open air.
- A creature ignores other creatures' steps and swings. It used to take any noise as the
  player's position, so creatures would have gathered on each other. A creature's death cry
  still draws others.

This makes the game harder than it played before: creatures now come to footsteps, swings
and alarm wards as designed.

## Consequences

- Volumes and the choice of take for each cue were set from file names and pack
  descriptions, without listening. They want a listening pass in the owner's playtest.
  Every volume is one number in the cue table.
- The combat track is a 21.8 MB WAV because no converter was available. Godot compresses
  it on import, so the shipped game is smaller; converting it to OGG later saves repository
  space.
- Walls muffle by volume only, with no filtering.
