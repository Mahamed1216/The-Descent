# 0005: Player rules live outside the scene

Date: 2026-09-15
Status: Accepted

## Context

`CLAUDE.md` requires domain logic to be separated from scenes and presentation,
and requires critical formulas to be unit testable without loading full scenes.
The roadmap requires stamina rules to have unit tests and movement to stay
deliberate at stable frame rates.

A `CharacterBody2D` script that owns its own movement maths can only be tested
by instantiating a scene, stepping the physics server and inferring the rules
from observed positions. That is slow, and it tests the wiring rather than the
rule.

## Decision

Every player rule lives in `src/domain/player/` as a plain `RefCounted` or
`Resource` with no scene tree dependency:

| Class | Responsibility |
|---|---|
| `MovementProfile` | Locomotion tuning data |
| `StaminaProfile` | Stamina tuning data |
| `StaminaPool` | Spending, delay, regeneration, exhaustion |
| `MovementSolver` | Velocity integration, sprint, encumbrance, dodge decay |
| `Facing` | Eight direction facing with hysteresis |
| `InteractionSelector` | Which nearby object is being targeted |

`player.gd` only reads input, calls these, and moves the body.

Movement integrates exponentially:

```gdscript
velocity = target + (velocity - target) * exp(-rate * delta)
```

Because `exp(-r*a) * exp(-r*b) == exp(-r*(a+b))`, two half steps land exactly
where one whole step would. `velocity += acceleration * delta` does not have
that property and makes the game subtly faster or slower with frame rate.

Facing is tracked separately from velocity, and uses angular hysteresis so
input sitting on a sector boundary does not flicker the sprite between two
diagonals.

## Consequences

- Stamina and movement are asserted directly, including a test that simulates
  the same second at 60 and 240 fps and compares the results.
- Phase 4 combat reuses `StaminaPool` for attack and block costs without
  touching the controller, and reads `is_dodging()` for invulnerability frames.
- Heavy and light armour become different `MovementProfile` and
  `StaminaProfile` resources rather than branches in the controller, which is
  what the design bible's armour identities need.
- `carried_load_ratio` is a controller property today. Phase 5 inventory drives
  it; the curve and the overload penalty are already implemented and tested.
- Interaction targeting blends distance with facing, so standing between a door
  and a chest opens the one being faced rather than whichever is a pixel nearer.
