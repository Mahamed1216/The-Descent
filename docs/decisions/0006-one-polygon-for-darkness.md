# 0006: One visibility polygon drives both rendering and concealment

Date: 2026-09-15
Status: Accepted

## Context

`CLAUDE.md` makes darkness a nonnegotiable rule: if a space has no light, the
player must not see its contents, unlit rooms beyond closed doors must stay
black, and long corridors must disappear.

The tempting implementation is a lighting effect: darken the canvas, add lights,
let unlit things render dark. That satisfies the screenshot and fails the rule.
An entity rendered in black is still in the scene, still positioned, still
readable by anything willing to look at the tree rather than the pixels. Phase
11 turns that into a wallhack.

The second trap is computing the picture and the rule separately. Two systems
that are supposed to agree, updated independently, drift.

## Decision

Compute one visibility polygon per frame and drive everything from it.

`VisionField.is_point_visible()` requires both halves:

1. **Reach.** The point is inside the visibility polygon: unobstructed line of
   sight within the actor's view distance.
2. **Revelation.** The point is lit by a light that can itself see it, or falls
   within a dark vision radius.

The polygon comes from an angular sweep over wall segments, with rays nudged
either side of each corner so sight slips past a corner onto the wall behind.

The same polygon then feeds:

- `ShadowOverlay`, which paints everything outside it black,
- `Concealable`, which **hides entity nodes** rather than darkening them,
- `ExploredMap`, which records only where the actor genuinely had sight.

Occluding geometry has one source. `WallGeometry.build()` takes a list of
rectangles and produces the collision body, the `LightOccluder2D` and the
occlusion segments together, so a wall cannot block movement while letting the
sweep run through it.

`CanvasModulate` is pure black rather than a dark tint. A tint reveals room
shape everywhere the player has line of sight, which is the ambient lighting the
brief forbids. The only concession is `VisionProfile.personal_glow_radius`, a
faint light a few pixels wider than the body, which the art direction permits
and immediately limits.

## Consequences

- What is painted black and what the game refuses to reveal are the same region
  by construction, not by two systems agreeing.
- Entities the player cannot see are hidden nodes. This is the client half only.
  Once the authoritative server exists it must also refuse to send them, because
  anything the client is told can be recovered whatever it chooses to draw.
- `ExploredMap` stores cell coordinates and nothing else, so map memory cannot
  leak live enemies, loot or traps. That is structural rather than a matter of
  discipline.
- Special vision is data, not a special case. The Eye of Cthulhu raises
  `dark_vision_radius`; light sensitivity is already carried on the profile for
  Phase 7 to use as its drawback.
- The sweep is the most expensive thing in the frame, so it is rebuilt only when
  the viewer moves at least a pixel or the geometry or lights change, and
  segments are culled to the view radius first.

## Rejected: boolean clipping for the shadow mask

The overlay first cut the visibility polygon out of the screen rectangle with
`Geometry2D.clip_polygons`. That returns the cut out region as a second,
reverse wound polygon, and drawing every returned piece filled the visible area
straight back in. The result was a completely black screen while every
visibility test passed, which is exactly the rendering-versus-logic divergence
this decision exists to prevent.

The overlay now builds a ring of quads instead: the polygon is star shaped
around the viewer and sorted by angle, so each neighbouring vertex pair defines
a wedge that is extended outward past the screen. No boolean operations, and no
winding rules to get wrong. The overlay also sets `light_mask = 0`, or the black
wedges sit inside the torch radius and glow orange.
