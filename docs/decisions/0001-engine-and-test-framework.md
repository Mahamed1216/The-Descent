# 0001: Godot 4.7.1 with GdUnit4 6.2.1

Date: 2026-09-15
Status: Accepted

## Context

`CLAUDE.md` requires Godot 4.x with GDScript, GdUnit4 for tests and GDScript
Toolkit for formatting. `CLAUDE_REPO_RULES.md` requires exactly one test
framework. The engine was not installed on the development machine, so a
version had to be chosen rather than inherited.

Godot 4.7.2 was the newest stable release available. GdUnit4 6.2.1, the version
vendored into `game/addons/`, lists compatibility through Godot 4.7.1 only.

## Decision

Pin Godot **4.7.1 stable, standard build** (not .NET, since the project uses
GDScript only). Vendor it in `tools/godot/`, which is git ignored, and resolve
it through `GODOT_BIN`, then `tools/godot/`, then `PATH`.

The engine archive was verified against the official `SHA512-SUMS.txt` published
with the release before extraction.

## Consequences

- The engine stays inside the version matrix GdUnit4 is tested against.
- Upgrading Godot past 4.7.1 requires upgrading GdUnit4 in the same change.
- The engine binary is not committed, so a clean clone needs one of the three
  resolution paths in `docs/DEVELOPMENT.md`.
- GUT is not used. There is one test framework.
