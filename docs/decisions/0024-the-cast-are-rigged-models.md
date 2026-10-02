# 0024: The cast are rigged models

Date: 2026-10-01
Status: Accepted. The step [0023](0023-furniture-is-modelled-in-code.md) left open: the
cast were still leaning cards beside solid furniture. Milestone G3.

## Context

After G2 every piece of furniture on a floor was a solid model, lit by the floor's fires and
standing at the size of the real thing, while the delver and the dead were still pictures
leaning back at the camera ([0022](0022-characters-are-drawn-from-detailed-sheets.md)). A
held torch had to be stood where the camera saw the hand on the card rather than in a hand,
and nothing could turn: eight facings were three drawn ones and a mirror. The owner approved
G3, real 3D characters, and authorised Higgsfield to generate the art.

Code cannot model a person the way it models a crate. The characters already had approved
concept views from three sides, so the models are generated from those.

## Decision

### Models are generated from the approved views, rigged once for each clip

Each character's three views went to Higgsfield's `multi_image_to_3d` (Meshy): a textured,
PBR, rigged mesh in an A-pose, rigged at the character's height in the game (its silhouette
at 32 pixels to the metre: 1.8 m for the delver, 1.46, 1.69 and 2.48 m for the rattler, the
warrior and the hulk). Every other clip is the same mesh rigged again with that clip
(`3d_rigging`). Clips were chosen by looking at them, not by name: a head-down charge and a
lunging swipe for the rattler, a plain run for the warrior, a one-handed slash for the
delver and the warrior, a stomping walk and a two-handed smash for the hulk, a sword parry
and a boxer's guard for the delver, and three different deaths among the four.

The source files are kept out of the repository (`art_review/_fullres/models/<id>/`): each
clip repeats the whole mesh and its 2048 textures.

### `build_character.gd` brings them in, and retargets every clip

`tools/art/build_character.gd` writes one scene per character: the skeleton, the skinned
mesh with no material, and every clip in a `moves` library. Its textures are written beside
it at 1024 square and imported compressed with mipmaps, the normal map in two channels.

Every rigging fits its own skeleton to the mesh. The bones are the same, but rest up to 30
cm apart, and some are turned right round: the delver's head bone rested at 160 degrees
from one rigging to the next. Played raw on the model's skeleton, a clip twists the mesh by
those differences. So each clip is retargeted: a bone b with parent p, whose global rests
are R, takes the local pose `R_to(p)^-1 * R_from(p) * L_from * R_from(b)^-1 * R_to(b)`,
which bends the mesh exactly as the clip bent it on the skeleton it was made for. The hips
are moved by the difference between the rests.

The game moves its characters, so clips are held in place: the hips keep their height and
sway and lose their travel. A walk's ground speed is measured from its planted foot sliding
back under it, because several clips walk in place whatever they are called. An attack notes
when its blow lands, at the fastest moment of either hand; a guard notes when a hand is
highest, which is the pose it holds.

### The 3D view draws a model in place of the sheet, reading the 2D world

`CardView` draws an actor whose sheet has a model (`CharacterModels.has_model`) as a
`CharacterView` instead of the card of the sheet. Everything it shows is read from the 2D
world every frame: the pose the sheet was told to play, which way the actor faces, how fast
it moves, how far through its swing it is, what it holds. Nothing the game decides is
decided again.

- Poses blend. A walk plays as fast as the actor moves, between half and 1.8 times its own
  pace. An attack is played at the one pace that brings its blow down in the middle of the
  game's active window (`SwingTiming.clip_time`), so a parry can be judged from the model.
  A block rises and holds; behind a shield it is the guard, which raises the shield arm. A
  hit plays once, and a death plays once and stays down.
- The body turns towards its facing at 14 radians a second, so eight facings read as one
  turning body.
- A pose a model has no clip for is drawn as its idle.

### What is held is held in the hands

The weapon is in the right hand, a torch in the left, a shield strapped along the left
forearm, and a lantern worn in the light slot hangs at the hip (`CharacterView.holdings_of`,
from the equipment the 2D world already knows). The four weapons, and the cleaver and round
shield the warrior lost to the A-pose it was generated in, are built in code
(`HeldModels`), as the torch and shields were. A gripped thing is set in the fist against the
idle's relaxed hand and turns with the hand after, so a blade swings as the arm does. A
shield stays upright on the forearm with its face turned out from the chest: at the side
with the arm down, across the body in a guard, and dropped flat when its holder dies.

The 2D world still draws its torch, shield and fingers; for a modelled actor the view does
not stand them up, and the flame the 2D world draws burns on the model's torch head.

### Darkness, light and shadow

Models are drawn with `character.gdshader`, which reads the vision mask like every material.
A creature hides itself through `Concealable`, and its model hides with its card. The
delver, which does not hide itself, is masked at the spot it stands on, exactly as its card
was. Models are lit with the light wrapped round them, as furniture is, and throw no shadow:
a body blocks no light in the game.

### Real size, and what that does to the overlays

A model stands at its own height among furniture and doors built at the size of the real
things (`CharacterModels.SCALE` is 1). Seen from 55 degrees above, an upright figure reads
as tall as a leaning card a little over half its height, so a model looks smaller than the
card it replaces. The health bars, the lock-on brackets and the eye glints are placed over
the head as it is drawn (`WorldView.drawn_height`), not over the old silhouette.

## Measured

Walking floor 1234 at High with `measure_render_cost.tscn --walk`, one run straight after
the other on the Iris Xe: 18.6 to 20.4, 19.2 and 15.9 to 16.0 ms a frame at the entrance, the
lit room and the extraction with the models, against 18.0, 21.2 and 16.4 ms with the cards.
The same, within the runs' own spread. A lit room behind a shut door still reads 0.0000, and
0.0050 opened against 0.0049 before.

## Consequences

- The repository grows by about 6.5 MB a character: a 2 MB scene and three 1024 textures.
- Every clip and grip can be looked at without playing to it: `capture_cast.tscn`, part of
  the capture pass, draws each character in every pose from the floor's camera and from in
  front.
- The bone hulk's views were refused by the generator's content filter five times, every
  refusal refunded. It went through as a construct of bleached fused bone with one skull for
  a head and a war skirt on a leather belt, without the chains, spikes and the crowd of
  skulls of its concept: those, not its bulk or colour, are what the filter would not take.
  Its sheet, which the 2D view draws, is unchanged.
- The sheets are still what the 2D view draws, and the 2D rules never see a model.
- A model reads smaller on screen than the card it replaced. That is the price of standing
  at the furniture's scale, and `CharacterModels.SCALE` is the one place to change it.
