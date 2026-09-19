# 0009: 480x270 internal resolution and a doubled world scale

Date: 2026-09-17
Status: Superseded by [0011](0011-960x540-and-a-character-worth-sixty-four-pixels.md).
Superseded the resolution in [0002](0002-pixel-resolution-and-scaling.md).

## Context

The owner asked for the game to look like the pixel art in `art_reference/`
before Phase 8. Those references draw characters about 32 pixels tall on a 16
pixel stone grid, with a character standing roughly an eighth of a room high.

At 320x180 with the Phase 3 rooms (192x144) a 32 pixel character would be a
fifth of a room tall and would fill a sixth of the screen height. Matching the
references needed both more pixels on screen and a larger world.

A style prototype of one room at the new scale was approved by the owner on
2026-09-17, together with these decisions:

- walls 32 pixels thick, so a wall face is two tiles tall on screen;
- unlit rooms stay pure black, as `CLAUDE.md` requires, with the references'
  dim blue look reserved for dark vision;
- torchlight coloured (1.0, 0.72, 0.48), measured against the references' lit
  floor.

## Decision

Use an internal viewport of **480x270**, keeping every other setting from 0002:
viewport stretch, integer scaling, kept aspect, nearest filtering and a black
clear colour. The default window is 1440x810, an exact 3x scale; 1920x1080 is a
4x scale.

Double every length in the world: rooms, walls, doors, template points, speeds,
reach, knockback, collision and sensor shapes, sight and hearing ranges, noise
loudness, view distance, light radii and placeholder drawing. Areas quadruple.
Durations, rates, stamina, damage, stagger and currency do not change.

The resources and entity scenes were rewritten by `game/tools/migrate_world_scale.gd`,
which printed every value it changed. Constants in scripts were changed by hand
in the same change.

Walls reach their final 32 pixel thickness in the art pass tileset step rather
than here, so that this change is a pure doubling whose effect on play can be
checked on its own.

## Consequences

- A room is 384x288 and the screen shows about one room's width, as in the
  references.
- `game/tests/unit/world_scale_invariants_test.gd` checks the relationships that
  cross files, where a missed value would change how the game plays without any
  single test noticing: sensors reach the ranges they serve, torches are smaller
  than rooms, a sprint is still heard through a wall and a walk is not.
- Interface layouts built for 320x180 still work at 480x270 but no longer fill
  the screen. They are rebuilt in the art pass interface step.
- `game/tests/unit/project_config_test.gd` asserts the new resolution.
