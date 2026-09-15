# 0008: Enemies know only what they have perceived

Date: 2026-09-15
Status: Accepted

## Context

The Phase 4 acceptance criterion is that a player can fight, disengage through a
door, and use darkness "without enemies receiving impossible information".

An enemy that reads `player.global_position` satisfies every other requirement
and fails this one completely, and no amount of care keeps that out: it is one
convenient line away at all times, and it looks correct while playing until the
moment a player tries to hide.

## Decision

`Enemy` holds no reference to the player for the purpose of deciding anything.
It holds an `EnemyPerception`.

A candidate position is passed **into** `EnemyPerception.sense()`, which decides
from range, facing cone, line of sight and light whether the creature is allowed
to know it. Every AI decision then reads only:

- `get_last_known_position()` — stale by design
- `is_target_visible()`
- `get_awareness()`

The field holding the player is named `_sense_candidate`, and nothing outside
`_sense()` may read it. Movement steers at the last known position, so a
creature walks to where it last *knew* you were.

Hearing records the position of the **noise**, never of what made it. A noise is
a snapshot of a place and a moment, which is what makes moving after making one
work.

Two things deliberately bypass perception, because neither is knowledge:

- A swing lands on whatever is physically in front of the creature, found by an
  attack sensor. "Did that connect" is a physical question.
- Being struck tells a creature the direction the blow came from.

### Sight is cheap, and identical to the player's

`VisionField` builds a whole visibility polygon and is right for the player,
whose entire screen depends on it. `Sight.can_see()` answers one point with four
tests and no sweep. A floor holds around 510 occlusion segments, so one query is
about 510 ray-segment tests; ten creatures at 10 Hz on staggered ticks is
negligible, while ten polygons per frame would not be.

The four rules match the player's exactly. A creature that could see something a
player cannot would be receiving impossible information by definition, and
`test_a_creature_sees_what_the_player_would_see` asserts the two agree.

## Consequences

- Breaking line of sight, shutting a door and putting out a torch all work, and
  are tested by name.
- Creatures sweep their gaze slowly while idle. A creature that never looked
  around would be a permanent blind spot to walk past forever.
- Dark sight is a short radius rather than zero, so darkness hides a player
  without making them untouchable. Standing still while a creature investigates
  your last known position gets you found, which is correct.
- This is the client half only. Phase 11 multiplayer needs the authoritative
  server to refuse to *send* what a player cannot see, because anything a client
  is told can be recovered whatever it chooses to draw.

## Eye glints, and three ways they failed silently

The owner approved a faint eye glint for a creature that is alerted, close, and
in the player's line of sight: presence without identity. Getting it on screen
took three fixes, each of which looked exactly like "not working":

1. A glint parented under the creature is hidden with it. Concealment hides the
   node outright and visibility is inherited; `top_level` detaches the transform
   but not visibility.
2. A glint in the world canvas is multiplied to black by the darkness, which is
   a `CanvasModulate` and applies to every item in its canvas regardless of
   lighting. It has to live on its own `CanvasLayer`, as the interface does.
3. An alerted creature closes on the player, walks into their personal glow, and
   is then simply lit — at which point the glint correctly suppresses itself.

None of these is catchable by assertion, which is why `capture_combat.tscn`
exists.
