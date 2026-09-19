# 0002: 320x180 internal resolution with integer scaling

Date: 2026-09-15
Status: Superseded by [0009](0009-480x270-and-doubled-world-scale.md) and then [0011](0011-960x540-and-a-character-worth-sixty-four-pixels.md) for the resolution; the scaling settings stand.

## Context

`docs/ART_DIRECTION.md` requires one internal pixel resolution held consistent
across sprites, tiles, effects and UI, with nearest neighbour filtering and
integer scaling, and forbids mixed pixel densities and smooth vector UI sitting
beside coarse sprites.

## Decision

Use an internal viewport of **320x180** with:

- `display/window/stretch/mode = "viewport"`
- `display/window/stretch/scale_mode = "integer"`
- `display/window/stretch/aspect = "keep"`
- `rendering/textures/canvas_textures/default_texture_filter = 0` (nearest)
- `rendering/environment/defaults/default_clear_color = black`

The default window is 1280x720, an exact 4x scale. 1920x1080 is an exact 6x
scale.

At a 16 pixel tile this shows roughly 20 by 11 tiles, which keeps a room
readable while still letting a corridor run out of sight.

`viewport` stretch mode was chosen over `canvas_items` specifically because it
forces the UI onto the same pixel grid as the world. That is the behaviour the
art direction asks for.

## Consequences

- UI must be built from pixel assets and a pixel font. Vector-crisp text is not
  available, by design.
- Changing the internal resolution later invalidates every asset's scale, so it
  is treated as a locked decision.
- `game/tests/unit/project_config_test.gd` asserts each of these settings, so a
  regression fails the test run rather than shipping.
