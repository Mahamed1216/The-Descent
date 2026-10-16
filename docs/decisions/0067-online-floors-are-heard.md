# 0067: Online floors are heard, and each biome may fight to its own music

Date: 2026-10-16
Status: Accepted. Fills a gap left by [0055](0055-combat-creatures-and-settlement-on-the-server.md):
[0033](0033-the-descent-is-heard.md)'s floor audio was never wired into the online floor.

## Context

Offline, a floor is heard through [FloorAudio] (decision 0033): it listens to the [NoiseBus] that
creatures hear by and to each body's own signals, and plays steps, swings, blows, cries, doors,
loot and traps from where they happen, muffled through walls, with fight music for a fight worth
it.

Since decision 0055 every descent made while signed in is played online, on an instance server,
and the beta lets nobody in unsigned. The online floor ([OnlineFloor]) only ever played three
sounds: going down the stairs, the pack opening and shutting, and the end of a run. The noises
that [FloorAudio] hears happen on the instance server, not on the player's machine; and the
machine is shown only what the player can see. So in the beta's every run the dungeon was all but
silent: no steps, blows, cries, doors or ambience, and no fight music.

Separately, the one fight track (Epic Boss Battle, CC0) played on every floor of all seven biomes.

## Decision

### The player's machine hears what it is shown

[OnlineAudio] extends [FloorAudio] for the online floor. It keeps everything that does not depend
on where a sound comes from: the ambience, the walls that muffle, how far each cue carries, and
the fight music for a fight worth it, now judged from the creatures shown. The sounds themselves
are taken from what changes, frame to frame, in what the server shows ([SeenThings]):

- a creature that begins a swing (the blade and its attack cry), loses health (the blow on bone,
  stone, plate or flesh, and its cry), wakes to the chase (its alert, no oftener than offline) or
  dies;
- another player who swings, is struck or falls;
- a door that opens or shuts, a chest, an urn, a body or remains searched, a trap sprung;
- an item, a key or gold seen gone while somebody stands beside it;
- everybody's steps as they move, a sprint's quicker and louder;
- the player's own steps, swings and wounds, from their own delver.

A thing first shown makes no sound: a door already open, a creature mid-swing or a body already
lying is only noted, and heard as it changes after.

### Nothing out of sight is heard

Only what the server shows the player makes a sound, and the server shows only what they can see.
So no sound gives away what the darkness hides, and the server is told and asked nothing new.
Offline a fight in the next room is heard through the stone; online it is not, for now. Hearing
through walls online needs the server to tell each player what they hear, which must be judged as
carefully as what they see (positions of unseen players are exactly what the dark keeps), and is
left for a later decision.

### Each biome may fight to its own music

[FloorConfig] names the music a fight brings up (`fight_music`, a [SoundBank] cue, Epic Boss Battle
when it names none), and the floor's audio, offline and online, plays it.

The six deeper biomes are to have themes of their own, made with ACE-Step 1.5, an MIT-licensed music
model, from `tools/art/music/fight_themes.py`, whose captions, keys, paces and seeds are the source
of the music as the Blender scripts are of the deep cast (decision 0066).
`tools/art/music/finish_themes.mjs` cuts each to loop and levels it with the rest of the music.
Until a biome's theme is made and approved by ear, it keeps Epic Boss Battle.

They were not made on 16 October. The development machine has no CUDA GPU and 16 GB of memory,
and the model needs about 13 GB on a CPU; ACE-Step's own demo on Hugging Face runs it on a GPU,
but gives an unnamed caller a few minutes a day, spent on one aborted try. With a Hugging Face
account's token in `HF_TOKEN`, set by its owner, `fight_themes.py --space` makes all six.

## Consequences

- The beta is heard. The offline floor is unchanged.
- Sounds online start a moment after the server decides them, as what is shown does.
- **AI-made music must be disclosed** when it is used: ACE-Step asks it, and
  `game/assets/audio/CREDITS.md` is to name the tracks and the tool. Whether music made by a model
  can be owned is unsettled: the team may use it, but may not be able to stop anyone else using
  it. This goes to the lawyer with the terms (decision 0064).

## Verification

- `online_audio_test.gd`: what is heard of creatures, other players, steps, doors and gold, that a
  thing first shown is silent, that nothing gone out of sight is heard, and the floor's own fight
  music.
- `audio_test.gd`: every biome's fight music is a cue in the bank, and loops.
