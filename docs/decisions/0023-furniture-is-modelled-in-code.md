# 0023: Furniture is modelled in code

Date: 2026-10-01
Status: Accepted. The next step [0020](0020-the-floor-is-drawn-in-3d.md) named: real models
for props. This records the first of them (milestone G2a) and how every later one is made.

## Context

With the floor and the cast rendered ([0020](0020-the-floor-is-drawn-in-3d.md),
[0022](0022-characters-are-drawn-from-detailed-sheets.md)), the furniture was the last
pixel art standing in the rooms: every crate, coffin, statue and brazier a painted card
leaning back at the camera. The owner approved milestone G2: props as real 3D models.

Three ways to get models were open. Paid generation services need the owner's say for every
use and give meshes in their own style and scale, one at a time. Downloaded packs are a
dependency, bring someone else's look, and still need fitting to the darkness rule. Built in
code, as the stone and the doors already are, they share the floor's materials and scale,
come from the same seed every time, cost nothing to change, and can be tested.

## Decision

### Models are built in code from boxes and turned shapes

`ModelMeshes` makes boxes and shapes turned on a lathe from a profile, gathered by finish
into one mesh with a surface for each. Every triangle is put in order against the way its
surface faces, so no face of any model can face in, and `prop_models_test.gd` checks every
triangle of every model. Texture coordinates are in metres, so a board on a barrel is the
size of a board on a door, and the rings painted into clay run round a turned pot.

`PropModels` says what each kind is built from, at the size of the real thing rather than of
its painting. Coffins, tombs and statues are carved stone, urns clay, braziers and the
candelabrum iron, crates and barrels the floor's planks, candles wax. Three finishes were
painted for them: carved stone, clay and wax (`MaterialPainter`).

G2a models the statue, crate, barrel, urn, brazier, sarcophagus, tomb, candelabrum and floor
candles: the commonest and largest furniture of a catacomb floor, and every light that stands
on one.

### A model stands for a painted kind, so state is never taught twice

The 3D view already read which picture each 2D node draws. A picture whose painted kind has a
model is shown as that model instead of a card (`CardView`). A broken crate, an opened tomb
and an emptied urn are painted kinds of their own, and each has a model, so the model swaps
exactly when the picture does, and a crate a blow makes shudder shudders in 3D too. Every
kind of prop that can be left in another state has a model for that state too, or the test
fails.

A model stands upright where its picture meets the floor, mirrored with it, and hides with
it: a crate hidden by the darkness takes its model with it.

### Fire burns where the model says

A painted flame was placed for a painted brazier, a card tall enough to read as 1.74 times
its painted height. A real brazier's bowl stands far lower. So a model with fire in it names
where each fire burns and how wide, and the flames the 2D world draws are set there, depth
tested in the bowl. The candelabrum's and the candles' fires are their definitions' own
flame points, which is where their lights already burned, and the test holds the two to each
other. The coals in a brazier glow while its fire burns and go dark when it is put out.

A candle's light used to stand where the 2D world stands it, part way up the picture of its
candles, which on the floor is a pace north of them. It now burns over the candles, and
reaches that much less far, so it still lights nothing the game's light does not. A
brazier's light stands mid-flame, at 1.55 m, rather than just over its rim.

### No model throws a shadow

Lights burn at about a man's height. A statue two and a half metres tall beside a brazier
would throw a shadow across half the room the game says that brazier lights, and a brazier's
own bowl, a hand under its light, blacked out its whole room in the first build. A prop never
blocks light or sight in the game (`PropDefinition`), so in the picture it darkens nothing.
Ambient occlusion still grounds a model where it meets the floor.

### Models are lit with the light wrapped round them

With no light but the fires, a coffin lid at waist height takes a light only at a grazing
angle and a statue's face turned from the torch takes none: lit as the walls are, models were
black blocks in lit rooms. `prop.gdshader` is the stone's surface shader with the light
wrapped round each face, as the painted cards were lit, and a faint highlight, so a shape
reads. It is still only light from the fires, kept to their reach and stopped by walls, and
the mask still blacks out whatever the player cannot see. Models are never cut away: a crate
in front of a room is in front of it, as a creature would be.

### The rest of the furniture (G2b)

`FurnitureModels` builds weapon racks, armour stands, weapon tables, shelves of skulls and of
bottles, each with its emptied state, the barricade, the alchemist's table and the still.
Coloured glass is wax tinted; a skull is a turned shape with dark sockets.

### What hangs on walls (G2c)

`HungModels` builds banners, chains, shields, the gibbet cage and corridor sconces with their
backs to the wall and facing the room. Where they hang is found, not recorded: `WallFaces`
takes the face of the floor's walls nearest the thing's anchor that looks onto open floor,
never the seam between two pieces of one wall, and prefers one facing south when two are as
near, because a face the camera sees is the face the thing was painted on. A sconce holds its
torch half a metre out, exactly where a corridor sconce stands from its wall and where its
light burns. Banners are cloth, a fourth finish painted for them.

### What is held (G2d)

`HeldModels` builds the pitch torch, the bone lantern and both shields. The cast are leaning
cards, so a torch held at a hand's height in the room floats clear of the hand the card
shows. A held model is stood where the camera sees its picture on the card instead: the ray
from the eye through the picture's foot and top, met with the upright plane the picture is
depth tested at, which is the same ray the card shader uses. It is scaled to that height,
pushed clear of the body's picture in front or behind as its picture was, turned the way its
holder faces but only part of the way to the side (square to the side a shield is a black
edge), and whatever is drawn after it in the same canvas, the fingers round a torch's
handle, is drawn in front of it. A torch's flame burns at its tip and a lantern's glass glows
while its light burns. A torch or a shield lying on the floor as loot stays the picture of
one.

## Measured

Walking floor 1234 at High, one run straight after the other: the same frame times with the
models as with the cards they replace, after G2a and again after G2d.

## Consequences

- Darkness holds: a lit room behind a shut door still reads 0.0000 on screen, and opens to
  the same brightness as before the models.
- What is left as cards: the bones, skulls, skeletons, rubble, webs, cocoons, eggs, grates
  and runners lying on the floor, the loot on it, and the cast.
- The cast is still a set of cards beside solid furniture, and leans as cards do; a held
  model is placed to match the card, not the room.
