# 0011: 960x540 internal resolution, and a character worth 64 pixels

Date: 2026-09-19
Status: Accepted. Supersedes [0009](0009-480x270-and-doubled-world-scale.md) and
the resolution in [0002](0002-pixel-resolution-and-scaling.md).

## Context

The owner's note on the art pass was that the characters were "blurry and super
pixelated" and needed to be more defined.

The sprite pipeline was not the limit. It had been rebuilt the day before with
median block sampling, banded shade selection, despeckling and a lit rim, and the
delver did get sharper. What was left was arithmetic. A character was 32 pixels
tall because 0009 fixed a 16 pixel floor grid in a 480x270 frame, and at that
size the strips in `art_review/strips*` were being reduced about nineteen times.
There is no way to give a character more pixels without giving the world more
pixels.

0002 warned that "changing the internal resolution later invalidates every
asset's scale, so it is treated as a locked decision". This is the second time it
has moved. It should be the last, and this record says so: the next change of
this kind would cost the same repaint again, and there is no remaining argument
for it, because at 64 pixels a character is no longer the thing that limits how
defined it looks.

## Decision

Use an internal viewport of **960x540**, keeping every other setting from 0002:
viewport stretch, integer scaling, kept aspect, nearest filtering and a black
clear colour. The default window is 1920x1080, an exact 2x scale; 2880x1620 is 3x.

Double every length in the world again, on exactly the terms 0009 set, and leave
durations, rates, stamina, damage, stagger and currency alone. Areas quadruple.
Tiles become 32 pixels, walls 64, doors 128, a room 768x576, and a character 64.

**The screen still shows about thirty tiles by seventeen, so the framing the
owner approved in the 0009 prototype is unchanged. Only the density rises.**

Environment and interface art is **re-authored at the new density, not scaled**.
A 2x scale would have kept every shape and turned each stroke into a 2x2 block,
which is coarser on screen than before and is the mixed-density failure
`ART_DIRECTION.md` names. So `TilePainter`, `PropPainter`, `FixturePainter`,
`ItemPainter` and the font were redrawn. The characters were free: the same
strips reprocessed at doubled heights, now reduced about nine times instead of
nineteen.

## Consequences

- A character is 64 pixels tall, four times the pixels of 0009, and the work
  from the 2026-09-18 pipeline rebuild pays off much harder at that size.
- `game/tools/migrate_world_scale.gd` ran a second time, over 237 resource
  values. It only knows the rules it is given, so five classes of value authored
  since 0009 had to be added first or they would have been silently left at half
  scale. **Audit the resource classes against it before a third run**, if there
  ever is one.
- **Godot clamps an out-of-range exported value silently on load.** Eight world
  lengths would have overflowed their `@export_range` maxima and quietly become
  different numbers with no error. Every range on a world length was widened
  before anything was migrated. This is the trap in a scale change, not the
  arithmetic.
- The font moved from 5x8 to 10x16 and no longer fits in one file under the
  1000 line lint limit, so the letters live in `GlyphMarks`, `GlyphCapitals` and
  `GlyphLowercase`, split along the three runs `GlyphPainter.ORDER` already had.
- The inventory and hub screens were laid out for 960x540. 0009 left them at
  320x180 and said the art pass would rebuild them; this is where that happened.
- Capture tools carry world positions of their own, and doubling their viewport
  constants is not enough. Five of them were still placing loot, enemies and
  probes at half scale after the first pass over them.
- `world_scale_invariants_test.gd` still holds the cross-file relationships, and
  `project_config_test.gd` asserts 960x540.
- A room's tile count does not change: the cell and the tile doubled together, so
  a room is 24x18 tiles either way. Floor cost grows with the room count
  (see the bible's floor size constraint), not with this change.
