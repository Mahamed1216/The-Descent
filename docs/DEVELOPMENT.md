# Development

Practical commands for working on The Descent. Read `CLAUDE.md` and the rest of
`docs/` first; this file only covers tooling.

## Requirements

| Tool | Version used | Notes |
|---|---|---|
| Godot | 4.7.1 stable, standard (not .NET) | Vendored in `tools/godot/`, git ignored |
| GdUnit4 | 6.2.1 | Vendored in `game/addons/gdUnit4/` |
| gdtoolkit | `gdformat` / `gdlint` | In `The_Descent_Repo_Setup/.venv/` |
| Git | any recent | |
| Node.js | LTS | Not needed until the backend milestone |

Godot 4.7.1 is pinned because GdUnit4 6.2.1 lists compatibility through 4.7.1.
Do not upgrade the engine past the GdUnit4 compatibility table without
upgrading GdUnit4 in the same change.

### Getting Godot

The engine is not committed. Either:

- set `GODOT_BIN` to an existing Godot 4.7.1 executable, or
- place a build in `tools/godot/` (the scripts pick up `Godot_v*_console.exe`), or
- put `godot` on `PATH`.

The scripts resolve it in that order.

## Commands

Run all of these from the repository root.

```powershell
# Run every test suite headlessly. This is the deterministic test command.
.\scripts\run_tests.ps1

# Run one suite or one directory.
.\scripts\run_tests.ps1 -Path res://tests/unit/deterministic_rng_test.gd

# Format every GDScript file in place.
.\scripts\format.ps1

# Fail instead of rewriting. Use this in CI and before committing.
.\scripts\format.ps1 -Check

# Lint every GDScript file.
.\scripts\lint.ps1
```

Open the editor with the vendored engine:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64.exe --path game
```

Regenerate the input map after changing a binding, then commit `project.godot`:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/setup_input_map.gd
```

Bindings are defined in `game/tools/setup_input_map.gd` and written through the
engine, so key codes always match Godot's `Key` enum rather than hand-copied
numbers.

## Determinism

Tests must pass on any machine, in any order, at any frame rate.

- Never call the global `randi()`, `randf()` or `Array.shuffle()` in gameplay
  code. They draw from the engine's global generator and destroy
  reproducibility.
- Take a generator from `RunState.rng_for("name")` or
  `RunState.rng_for_floor("name")` instead. Each named stream is independent,
  so rolling loot cannot shift the dungeon layout.
- `DeterministicRng` hashes stream names with an FNV-1a implementation defined
  in the project, not with the engine's `hash()`, so a recorded run seed keeps
  regenerating the same floor across engine upgrades.
- Every run records its seed. Reproduce a reported bug by starting a run with
  the same seed.

## Test layout

```
game/tests/unit/          domain logic with no scene tree dependency
game/tests/integration/   scenes, autoloads and services working together
```

Test suites extend `GdUnitTestSuite` and are named `*_test.gd`.

Autoloads live for the whole session. When monitoring their signals, pass
`false` as the second argument to `monitor_signals`, otherwise GdUnit4 frees the
autoload at the end of the test and every later suite crashes:

```gdscript
var monitor: Object = monitor_signals(RunState, false)
```

The runner prints an expected `Remote Debugger: Unable to connect` line. The
test command intentionally points Godot's debugger at an unbound port so a
parse error fails the run instead of dropping into an interactive debugger
prompt that would hang CI.

## Simulating input in tests

GdUnit4 has three key helpers and they are easy to confuse:

| Call | Behaviour |
|---|---|
| `simulate_key_press(key)` | Presses and **holds** |
| `simulate_key_release(key)` | Releases |
| `simulate_key_pressed(key)` | A **tap**: press, one frame, release |

Use `simulate_key_press` to test held movement. `simulate_key_pressed` looks
like the right call and is not, and there is no `simulate_key_released`. Mouse
follows the same pattern: `simulate_mouse_button_press` holds,
`simulate_mouse_button_pressed` taps.

**Only one `scene_runner` may be live per test.** Creating a second one stops
the first being driven, and the symptom is silent: an action simply never
happens, and the rest of the suite is abandoned without being reported as
skipped. Two tests were found passing for the wrong reason this way. To compare
two configurations, use one runner and change the thing under test partway
through, which isolates the variable better anyway.

## Development scenes

`res://src/scenes/sandbox/sandbox.tscn` is a Phase 1 test bed for movement,
collision, stamina, dodging, facing and interaction. Reach it by launching the
game and pressing any key at the boot screen, or run it directly:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64.exe --path game `
    res://src/scenes/sandbox/sandbox.tscn
```

It is fully lit **on purpose** and is not how the game looks. Darkness is a
gameplay system and arrives in Phase 2.

## Verifying darkness

Darkness has a failure mode the test suite cannot catch: the rules can be right
while the screen still shows something it should not, or shows nothing at all.
A boolean clipping bug once produced a completely black screen while every
visibility test passed.

Capture the acceptance conditions as images:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_darkness.tscn -- --output-dir=<folder>
```

This writes seven frames: torch lit and out, an unlit and then lit adjacent
room, a closed and then open door with a brazier burning behind it, and a long
corridor. Run it after any change to the visibility, lighting or overlay code.

It is a scene rather than a `--script` entry point because Godot does not start
autoloads for `--script`, so `Log` would be missing and every scene that uses it
would fail to compile. It must also run windowed: a headless process renders
nothing to capture.

Press F3 in the sandbox for the live debug view: visibility polygon, registered
occluder segments, light radii, explored cells, and which entities are currently
concealed. A wall that was never registered shows up there as a missing red
line. The overlay removes itself from non-debug builds, because a key that
reveals the level is a cheat once multiplayer exists.

## Looking at generated floors

Procedural generation fails in ways a test does not describe well: a floor can
satisfy every rule and still read as a mess. Capture one:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_floor.tscn -- --output-dir=<folder> --seed=1234
```

This writes the entrance in the dark, the entrance with a torch, the extraction
chamber, and a pulled back fully lit overview for judging the layout.

In game, F5 rerolls the floor and F3 shows the visibility debug view.

Every floor records the run seed on screen. A misbehaving floor is reproduced
exactly by starting a run with that number, which is why nothing in generation
may touch an unseeded random source.

## Secrets

`.env` is git ignored. `.env.example` is the committed template and must never
hold a real value. No private key, deployer key, treasury key or seed phrase
belongs in this repository, in the Godot client, or in a prompt.
