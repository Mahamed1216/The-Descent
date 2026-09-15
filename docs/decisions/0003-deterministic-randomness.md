# 0003: Seeded randomness through DeterministicRng

Date: 2026-09-15
Status: Accepted

## Context

Engineering rule 6 requires deterministic random seeds for procedural
generation tests, and the roadmap requires one hundred generated seeds to pass
connectivity and extraction reachability tests in Phase 3. Every run must also
record its seed so a reported bug can be reproduced.

Godot's global `randi()`, `randf()` and `Array.shuffle()` all draw from one
shared generator. Any call from unrelated code shifts every later draw, so a
test that passes today fails when an unrelated system starts rolling numbers.

## Decision

Add `DeterministicRng`, a seeded wrapper that all gameplay randomness must use.
Global random functions are forbidden in gameplay code.

Systems take a **named derived stream** rather than sharing one generator:

```gdscript
var layout_rng := RunState.rng_for_floor("layout")
var loot_rng := RunState.rng_for_floor("loot")
```

Stream names are hashed with FNV-1a 64, implemented in the project rather than
using the engine's `hash()`, because `hash()` carries no cross-version
stability guarantee and recorded seeds must keep regenerating the same floor
after an engine upgrade.

`DeterministicRng.shuffle()` implements Fisher-Yates against the instance
generator, because `Array.shuffle()` would silently use the global one.

## Consequences

- Drawing loot cannot change the dungeon layout, and vice versa. This is
  asserted in `deterministic_rng_test.gd`.
- Per-floor streams make each floor of a run independently reproducible.
- The FNV-1a output is pinned by a hard coded expectation in the test suite, so
  a refactor cannot quietly change every existing seed.
- Generator state is serialisable, so a sequence can resume after save and load.
