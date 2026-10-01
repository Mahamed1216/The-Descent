# 0020: The floor is drawn in 3D

Date: 2026-09-29
Status: Accepted. Supersedes the pixel art line of `CLAUDE.md` and of
`docs/ART_DIRECTION.md` for the world, and the world half of
[0002](0002-pixel-resolution-and-scaling.md). The interface keeps its pixel grid.

## Context

The owner asked for the game to feel less static and flat, and then for "a more 3d
rendered look". [0016](0016-art-is-lit-through-normal-maps.md) lit the painted art
through normal maps and [0017](0017-characters-are-drawn-from-the-elevated-camera.md)
redrew the cast from above. After playing both, the owner said the art still was not the
3D art wanted, and the reference supplied with that request is a real time 3D dungeon:
stone with depth, walls that stand up, coloured light that throws shadows, seen through
a tilted perspective camera. Asked whether the environment should stay pixel art as the
project rules say, the owner chose to "switch to a more 3d rendered look".

More painting in 2D cannot give that. A light in 2D has no height to throw a shadow
from and a wall has no top to hide what is behind it, and both are what the reference
is made of.

What must not move is the game. Movement, collision, light, sight, what creatures
notice, what is hidden and what the map remembers are all decided on a plane, in
pixels, and tested there, and the darkness rule in `CLAUDE.md` is enforced by that
plane: a lit room behind a shut door is invisible because the sight polygon does not
reach it.

## Decision

### The plane is still the game; the 3D view only draws it

The 2D world goes on existing and running exactly as it did. `WorldView` draws it in 3D
and nothing else: it builds the stone from the floor's rectangles, hangs a door for every
[Door], burns a light for every [Torch], stands everything else up as painted cards, and
looks at it all from above and to the south. The 2D world's canvas is moved onto a layer
the screen leaves out, so it is not drawn, and nothing in it is hidden or changed.

`WorldSpace` says where a point of the plane stands in the picture. A metre is 32 pixels,
one floor tile: the plane's x is x, its y is the picture's z, and height is new. Walls
stand 3 m, pits drop 4 m.

### The stone is built from the same rectangles as the rules

`FloorBuilder.shape_of` gives the walls, open ground, pits and bridges that already give
a floor its collision, light, sight, tiles and map. `Architecture` builds boxes for walls,
level quads for ground merged row by row (`GroundGrid.runs_of`), sheer sides and a floor
for pits, and planks for bridges, cut into one piece per room cell so the engine can leave
out what is off screen.

Surfaces are painted in code, as the 2D tiles were, by `MaterialPainter`: flagstones,
wall blocks, wall tops, planks, iron and rock, each as colour, normal and roughness
textures that tile. The relief does the work: a flagstone is a pillowed plateau with a
worn edge into its joint, so a torch catches the side facing it. Colour stays cold and
dark so the light supplies the warmth. `tools/art/paint_materials.gd` writes them to
`assets/materials`.

### The camera

Perspective, 38 degrees of view, looking down at 55 degrees, 24 m of floor across the
screen at the player's feet. It never turns: north is up, as on the map, and the keys
move the delver the way they always have.

### Darkness is kept three ways

Each is enough on its own for the rule it serves:

- **No ambient light and no sky.** The environment's ambient and reflected light are off
  and its background is black, so stone no light reaches is black.
- **Every light is kept to the game's reach and throws shadows.** A `LightView` reads its
  torch every frame, and its range is the torch's radius in metres: beyond its range an
  omni light adds nothing, so the picture never lights stone the game treats as dark. Cube
  shadows stop it at walls and shut doors.
- **A mask drawn from the game's own sight polygon.** `VisionMask` draws the display
  polygon, the one the 2D shadow overlay masks with, into a texture laid over the floor,
  and every surface looks itself up in it (`vision.gdshaderinc`). A surface the mask
  hides is drawn with no colour and no shine, so no light can put anything on it: a lit
  room the player cannot see is as black as an unlit one. An upright face is judged from
  the ground in front of it, so a wall is seen from the room it faces and never from
  behind. With no field yet the mask is black, which blacks out everything.

Creatures, loot and traps still hide themselves through [Concealable]. Their cards are
drawn only while their 2D nodes are visible, so the picture can never show one the game
has hidden. Dressing that never hides itself is masked at the spot it stands on, and
anything lying flat is masked like the floor under it.

### Stone that hides what the player can see is cut away

A 3 m wall seen at 55 degrees hides two metres of floor behind it. The mask has a second
channel, the sight polygon, which stops at the faces of walls and so marks open floor in
view. Every wall pixel follows the camera's ray on down to the floor, and is dissolved
with a dither where the floor it hides is in sight. A room's back wall hides only the next
room, which the player does not see, and stays whole; its front wall, the jambs of a
doorway and a leaf swung open across a passage open up, leaving a ghost of the stone.
Never in a shadow pass: stone cut away for the eye still stops light.

### Everything else stands up as cards

A creature, a brazier, a crate or a dropped sword is still drawn by its own 2D nodes.
`CardRecord` notes every picture [FixtureArt] and [ItemArt] draw, and `CardView` reads
those, and every sprite and sheet, each frame, and holds each picture up where the thing
stands. So a flame shows only while its fire burns, an urn shows spent once searched and
a skeleton plays the pose its state says, without a second copy of any of those
decisions. Standing things lean back with the camera so their art is seen as painted, and
are tested against the scene as if they stood upright at their feet, so a head does not
sink into the wall behind. Only the things the camera could show are kept up to date:
kept for all six hundred things on a floor, the cards cost 18 ms a frame.

Painted flames were drawn to be lit orange by the light standing in them, and burning by
their own light they came out as pale eggs. Fire in the 3D view is drawn by a shader
instead: a rising, wavering teardrop, white at the root, added onto the picture so it
blooms.

### The screen

The window stretches as canvas items rather than as one viewport, so the 3D picture is
drawn at the display's own resolution. The interface keeps its 960 by 540 grid and is
scaled by whole numbers as before.

### The 2D view stays

`descent/view/world_3d` in the project settings chooses the view. The test runner draws
in 2D unless a test asks for 3D (`WorldView.forced`): the rules under test run on the
plane either way.

## Measured

On the owner's machine (Intel Iris Xe, 1920 by 1080), standing still on floor 1234:
10.6 ms a frame in 3D, of which the GPU is 9.9 ms, ambient occlusion about 2 ms and glow
about 2 ms. The 2D view on the same floor draws in about 5 ms. Walking still pays for the
sight sweep, which is unchanged by this decision.

## Found on the way

The 3D view's own capture showed a door opened by a player standing still revealing
nothing through it. The fault was in the 2D rules: creatures ask the visibility
controller for its walls and lights every tick, and asking cleared the flag that told the
field to sweep again. The controller now keeps "the lists are out of date" apart from
"the field must be swept", and `darkness_test.gd` holds it to that.

## Consequences

- `CLAUDE.md` and `docs/ART_DIRECTION.md` describe a 3D rendered world with a pixel art
  interface.
- Props, fixtures and the cast are still painted cards. Real models for props are the
  next step, then the characters.
- The tops of walls are black: no light stands above them. They read as the edges of
  rooms, which suits the darkness, and may be revisited.
- `tools/capture_world3d.tscn` captures the 3D view at the darkness rules and measures the
  lit room behind a shut door; `world_darkness_render_test.gd` renders and reads back the
  same two things; `world_view_test.gd` holds the view to the floor it draws.
