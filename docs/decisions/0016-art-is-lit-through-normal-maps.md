# 0016: Art is lit through normal maps, and characters are lit by the scene

Date: 2026-09-24
Status: Accepted.

## Context

The owner's note on the art: the game felt static and flat, and the characters and
monsters should have "a more developed 3d look, more like the diablo game series".

Two things were measured before anything was changed.

**The light had nothing to catch.** Every pixel is painted flat and shaded by hand
from the upper left, and a 2D light without a normal map lights each pixel as if it
faced straight out of the screen. A torch carried past a brick wall brightened it
evenly; a skeleton was lit the same on the side facing the fire as on the side
turned away. The only thing that moved in the light was its brightness, by nine
percent.

**The characters' modelling was being thrown away.** The generated strips in
`art_review/strips*` are solid, rendered figures: lit steel pauldrons, folds in a
cloak, rusted iron on bone. The sprite cleanup cut each character to twelve shades
chosen by brightness band from the 36 colour palette, which merged steel, leather
and bone into the same few browns, then painted a rim lit from the upper left and a
black outline. Reprocessing one strip four ways showed the palette was not the limit
(the same palette with twenty four shades and no painted rim kept most of the form);
the reduction was.

Most of the solidity of the pre-rendered sprites in the old isometric RPGs comes from
the same two places: shading that survives down to the sprite, and a light that picks
out the side of a body facing it. The camera does not have to change for either, and
this decision keeps the three quarter top down view and the 960x540 pixel grid of
[0011](0011-960x540-and-a-character-worth-sixty-four-pixels.md).

## Decision

### Everything painted in the world carries a normal map

`Relief` makes a normal map from painted art, in two ways:

- **Surfaces**, the tileset, are stones with joints between them. Each stone is a
  plateau bevelled down into its joints; wall faces are turned forty five degrees to
  face the room in front of them; floor slabs each lean a pixel or two, so a torch at
  the far side of a room catches one slab brighter than the next. `TileRelief` knows
  the tileset's layout and finds joints by position for slabs and by colour for walls.
- **Objects**, the props, fixtures and characters, are raised from their silhouette
  into a rounded body, with their own painted shading as detail on it.

Normal maps are made from the checked-in art by `tools/art/paint_relief.gd` and
checked in beside it as `<name>_normal.png`. `relief_maps_test.gd` fails while any of
them disagrees with its art, the arrangement the painters already have with their
atlases. `LitTexture` pairs each atlas with its map as a `CanvasTexture`.

Before relying on it, a windowed probe measured that a `CanvasTexture` reaches the
renderer whole through every way this game draws art (a `Sprite2D` region, an
`AnimatedSprite2D` frame cut by `AtlasTexture`, a `TileMapLayer`, and
`draw_texture_rect_region`), that a sprite mirrored with `flip_h` has its normals
mirrored with it, that Godot reads a 2D normal map green up, and that a
`CanvasTexture` with no specular map is matte.

### Lights stand above the floor, and flat floor is lit exactly as before

A light meeting a normal map lights a pixel by how squarely the pixel faces it, and
for that a light has a height. Every engine light now stands at a third of its radius
(`LightFalloff.HEIGHT_RATIO`), which puts a torch about a body's height above the
floor: a creature a few strides away is lit from the side, bright where it faces the
fire and dark where it turns away.

That height would shrink the lit circle on screen, because flat floor faces a distant
light only glancingly, while the rule that decides what a light reveals
(`LightSource.level_at`) stayed the size it was. So the light's texture is no longer a
gradient resource: `LightFalloff` computes it from the same shape as `level_at`,
divided by how squarely flat floor faces the light at each distance.
**Flat floor lights exactly as the rule says; only what is not flat is lit more or
less than it.** `light_falloff_test.gd` holds that at every distance. A pixel by pixel
comparison of the seven darkness captures before and after found nothing lit that was
black before except a faint dotted ring of rounding at the very edge of each torch's
circle, inside its radius: nothing in an unlit room, beyond a shut door or down a
corridor past the light.

The texture holds its values divided by a headroom of two and each light's energy is
doubled back, because a low light needs the texture to hold more than eight bits can.

Shapes drawn in code rather than painted (a health bar, a placeholder, the sandbox
floor) draw through `LitTexture.draw_flat_rect`, a white pixel with a flat normal map,
so they are lit exactly as before too.

### Characters are lit by the scene, not by their painting

The sprite cleanup keeps twenty four shades rather than twelve, no longer paints a rim
lit from the upper left, and outlines a figure in a darker shade of the colours it
touches rather than in the palette's black. A painted rim said the light was always
up and to the left; the normal map now says where it is. Every character was
reprocessed from its checked-in strips at its original height, and every sheet came
out the size it was.

### Bodies stand on a shadow

A `ContactShadow`, a stepped dark oval, is drawn under every character with a sheet,
a quarter wider than its body. It is black at part strength on the world canvas, so it
only darkens floor that some light already reaches, and it is a child of the character,
so a creature hidden by the darkness takes its shadow with it.

## Consequences

- A torch now visibly models the room: bevels on every slab and brick catch the side
  facing the fire, walls take more light than the floor in front of them, and moving
  the light moves all of it.
- Frame time is unchanged: `tools/measure_render_cost.tscn` measured about three
  milliseconds a frame on the development machine before and after, at three places
  on the same floor.
- Art drawn in the world without a normal map is lit a little brighter towards the
  edge of a light than art with one. That is the sign its map is missing, and the test
  above fails for any shipped art without one. Code drawn shapes must use
  `draw_flat_rect` for the same reason.
- `torch_light_gradient.tres` is gone. Its reasoning about exposure moved into
  `LightFalloff.EXPOSURE` with the value.
- The character strips are still drawn at eye level, not from above. A character
  seen from the height of the camera would read as more solid again; that is new art
  and new credits, and is left to the owner.
- Props cast no shadow across the floor, and walls cast only the flat 2D shadow they
  always did. A shadow with height would have to agree with what the darkness rule
  reveals, and is a separate piece of work.
