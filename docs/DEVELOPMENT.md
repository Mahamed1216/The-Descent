# Development

Practical commands for working on The Descent. Read `CLAUDE.md` and the rest of
`docs/` first; this file only covers tooling.

## Requirements

| Tool | Version used | Notes |
|---|---|---|
| Godot | 4.7.1 stable, standard (not .NET) | Vendored in `tools/godot/`, git ignored |
| GdUnit4 | 6.2.1 | Vendored in `game/addons/gdUnit4/` |
| Netfox | 1.35.3 (MIT) | Vendored in `game/addons/netfox/` and `netfox.internals/`; online movement (decision 0053) |
| TwoVoIP | 6.5 (MIT; Opus, RNNoise and SpeexDSP under BSD) | Vendored in `game/addons/twovoip/`, Windows and Linux libraries only; voice (decision 0058). Not 6.6, which crashes the editor |
| gdtoolkit | `gdformat` / `gdlint` | In `The_Descent_Repo_Setup/.venv/` |
| Git | any recent | |
| Node.js | LTS | For the service, and to run instance servers and their smoke test |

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

The backend is a separate toolchain with its own script:

```powershell
# First time on a checkout: start PostgreSQL and Redis, install packages, test.
.\scripts\backend.ps1 -Up -Install

# Afterwards, just the checks.
.\scripts\backend.ps1

# CI mode: typecheck, formatting, tests.
.\scripts\backend.ps1 -Check

# Stop the databases again.
.\scripts\backend.ps1 -Down
```

## The backend

`services/game-api/` is the authoritative service: it owns identity, the stash,
the balance, the ledger, loot minting and extraction results. See
[decision 0012](decisions/0012-the-account-id-comes-from-the-session.md) for the
trust boundary and `services/game-api/README.md` for the layout.

One rule matters more than the rest of it put together:

> **The account id comes from the session, never from the request.**

There is no field anywhere in that API through which a player can name another
account. If you add an endpoint, it takes the account from `accountOf(request)`
behind `requireSession`, and every query it makes is scoped to that id.

Its tests run against a real PostgreSQL and a real Redis rather than fakes,
because half of what makes the service trustworthy is enforced by database
constraints and a fake would wave all of it through. `docker compose up -d` in
`services/game-api`, or `.\scripts\backend.ps1 -Up`, starts them on ports 55432
and 56379 — offset from the defaults so they never fight anything already
installed.

The game itself still runs and tests with no network at all. Player progression
is online-only, but `LocalEconomyProvider` stays for the test suite and for
offline development, which `CLAUDE.md` requires.

### Two suites worth running on their own

```bash
cd services/game-api
npm run test:cheat   # every attack, all of which must fail
npm run test:load    # k6 to 2,000 concurrent; needs k6 and a running service
```

`test/cheat.test.ts` is the acceptance criterion written out as attacks:
forging an account id, replaying a claim, claiming out of range, spending past
a balance, reading another account's stash. It is part of `npm test` as well,
but it is worth running alone after touching anything near the trust boundary,
because it reads as a list of what the service promises.

The load test is deliberately *not* part of `npm test`: it takes minutes and
needs a real server rather than an injected app. What it checks beyond latency
is that no balance drifts from its ledger under concurrent claims, which is the
correctness property that only appears under load.

`docs/THREAT_MODEL.md` says what all of this does and does not cover. The
short version: a modified client cannot touch another account, cannot make
currency or loot, and *can* still lie about the journey — claiming a container
it never walked to buys time, not value, and closing it needs the server-side
simulation that is Phase 11.

### Pointing the game at the server

The client is offline unless told otherwise:

```powershell
$env:DESCENT_API_URL = "http://127.0.0.1:8080"
.\tools\godot\Godot_v4.7.1-stable_win64.exe --path game
```

With nothing set, `GameApi.enabled` is false and nothing reaches the network —
which is how the whole test suite runs.

### Content the server needs

From Phase 9d the server decides what a container held, so it has to know what
items are. The Godot resources stay the single source of truth and are exported
to `shared/schemas/` as JSON, because a TypeScript service cannot read a
`.tres`:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/export_schemas.gd
```

Run that after changing an item, an affix, a rarity band, a loot table or a
floor config, and commit the result. `schema_export_test.gd` compares the
checked-in files against a fresh export and fails if they disagree — the same
arrangement as the painter tests and their atlases. Forgetting to re-export is
then a failing test rather than a server quietly dropping the wrong item into
somebody's bag.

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

**Tests and tools never touch a player's saves.** The suite writes, corrupts and
deletes saves on purpose, and the hub capture resets the profile to show an empty
stash. Both used to do it in `user://saves`, the folder the game plays from, so every
full run wiped the stash of whoever had been playing the build on the same machine.
`SaveService` now uses `user://test_saves` whenever the process was started by
GdUnit or with a scene under `res://tools/`, and `save_service_test.gd` holds it
there. So does the game itself played by scripted steps (`--steps=`, as the instance
smoke plays it), which would otherwise mark the first lessons told in the player's own
settings (decision 0060).

A new `class_name` is invisible to the test runner until the project is scanned,
because global class names live in `game/.godot/global_script_class_cache.cfg`
and headless test runs do not rebuild it. The symptom is
`Parse Error: Could not find type "X" in the current scope` for a class that
plainly exists. Rescan after adding one:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game --import
```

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

**`simulate_frames` advances idle frames, not physics frames.** Movement,
guarding, swings and footsteps are all decided in `_physics_process`, and the
two do not run at a fixed ratio, so a short fixed wait such as
`simulate_frames(4)` can contain no physics tick at all when the machine is
busy. The symptom is a test that passes alone and fails roughly one full suite
run in five. Wait for the state instead of for a frame count:

```gdscript
await _until(runner, func() -> bool: return not player.is_guarding())
```

A bounded wait is not a weaker assertion. A state that never arrives still
fails; it just stops failing at random.

## Looking at all of it at once

Twelve capture scenes cover the game between them. Running them one at a time is
how a detail gets checked; running them together is how an inconsistency gets
found, because a thing that looks right in its own capture can still be the only
thing on the screen drawn in a different material.

```powershell
.\scripts\capture_all.ps1                    # everything, into art_review\pass_<date>
.\scripts\capture_all.ps1 -Only darkness     # one scene
.\scripts\capture_all.ps1 -Seed 4242         # a different floor
```

A hundred and eleven images on the default seed, in the order the game is: the menu it opens on and each of its
panels, the floor you stand on, what hides it, the rooms it is made of, what lives
there, the characters and their models in every pose, what you carry, the hub and its quartermaster, the organ bench,
what the interface tells the player on the floor (the torch in the hand from four
sides, names over loot, the prompt, a locked door answering, the map, an item's
description, gold and a crate, the crate broken open, and a climb up a rope), and the
floor drawn in 3D (the darkness rules again, a creature's health bar and a lock on to it,
furniture before and after it is searched, each kind of candle lit with the torch out, a
shield carried and raised, and the menu Escape opens with the question abandoning asks).
The seed is fixed by default so two passes can be laid side by side.

**Every capture must run windowed.** A headless Godot renders nothing, so a headless
capture writes black PNGs and reports success. The script never passes `--headless`
and neither should you; it checks that each scene actually wrote something and fails
if one did not.

This is also the pass that catches what single captures cannot. The one it caught
first: a third of the images came from the sandbox, which was still labelled in the
engine's default vector font after every other screen had been repainted.

## Development scenes

`res://src/scenes/sandbox/sandbox.tscn` is a Phase 1 test bed for movement,
collision, stamina, dodging, facing and interaction. Reach it by launching the
game and pressing any key at the boot screen, or run it directly:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64.exe --path game `
    res://src/scenes/sandbox/sandbox.tscn
```

It is **not** how the game looks, on purpose. Its walls are thin placeholder
rectangles off the tile grid, because it exists to exercise movement, darkness
and interaction rules in a room shaped for them. Generated floors are drawn with
the painted tileset; judge the look there or in `tools/art/prototype_room.tscn`.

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

## The 3D view

Floors are drawn in real time 3D; see
[decision 0020](decisions/0020-the-floor-is-drawn-in-3d.md). The game itself is still
played on its 2D plane, which goes on running underneath and is simply not drawn.
`src/scenes/world3d/` draws it: `WorldView` builds and follows everything, `Architecture`
builds the stone, `DoorView`, `LightView` and `CardView` stand in for doors, lights and
everything else, and `VisionMask` carries the darkness. The pure pieces are in
`src/domain/world3d/`, the shaders in `assets/shaders/world/`, and the surfaces in
`assets/materials/`.

**Switching views.** `descent/view/world_3d` in `project.godot` chooses the view. The
test runner always draws in 2D unless a test sets `WorldView.forced = 1`, and resets it
to `-1` after.

**Looking at it.** Capture the 3D view at each darkness rule, and measure the lit room
behind a shut door:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_world3d.tscn -- --output-dir=<folder> --seed=1234
```

It prints the brightness of the far room just past the doorway with the door shut and
open. Shut must read 0.0000. The interface captures draw the 3D view too, since they
load a real floor.

**Painting surfaces.** `MaterialPainter` paints every surface in code:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_materials.gd
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game --import
```

`-- --only=flagstone` paints one. Their `.import` files keep mipmaps on; a texture
imported without them shimmers as the camera moves.

**Measuring.** `measure_render_cost.tscn` takes `--view=2d` to time the same floor in
2D. On the Iris Xe it was built on, standing still, a 3D frame costs about 10.6 ms.

**Furniture is modelled** ([decision 0023](decisions/0023-furniture-is-modelled-in-code.md)).
`PropModels` (`src/domain/world3d/`) builds a model for each painted kind it knows, from
boxes and turned shapes made by `ModelMeshes`, in metres, standing on the spot its painting
stands on: the middle of the front edge of a prop's footprint, reaching back north, and the
middle of a brazier's foot. `CardView` shows a picture whose painted kind has a model as that
model, so the broken crate, the opened tomb and the emptied urn are models of their own and
swap exactly when the 2D art does.

To model another kind:

1. Give it a recipe at the real thing's size, in the class for its sort: `PropModels`
   for the first set, `FurnitureModels` for furniture, `HungModels` for what hangs on a
   wall (built with its back at z nought, facing south; the view hangs it on the nearest
   wall face, `WallFaces`), `HeldModels` for what is held (built standing on its foot,
   with its `height`, `grip` and `carry`; the view stands it in the hand the card shows,
   or puts it in the hand of a model), `RemainsModels` for what lies on the floor and
   `LootModels` for loot, gold and keys (both built lying, centred on the anchor; an item
   is named by its id), and `FixtureModels` for the trap plates and the gate. Add it to
   that class's kinds. Use the finishes `WorldMaterials.FINISH` lists; a new one is painted by
   `MaterialPainter` and written by `tools/art/paint_materials.gd`, and its `.import`
   files need `mipmaps/generate=true`.
2. Model every state its picture can change to: a prop's `spent_art` is a kind too.
   `prop_models_test.gd` fails otherwise.
3. Anything with fire in it lists where each fire burns in `PropModel.flames`, in the order
   the 2D world draws its flames, and how wide in `flame_width`. A lightable prop's fires
   are its definition's flame points (`PropModels.flame_point`); the test holds them to the
   definition and to the height its light burns at.
4. Look at it in `capture_world3d.tscn` lit and unlit, and in front of and behind the
   player.

What models do and do not do:

- **No shadows.** A prop blocks no light in the game, so it darkens no floor in the
  picture. A brazier's own bowl a hand under its light blacked out its room.
- **Wrapped light.** They are drawn with `prop.gdshader`, the stone's surface lit with the
  light wrapped round each face, so a coffin lid at a grazing angle or a statue's back to a
  torch still reads. Its highlight is kept faint: a highlight is not darkened by colour, and
  soot under a fire glared white.
- **Never cut away**, and blacked out by the mask like every surface.
- **Coals glow** while the thing draws a flame, and a lantern's glass while its light
  burns (`PropModel.embers`).
- **Held models are placed to match the card, not the room**: where the camera sees the
  hand on the leaning card, on the upright plane the card is depth tested at, scaled to
  the card. A loose torch or shield lying on the floor stays a picture.

**The cast are rigged models** ([decision 0024](decisions/0024-the-cast-are-rigged-models.md)).
`CardView` draws an actor whose sheet has a model as a `CharacterView` instead of its card,
reading the pose, facing, speed, swing and equipment from the 2D world. To bring in a
character, or a new clip for one:

1. Generate it with Higgsfield from its approved views: `multi_image_to_3d` with texturing,
   PBR, rigging, the A-pose and `rigging_height_meters` at its height in the game (its
   silhouette at 32 pixels to the metre). Each further clip is `3d_rigging` of the base
   model's GLB link (not its job id) with that clip's `animation_action_id`. Choose clips by
   their previews, not their names, and put the files in
   `art_review/_fullres/models/<id>/` named for the pose: `idle.glb` (the base), `walk`,
   `attack`, `block`, `guard`, `hit`, `death`. That folder is not committed.
2. Build and import it:

   ```powershell
   .\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
       --script res://tools/art/build_character.gd -- --id=<id> `
       --source="<repo>/art_review/_fullres/models/<id>"
   .\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game --import
   ```

   It reports, for every clip, how far its rigging's skeleton rests from the model's (it
   retargets whatever it finds), its ground speed, when its blow lands and when its guard
   holds. A walk's ground speed should be near the character's speed in the game; a walk
   played much faster than its own pace scurries.
3. Add its height to `CharacterModels.HEIGHTS`, and to `CharacterModels.CARRIED` anything it
   carries that the generator dropped: an A-pose loses what the views had in hand. Gear is
   built in `HeldModels` with a `grip` and a `carry`.
4. Look at every pose, windowed (`.\scripts\capture_all.ps1 -Only cast` does the same):

   ```powershell
   .\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
       res://tools/capture_cast.tscn -- --output-dir=<folder> [--id=<id>]
   ```

   and in the floor with `capture_world3d.tscn`.

What models do and do not do: they throw no shadow, they are made through
`WorldMaterials.character`, they hide with the actor that hides itself and are masked where
they stand otherwise, and they stand at their real size. Anything placed over a creature's
head goes through `WorldView.drawn_height`, which knows a model reads shorter than its card.

Rules for anything added to the 3D view:

- **Every material reads the mask.** Make them through `WorldMaterials`, never
  directly: a material that does not read `vision.gdshaderinc` shows what the player
  cannot see.
- **No other light.** No sky, no ambient, no directional light. A light is a
  `LightView` of a [Torch], which keeps its range to the torch's radius, or the
  viewer's own glow and dark sight.
- **What hides itself hides through [Concealable].** Its cards are drawn only while its
  2D nodes are visible.
- **Stone is cut away where it hides floor in sight**, never in a shadow pass. Ground
  and furniture set `cut_away` off.
- **Furniture throws no shadow** and is made through `WorldMaterials.prop`.
- **A 3D light may stand off its game light only by reaching that much less far**, so
  everything it lights lies inside the game light's reach (`LightView.burns_over`).
- **Cards are kept up to date only near the camera.** Kept for a whole floor, they cost
  18 ms a frame.

## Looking at generated floors

Procedural generation fails in ways a test does not describe well: a floor can
satisfy every rule and still read as a mess. Capture one:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_floor.tscn -- --output-dir=<folder> --seed=1234
```

This writes the entrance in the dark, the entrance with a torch, a lit room with
its torch out, a corridor sconce when the floor has one, the extraction chamber,
the player behind and then in front of the tallest blocking prop, and a pulled
back, fully lit overview for judging the layout.

In game, F5 rerolls the floor and F3 shows the visibility debug view.

Every floor records the run seed on screen. A misbehaving floor is reproduced
exactly by starting a run with that number, which is why nothing in generation
may touch an unseeded random source.

## Looking at creatures and combat

An eye glint has three separate ways to fail that all look identical to
"working": parented under a hidden node, multiplied to black by the
`CanvasModulate`, or simply lit because the alerted creature charged into the
player's own glow. None of them is visible to an assertion.

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_combat.tscn -- --output-dir=<folder>
```

This writes the three creature variants side by side, a swing, the same
creatures unalerted in darkness, alerted with their eyes showing, and the scene
relit.

## Looking at items and the pack

The inventory screen is the project's first interface, and interface bugs are
exactly the kind that render wrong while asserting correctly: cells drawn a
pixel out, a worn column past the right edge, or text the same colour as what is
behind it.

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_items.tscn -- --output-dir=<folder>
```

This writes loot on the floor in every rarity colour, the same loot in darkness,
an urn searched and scattered, and the pack with a few things in it, fully
equipped, and overloaded.

Loot obeys the darkness rule like everything else: an item in an unlit room is
hidden, not dimmed, so `02_loot_in_the_dark.png` should show nothing at all.

## Looking at the hub

The second interface, and the one with the most competing for the screen: a stash
grid, a bag grid, a safe box, a balance and a weight readout.

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_hub.tscn -- --output-dir=<folder>
```

This writes an empty stash, a stocked one in a spread of rarity colours, a bag
packed for a run, and an overpacked one.

Judge colour differences with a test rather than by eye. The overload warning on
the weight readout is genuinely applied and is genuinely hard to see in a scaled
screenshot, which is a good reason to assert `get_theme_color("font_color")`
rather than squint at a PNG.

## Looking at an organ

An organ changes what the player can see, and darkness is the system where a
passing test has repeatedly coexisted with a wrong screen.

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_organ.tscn -- --output-dir=<folder>
```

Four frames, the same two rooms seen twice: an unlit room with ordinary eyes and
with the Eye of Cthulhu, then a lit room the same way. The pairs are the whole
design, and comparing them is the only way to tell that both halves arrived.

There are two halves to seeing in the dark and they are easy to build only one
of. [VisionField] decides what the game will *admit* the player knows, which is
what stops entities being concealed; a [PointLight2D] is what actually *draws*
the room. Dark vision with only the first gives the player a black screen with
creatures standing in it. That is exactly what shipped the first time here, and
only the capture caught it.

The dark vision light is deliberately not registered as a `LightSource`. The
personal glow is, which is how a creature notices you standing in it; an organ
that did the same would light the player up for every skeleton in the room.

## Art tools

The art pass paints tiles by code onto a palette taken from `art_reference/`, so
a change to how something looks is a reviewable change to a script. Run each from
the repository root.

```powershell
# Extract the 32 colour palette from the pixel art references.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/extract_palette.gd

# Repaint the catacomb tileset. Required after any change to TilePainter:
# tile_painter_test.gd fails if the checked in PNG no longer matches.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_tiles.gd

# Repaint the props atlas. Required after any change to PropPainter, for the
# same reason: prop_painter_test.gd compares the checked in PNG.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_props.gd

# Repaint the fixtures: doors, braziers, sconces, urns, trap plates, the key, the
# gate and the stairs. fixture_painter_test.gd compares the checked in PNG.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_fixtures.gd

# Repaint the item icons, one per item in the catalogue.
# item_painter_test.gd compares the checked in PNG.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_items.gd

# Repaint the interface font. glyph_painter_test.gd compares the checked in PNG.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_glyphs.gd

# One room in the painted style under the real darkness system, in four light
# states. Windowed, because a headless process renders nothing.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/art/prototype_room.tscn -- --output-dir=<folder>
```

Tiles are painted fully lit and darkness is left to the lighting, so judge a tile
in a capture, never in the tileset PNG alone. Wall tops use
`assets/shaders/wall_light.gdshader`, which keeps them cold beside a torch as in
the references; wall faces and floors take a torch's full colour.

### Normal maps

Everything painted in the world is lit through a normal map, so a torch lights the
side of a stone or a body that faces it and leaves the far side dark. See
[decision 0016](decisions/0016-art-is-lit-through-normal-maps.md) for why, and for how
the light's falloff keeps flat floor lit exactly as the darkness rule says.

The maps are made from the checked-in art and checked in beside it as
`<name>_normal.png`. **Remake them after repainting the tiles, props or fixtures and
after processing a character**, then commit them; `relief_maps_test.gd` fails while
any map disagrees with its art:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_relief.gd

# Just one piece of art, by any part of its path.
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_relief.gd -- --only=characters
```

Rescan with `--import` when a map is new. `ReliefMaps` lists every map and how
each is made; how far an object rounds over and how much its painting stands out
are constants there.

Three rules keep the lighting honest, and each has bitten once:

- **Every light stands at a height.** A `PointLight2D` left at the engine's default
  height of zero skims the floor and lights nothing that faces out of the screen. A
  new light takes its texture, height and energy from `LightFalloff`, as `Torch` and
  the visibility controller's lights do.
- **Shapes drawn in code use `LitTexture.draw_flat_rect`, not `draw_rect`.** The
  light's texture is made for art with a normal map, and a plain `draw_rect` has none,
  so it comes out brighter towards the edge of a light than the floor beside it. The
  sandbox floor showed this as a bright ring.
- **Judge relief in a capture, never in the normal map.** A map can look right and
  still be lit from the wrong side; `Relief.encode` stores green up because that is
  what the engine was measured to read.

### Measuring what a frame costs

A capture's frame counter is no measure of anything: it renders a handful of frames
on a busy machine. To see what a change to lighting or art costs, time a real floor
with vsync off, before and after, on the same machine:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/measure_render_cost.tscn -- --seed=1234 --frames=400
```

It prints the mean and worst frame time at the entrance, in a lit room and at the
extraction chamber. A clean checkout of the previous commit in a `git worktree`,
imported once with `--import`, gives the "before".

The prototype room also measures whether light crosses a wall:
`-- --no-overlay --probe` prints the brightness on both sides of a lit wall pair,
and the far side must read 0.000.

**The visibility pass was the frame, on a 48 room floor, and is not any more.** It runs
every time the player moves two pixels, so its cost is the cost of walking. On 25
September 2026 the sight polygon alone took 116 ms a pass and the floor ran at about 19
frames a second walking. Measured on 29 September with
`tools/measure_visibility_cost.tscn`, which times each part of a pass at the entrance
and a loot point in each room, a few steps at each:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    res://tools/measure_visibility_cost.tscn -- --seed=1234 --places=16
```

| Part | Before | Now |
|---|---|---|
| The sight polygon | 138 ms | 6.8 ms |
| The whole field update | over 140 ms | 11.5 ms |
| Map memory, per pass it runs | 16 ms, 108 ms worst | 3 ms, and once every 16 px |

It also casts the polygon the old way beside the new one and prints how many differ: it
must say 0. Walking the floor with `measure_render_cost.tscn --walk` now runs at 63 to
96 frames a second on integrated graphics, depending on the quality setting.

What changed, all of it exact rather than approximate:

- **Walls in slices.** A ray can only hit a wall whose ends lie either side of it as the
  viewer sees them, so `VisibilityPolygon.sort_into_slices` sorts the walls into 360
  slices of the turn by the arc each spans, and a ray is tested against its own slice.
  Each slice is ordered nearest first, and a ray stops at the first wall that comes no
  nearer than the hit it already has, since no hit on a wall can be closer than the wall.
- **Lights keep what they can see.** `SightLines` is one point's walls, sorted that way.
  `VisionField` makes one per light and keeps it while the light stands still and the
  walls stay as they are, so deciding whether a point is lit is a line against a handful
  of walls, and it stops at the first light that lights it.
- **Walls in a grid.** `WallGrid` buckets the floor's walls once per change of walls, so
  finding the walls near a point is a few cells rather than two thousand measurements.
- **Wall reveal buckets its solids** per pass, so each end of a sight line asks only the
  solids in its own cell.
- **Map memory takes in what is in sight once every half cell** of movement, and on any
  door or light change, rather than on every two pixel step.

`tests/unit/sight_lines_test.gd` holds all of it to the plain method, every ray against
every wall, on seeded random layouts. What is left of a walking frame is mostly drawing:
ambient occlusion, which High quality adds, costs 3 to 5 ms a frame on integrated
graphics, so a first run on such a machine starts at Medium (`Settings.first_settings`).
The detailed character sheets cost nothing measurable: on 1 October, walking at High ran
at 55 to 66 frames a second with them and 55 to 67 with them moved aside, one run
straight after the other.

`VisionField` also keeps the lights that could reach anything in sight, once per
update, and tests points against those alone. That is what took the floor from 13
frames to 19 before the slices. Before it, every sample point of every creature and
every cell of map memory was tested against every torch on the floor.

`tools/migrate_world_scale.gd` doubled the world for the move to 480x270 and
again for the move to 960x540, and is kept as the record of what it changed. It
doubles whatever it finds, so running it again would double everything a third
time. It also only knows the rules it is given: before the second run, five
classes of value authored since the first were invisible to it and would have
been left at half scale. **Audit the resource classes against its rules before
ever running it again.** See
[decision 0011](decisions/0011-960x540-and-a-character-worth-sixty-four-pixels.md).

### Characters

A character is drawn from one sheet at `assets/characters/<id>.png`: the player's
is `player.png`, and a creature's is named after its definition's `id`. Nothing
else has to be registered. When the detailed sheet of the same name is in
`assets/characters/detail`, the world draws that instead; see
[Detailed sheets](#detailed-sheets). A character with no sheet keeps the placeholder
silhouette Phase 1 shipped, so the game stays playable while sheets arrive one at
a time.

The layout is fixed by `CharacterFrames`, so a sheet's own size says how it is cut:

- three facings are drawn, north, east and south, and **west is east mirrored**
  (the scene flips the sprite);
- poses and lengths: idle 2, walk 4, attack 3, block 1, hit 1, death 3;
- attack, hit and death play once; death holds its last frame, because a body
  stays on the floor;
- one row per pose per facing, four columns, the character standing on the middle
  of its cell's bottom edge above a `FOOT_MARGIN` of clear pixels.

Generated pictures become frames through the cleanup pipeline:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/process_sprite.gd -- `
    --input=<folder of pictures> --id=<character> --height=<pixels> `
    --keep=<#rrggbb,...> --detail=4
```

The folder holds one picture per pose, named `<pose>_<facing>.png`, each holding
that pose's frames as figures in a row. Short poses are cheaper to draw together
than apart, so a name may hold more than one, joined by dashes and taking their
frames in order: `block-hit_east.png` is a one frame guard followed by a one frame
flinch.

The figures are found rather than measured, because nothing draws them evenly
spaced and equal columns cut a cloak in half. The tool knows how many frames the
poses ask for, so it is allowed to look for exactly that many: it raises how much
of a column must be painted until the picture comes apart into **at least** that
many pieces, then closes pieces back together, taking **the one with the least
paint on it** first and giving it to whichever neighbour is nearer. Both halves are
needed. A sword held out at full extension, a dropped cleaver lying flat, a row of
skulls spilled across the ground — each bridges two frames until the threshold
reads it as the space it crosses; and the same threshold detaches a fallen blade or
a skull rolled clear of its heap, which is a piece rather than a figure, and says so
by how little of it is drawn.

Each figure is background-cut, trimmed, scaled down, snapped onto the locked
palette, cleaned up and outlined — the same outline the tiles and props are drawn
with. Four of those steps decide whether a character comes out defined or soft, and
all four were originally the obvious answer and wrong:

- **Scaling takes the middle colour of a block, not its average.** Reducing a six
  hundred pixel figure to thirty two means each pixel stands for a block nineteen
  across, and a mean over that block is a low pass filter — literally a blur. At a
  boundary it also invents a colour belonging to neither side, so the edge between
  a cloak and the arm in front of it comes out as a third shade that reads as fog.
- **The few shades kept span the range rather than crowding its middle.** Keeping
  the most used colours is the rule that made characters look like mud: a figure's
  highlights and shadows are by definition its least used parts, so cutting by use
  keeps eight mid tones and throws away exactly the contrast that makes a shape
  read. The range is cut into bands and each band gives up its own most used colour.
- **Lone pixels go.** A buckle or a rivet survives the reduction as a single
  speckle that reads as dirt on cloth. Two together are a deliberate mark and stay.
- **The silhouette is firmed and its rim lit from the upper left**, the same light
  the tiles, props and fixtures are painted under. A pixel holding on by one
  neighbour is a fray, not a finger. The rim steps to the nearest shade of its own
  material, not the next one along: the shades are ordered by brightness and are
  not a ramp, so stepping by position turned the edge of a cloak into blue dots.

Three further decisions are made **once for the whole character** rather than per
picture, because each one made per picture produces the same fault, a delver who
changes as they move:

- **how large they are.** Pictures are matched to the walk by how much of the frame
  the character paints, not by how tall the frame is. A raised sword makes a frame
  taller without making the delver bigger, and a body on the floor makes one
  shorter without making them smaller.
- **how brightly they are lit.** One range is measured across every frame, ignoring
  the outermost 2% at each end so a single spark off a pauldron cannot say the
  character already fills the range.
- **which few colours they are painted in.** Eight, chosen over every pose
  together. Chosen per frame, two frames of the same stance pick two different sets
  and the delver changes colour as they breathe.

`--keep` names colours that must survive the cut to a few shades however little they
are used, and that the clean up passes must not touch: two eye pixels with nothing
beside them that agrees is exactly the shape despeckling removes. A creature's eyes are two pixels out of six hundred, so they are never among
the most used and are always the first thing lost — and they are the one colour on
a creature the game itself reads back, because `EnemyVisual` draws the glint an
alerted creature shows in the dark in the definition's own `eye_colour`. Pass that
colour and the lit creature and the pair of lights in the dark stay the same
creature. What is kept is the palette's nearest, so nothing on a sheet ever leaves
the palette.

A pose nobody has drawn yet is reported and left clear; in game it falls back to
that facing's idle, so half a sheet reads as a character who has not learnt to
swing rather than one who vanishes mid-swing. Rescan with `--import` afterwards,
and remake the character's normal map (see [Normal maps](#normal-maps)).

No light is painted into a character any more. The cleanup keeps twenty four shades,
outlines a figure in a darker shade of its own colours rather than in black, and
leaves the direction of the light to the normal map, so the side of a body facing a
torch is the lit side wherever the torch is.

The sheets in `assets/characters` are cut from the strips drawn from the elevated
camera (see [decision 0017](decisions/0017-characters-are-drawn-from-the-elevated-camera.md)),
with these arguments to `process_sprite.gd`. A relative `--input` is read from `game/`,
hence the `../`:

```text
--input=../art_review/strips_high         --id=player           --height=64 --detail=4
--input=../art_review/strips_high_rattler --id=skeleton_rattler --height=52 --detail=4 --keep=#f2b859
--input=../art_review/strips_high_warrior --id=skeleton_warrior --height=60 --detail=4 --keep=#94d1e6
--input=../art_review/strips_high_hulk    --id=bone_hulk        --height=88 --detail=4 --keep=#f26652
```

### Detailed sheets

The world is drawn in 3D, and a pixel figure in it reads as a sprite pasted onto a
rendered room, so every character is drawn from a **detailed sheet** instead
([decision 0022](decisions/0022-characters-are-drawn-from-detailed-sheets.md)).
`--detail=4` cuts it beside the pixel sheet, into `assets/characters/detail/<id>.png`:
the same pictures at four times the size, on cells exactly four times the pixel sheet's,
with every figure on the same feet. `DetailFrames` does the cutting. It cuts the
background and trims as the pixel frames are, then **unmattes** the figure: the pixels
within two of its edge are a blend of the figure and the white it was generated on, and
are split back into the figure's colour and how much of the pixel it covered. Left in,
that blend is a pale line round the figure against a dark floor. Then it scales smoothly
on the pixel frame's own scale and brightens over the pixel frames' range. No palette, no
shades, no hard edge, no outline.

The pixel sheet stays exactly as it was, and is still what a character is measured from:
the hands the torch is held in, which poses are drawn (a compressed sheet cannot be read
back) and the normal map the detailed sheet is lit through, which lines up with it at a
quarter of the size. So a pixel sheet is never cut again without its detailed sheet, and
`character_detail_test.gd` fails when the two stop lining up.

`CharacterArt.attach` draws a detailed sheet at a quarter of its size with linear,
mipmapped filtering. `CardView` takes each card's sampling from the node it stands for,
so the character's card is drawn by `card_smooth.gdshader` and everything still painted
as pixel art keeps `card.gdshader`. Both include `card_body.gdshaderinc`. The detailed
sheets are imported VRAM compressed (BC7, `compress/high_quality=true`) with mipmaps:
about 69 MB on the graphics card for the four characters. Set that on a new sheet's
`.import` file before committing it; the test checks it.

The eye level strips in `art_review/strips*` without `_high` are what those were
drawn from, and are kept as the source of every pose.

### Drawing a character from the elevated camera

A new pose, or a new character, is drawn at eye level first and then redrawn from the
camera the game looks down from. Each redraw gives the image model two references:
the eye level strip, for the poses, their order, their count and the facing; and the
character's anchor, one of its strips already redrawn from the elevated camera, for
the camera, the proportions and the rendering. Anchor a side view to a side view: the
warrior's walk east, anchored to its walk south, came back turned towards the camera.

The template, with the parts in angle brackets filled in:

```text
Re-render the sprite strip in the first image from the steep overhead camera of the
second image. The second image shows this same creature already re-rendered from that
camera: match its camera angle (high above, looking down at about 50 degrees), its
compact foreshortened proportions, its rendering, colours and materials exactly. From
the first image keep: exactly <N> figures in one row, the same <poses> in the same
order, <facing>, evenly spaced with clear white space between them, each figure
complete and not cropped. Show what the steep camera shows: <the top of the head and
the shoulders from above, the body and legs foreshortened, the feet seen from above>.
Detailed dark fantasy 3D render, soft even light, pure white seamless background, no
ground plane, no floor, no cast shadows, no text.
```

`<facing>` is one of "facing the camera", "facing to the right and seen side on" or
"facing away from the camera and seen from behind". Describe what the camera shows
rather than asking for an angle: asked for "45 degrees" on its own, a model moves the
camera barely at all. A character's first elevated strip has no anchor yet; give it
`art_reference/Torchlit Catacomb Descent.png` as a reference for the camera only, and
say so in the prompt.

GPT Image 2.5 at 2k and high quality made every strip in the game, at 2.75 credits a
strip. Check each result before processing it: the count of figures, the facing, and
that the camera matches the anchor.

Keep the full size result in `art_review/_fullres/<folder>`, which git ignores, and
halve it into the tracked folder before processing:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/halve_strips.gd -- `
    --input=art_review\_fullres\strips_high --output=art_review\strips_high
```

The sheets are cut from the halved strips, so what is in history is what they were
made from.

Every character with a sheet stands on a `ContactShadow`, drawn under its sprite and
a quarter wider than its body. It is a child of the character, so a creature hidden
by the darkness takes its shadow with it.

Heights come from the world, not from the art: a rattler is 26 pixels tall, a bone
warrior 30, a bone hulk 44, and the player about 32 on a 16 pixel floor grid. Each
is its definition's own `silhouette_height`.

A creature is drawn only in the poses it can actually be in. `EnemyVisual.POSES`
maps investigating and chasing to the walk, attacking to the attack, staggered to
the hit and dead to the death; `Enemy.State` has no guard, so a creature's block is
never played. The bone warrior has one drawn anyway, because the shield is what it
is, and it costs nothing to draw beside its flinch. The rattler and the hulk have
none: neither carries a guard the game will give them, and art that promises one
would be a lie the player pays for.

### Item icons

Every item is drawn by `ItemPainter` into `assets/items/item_icons.png`, and every
screen that shows an item draws through `ItemArt`: the pack, the stash, the safe
box and the worn column. An item with no icon is reported by `has_icon` and falls
back to the coloured block the interface used before any of this existed, so a new
item looks unfinished rather than invisible.

Two rules make the icons hold together, and both are tests:

- **An icon is exactly the space the item takes up.** A two by three hammer is
  painted at two by three cells and fills them, so the art and the footprint can
  never disagree by a pixel. `GridView` reads its cell size from
  `ItemPainter.CELL` rather than keeping a second copy.
- **Nothing touches the edge of its own cells.** The one pixel margin every painter
  keeps is what the outline pass needs, and here it also stops a sword bleeding
  into the cell beside it when two items are packed against each other.

A set reads by colour before it reads by shape, because at eleven pixels a bracer
and a wrap are the same handful of dots: archer leather is warm tan, assassin cloth
is near black and cold, knight plate is blue grey with gold. The two soft sets are
painted by one hand and differ only in their four tones, so a piece added to one is
a piece added to both.

Rarity stays a block of colour behind the icon rather than a tint on it. Rarity is
a fact about the roll and the icon is a picture of the thing, and someone sorting a
pack is reading both at once. An item turned to fit is drawn turned with it.

### Words, and what the player is told

Every letter on screen is painted by `GlyphPainter` into `assets/ui/glyphs.png` and
written by `PixelText`, or by `PixelLabel` where a screen wants a node it can set
`.text` on. The art direction asks for one pixel resolution across sprites, tiles,
effects **and interface**, and names the failure to avoid: smooth vector UI beside
coarse sprites. Godot's default font is a vector face, so a label at 8px scaled by
three was exactly that. Nothing in the interface uses a `Label` any more except the
two debug readouts.

The font is ten by sixteen with two clear columns after each letter, redrawn at
that size for the 960x540 screen rather than scaled up from the old five by eight,
so it cannot be drawn at half size either: its strokes are two pixels wide and
halving them would drop pixels. A character nobody drew is written as a box rather
than as a gap, and a
test holds every string the interface actually uses against the glyphs that exist,
so new copy with an unpainted character fails a test instead of showing a box to a
player.

**What the run hud says is a design decision, not a layout one.** The bible is
explicit that no perfect map exists and that players do not automatically know
extraction positions, the next room, enemies or traps. The readout that used to sit
on screen broke all four at once: it printed how many rooms to extraction, how many
traps were armed, how many creatures were alive and how much of the floor had been
explored. That is a tool for whoever is building the floor, so it is behind **F1**
now and starts switched off; `floor_scene_test.gd` holds it there.

What `RunHud` shows is what a body knows about itself: how hurt it is, how much
wind it has, whether its torch is burning, what it carries that opens doors, and
how far down it went. The meters carry no numbers, because a bar is read in a glance
during a fight and a number is not. The torch is the item's own icon going dark
rather than a word saying "out".

Two things are said in words, because playtesting found nothing said them at all:

- **The prompt.** What E would do to whatever is in reach, low in the middle of the
  screen: "Search Skeleton Rattler", "Take Iron Sword", "Open", "Locked". Every
  `Interactable` answers `get_prompt(actor)`, so the words can depend on who is asking
  and what they carry: a locked door says "Unlock" to the player holding its key. The
  key's name comes from the input map through `RunHud.key_label`, so a rebinding
  cannot leave the screen naming the old key.
- **The message line.** Anything the world tells the player, for a few seconds above
  the prompt. The world tells the *actor who tried*, through `Player.tell(text)`, not
  the whole floor, so a door one player rattles will not print on everyone's screen
  once parties share a floor. A locked door says "Locked. It needs a key.", a full bag
  says so, and a search that finds nothing says so rather than looking like a key press
  that did nothing. `MessageFeed` holds the rules: how long a line stays, three lines at
  most, and the same line twice brings it back rather than stacking.

Reach is measured to `Interactable.interaction_point(from)`, which is the node's own
position for anything small and the nearest point of the leaf for a door. Measured to
a door's middle, the leaf's own collision kept a player on the south side of a north
or south door further away than they could reach, so those doors only ever opened from
one side.

**Names over loot.** `FloorLabels` writes each item's name over it on the interface
layer, in its rarity's colour, for items within a few steps of the player, and for every
item in sight while **Alt** is held. The one E would take is framed. A name is only
written over an item the darkness is showing: `Concealable` hides an item nobody can
see, and a hidden item gets no label. `LabelStack` lifts names clear of each other and
of the player's body, so a pile of loot reads as a stack of names above their head
rather than one smudge over them. The items themselves are drawn as their own icons,
fitted into a tile and never enlarged (`GroundItem.floor_rect`), not as the tied bundle
every drop used to be.

**An item's description.** `ItemDescription` turns an item into lines: its name,
rarity and kind, which part of the body it is for, what it does, what it costs, its
weight and condition, its set, and its own words. Every number comes from
`ItemInstance.get_stats()`, the same composed numbers the game plays by. Armour is
written as reduction points rather than percentages, because pieces add points and
the total is converted once: two pieces printed as 33% each would promise 66% and
give 50%. `ItemTooltip` shows it in the pack for the item in hand, or else for the one
under the pointer. Clicking an item picks it up, so that one click shows what the item
is and where it goes.

**The map.** M opens a map drawn from the floor's shape (`FloorMap`) and the memory of
what the player has seen (`ExploredMap`), and from nothing else, so it cannot show a
creature, an item or a trap. Memory holds only cells that were lit or seen in the dark
by eyes that need no light, so a dark room glimpsed through a doorway is not on it.
The floor keeps running while the map is open. See
[decision 0018](decisions/0018-the-map-remembers-only-what-was-seen.md).

### Loot, supplies and gold

**Crates and barrels are containers.** A prop whose `PropDefinition` has a
`loot_table` is built as a `LootCrate` rather than a sprite. The same fields say:

- how much of a beating it takes (`toughness`);
- what it looks like once emptied (`spent_art`, painted by `PropPainter`);
- what the prompt calls it (`noun`).

The interact key prises it open with a creak. Blows break it, loudly, through a
`HitBody` on the new `breakable` physics layer, which the player's swing looks at as
well as at creatures. Either way it is the same seeded roll, so choosing between
them is choosing who hears you. Emptied, it stops blocking and shows its broken art.

**Items that are never worn** say so through `ItemDefinition.is_wearable()`. The slot
enum is saved as a number and may only be appended to, so there is no "none" slot:

- `TrophyItem` is bones and skulls, worth `value` gold to the quartermaster.
- `DraughtItem` heals a share of health.
- `SkeletonKeyItem` and `RopeItem` are the quartermaster's supplies.

The loadout refuses all of them. `ItemFactory` rolls them always Common and never
with an affix, and the server's `rollItem` does the same from the exported `wearable`
flag.

**Shields** (`ShieldItem`) go in the off hand and carry a `guard`: a `BlockProfile`
that replaces the actor's own through `Combatant.use_guard` while held, and a
`block_move_multiplier` for how fast the carrier moves with it raised. The off hand
is where a torch goes, which is the bible's trade: with a shield in it the torch is in
the bag, and F and G say so rather than lighting or planting it (`Player.shield`). A
lantern straps on and burns beside a shield. `HeldShield` draws the shield on the
player from its item icon, at the side and raised in front while guarding, because the
character sheet has no shield frames and its guard pose raises the sword.

**Every run is issued one Healing Draught**, placed in the bag's last free cell by
`RunProvisions`. It is marked `issued`, and settlement hands issued items back rather
than banking them or counting them lost, so a draught given out every run cannot be
piled up in a stash. Equipment arms a player who brought nothing by asking
`CarriedLoadout.chosen_items()`, which leaves the issued draught out. **Q** drinks
(`Supplies.drink`): 75% of health, refused at full health, and the issued draught goes
first.

**The belt** is four slots on keys **1**-**4** (`quick_1` to `quick_4`, rebindable).
A slot holds a kind of item rather than an item: its key uses the first of that kind in
the pack (`Supplies.use_kind`), the lent draught first. What each slot holds is kept in
the settings (`GameSettings.belt`, `Settings.set_belt_slot`), like a key binding, since
nothing about it is anything the game has to trust. It starts with the draught and the
rope, and shows on the hud with how many of each are left.

**Gold** is the game's soft currency and never the token; see
[decision 0019](decisions/0019-gold-is-a-soft-currency-beside-the-token.md). It comes
from three places:

- loose `GoldPile`s the generator lays on loot points the urns did not take;
- each loot table's `gold_chance` and `gold_range`, rolled from the source's own
  stream so it never moves an item roll;
- selling to the quartermaster.

A pile is labelled "Gold (N)" like any loot and goes into `CarriedLoadout.gold`.
Gold is banked at the gate and lost with a death. The hub's `StorePanel` sells the
`quartermaster.tres` stock and buys what is dropped on its sell box. The rules are
in `Store`.

The player's `Supplies` component uses what is in the bag: draughts, skeleton keys
and ropes. The **skeleton key** is spent by a locked door the player lacks the key
for. The
**rope** (**X**) climbs out from anywhere after its `climb_seconds` standing still.
A step or a blow brings the player down, the rope creaks on the noise bus every
second, and reaching the top settles the run as an extraction.

### Furniture that holds something

Sarcophagi, tombs, weapon racks and benches, armour stands, potion shelves and bone niches
are searched with the interact key; see
[decision 0021](decisions/0021-loot-rows-can-start-deeper.md). Any prop becomes searchable
by giving its `PropDefinition` a `loot_table`, a `spent_art` (a region laid out in
`PropPainter.LAYOUT` and painted by `SpentPropPainter`), a `noun` and a `verb`. Give it a
`toughness` as well and it breaks under blows like a crate; leave it at nought and it is
stone, still in the way once searched.

A loot row's `min_depth` is the shallowest floor it drops on. After changing a loot table,
run `tools/export_schemas.gd` so the server rolls from the same content, and run the
server's roll tests (`npx vitest run test/roll.test.ts` in `services/game-api`).

### Candles a player can light

A prop with `lightable` set, `flames` where its flames burn and a `light_radius`, is built
as a `LightableProp`. With a burning torch or lantern the interact key lights it: its flames
burn and a real light spreads round it that the darkness system counts, showing the room
and the player in it alike. The interact key snuffs it again. Candelabra and the candles
standing on the floor are lightable. A light burns as high as its `flames` are painted
(`PropDefinition.flame_height`), in the 3D view and in the plane the darkness works in, so
there is no height to set by hand.

### Blood and bones

`FloorDressing` lays stains and remains over every room from the floor's seed, as much as
the room template's `decal_density` says and of the kind its `stains` says. It is only
what a floor looks like: nothing in it is loot or cover. `DecalPainter` paints the stain
shapes, which each stain is coloured as it is laid:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/art/paint_materials.gd -- --only=stains
```

Drawn in the 3D view only, by `DressingView`, and masked like the floor under them.

### Health bars over creatures

`CreatureBars` draws a bar over every creature that is hurt or fighting, and never over one
the darkness hides or one that is dead. Creatures join the `creature` group for it.

### Locking on

The `lock_on` action (middle mouse or **T**) locks the player on to the visible creature
best in front of them within `LockOn.REACH`, and pressing it again lets go. While locked,
`Player.get_facing_vector` points straight at the target, so swings and the guard go where
the player is looking, and the sprite turns to it whichever way they move. The lock lets
go when the target dies, gets beyond `LockOn.HOLD`, or is hidden by the darkness: a lock
that tracked something unseen would point the player at it. `LockMarker` draws brackets
round the target on the interface layer.

### The pack

`InventoryScreen` is laid out like Diablo's: `PaperDoll` (a box per slot, shaped like a
body, with a faint shape of what goes in an empty one), the bag, the belt (`BeltView`),
and `GearSheet`'s stats on the right, which add up the gear and have no attributes. E on a
draught or a rope in the pack uses it; the right button asks first, puts on anything
wearable in the bag and takes off anything worn; a number key over a draught or a rope
puts that kind on that belt slot. What using something says is shown on the pack, since
the hud is behind it. The pack does not pause the floor.

### The menu in a run

Escape on the floor, with the pack and the map shut, opens `RunMenu`: resume, the settings
(the main menu's `SettingsPanel`), or abandon the run. Nothing pauses: the floor is shared
in PvPvE, and the player stands in the dark with their hands down while it is open.
Abandoning asks first and is settled as `RunOutcome.ABANDONED`, which is a loss exactly as
a death is: only extraction brings anything home, so a menu can never be a way out with
the loot.

### The main menu and settings

The game starts on the main menu (`src/scenes/ui/main_menu.tscn`): Play and the stash lead
to the camp, and Settings and Party open over the menu. Escape in the camp unpacks the bag
back into the stash and returns to the menu, and refuses if the stash has no room.

The `Settings` autoload reads `settings.json` from `SaveService.save_dir` at start, applies
it and saves every change, so tests and tools never touch the player's settings. Keys a
player rebinds replace the ones in `project.godot` for that action, and every prompt reads
the input map, so a rebound key shows everywhere. Tests that change settings put the
defaults back in `after_test`, or they change the keys for every suite after them.

`GameSettings.from_dictionary` is the only way a settings file gets in, and a file edited
by hand cannot hurt the game: a value of the wrong kind or out of range falls back to its
default, and a binding for an action a player may not rebind is dropped.

Party invitations are closed: they need multiplayer, which is Phase 11 of the roadmap.

The menu and every panel are captured by `tools/capture_menu.tscn`
(`.\scripts\capture_all.ps1 -Only menu`). The menu's crypt is drawn from the floor's own
pieces in `MenuBackdrop`, and the panels are held to fitting their words by
`test_every_word_on_the_panels_fits_inside_them`.

### First lessons and how to play

A new player is taught each core rule the first time it matters (decision 0060).

- **The lessons:** `HintBook` (`src/domain/ui/hint_book.gd`) holds the ten lessons, their words in
  `HintBook.WORDS`, and the rules for telling them: once, in turn, ten seconds or until done, three
  at least.
- **The moments:** `HintWatch` (`src/scenes/ui/hint_watch.gd`) notices them on both floors and puts
  the line on `RunHud`.
- **Remembered:** what has been told is kept in the settings (`hints_seen`, `hints_enabled`).
- **HOW TO PLAY:** `HowToPlayPanel` is the menu's second entry. Its HINTS page turns hints off, or
  tells them all again, which is the way to see them again while working on them.

**The darkness rule binds every moment.** A hint may follow only from what the player is shown:
- **Offline:** a creature its `Concealable` does not hide, or the gate and stairs in the player's
  own `VisionField`.
- **Online:** what the instance server shows.
- **Either:** the use key's prompt.

A new hint needs a test in `hint_watch_test.gd` that the dark keeps it quiet, like those for the
creature and the gate. Each of those was broken on purpose and caught.

`tools/capture_interface.tscn` captures the torch's lesson and a door's on a real floor, and
`tools/capture_menu.tscn` captures the HOW TO PLAY pages.

### Builds and the beta

The beta track (decisions 0061 to 0065) made the game buildable, hostable and launchable.
[BETA_LAUNCH.md](BETA_LAUNCH.md) is the owner's runbook; this is what a developer needs.

**Builds.** `.\scripts\build_client.ps1 -ApiUrl https://<server>` exports Windows and Linux into
`exports/<version>-release/`. It writes the server's address beside each build in `override.cfg`,
zips each one, and writes checksums. `-DebugBuild` is for rehearsals and scripted players only.
- **Templates:** it needs Godot's export templates in
  `%APPDATA%\Godot\export_templates\4.7.1.stable`, from `Godot_v4.7.1-stable_export_templates.tpz`
  (1.28 GB, Godot's GitHub releases, checked against `tools/godot/SHA512-SUMS.txt`). Extract its
  `templates/` folder there.
- **The server's address:** the game reads `DESCENT_API_URL` first, then the project setting
  `descent/server/api_url`, which `override.cfg` sets.
- **Never commit `game/override.cfg`.** It would point the editor and the suite at a server.
- **A release:** raise `config/version` and `GameVersion.BUILD` together. The service refuses
  builds older than `MIN_CLIENT_BUILD`.

**The host.** `deploy/compose.yaml` runs the whole beta, with the Linux build inside the API's image
for instance servers.
- `INSTANCE_GAME_PATH=none` tells the launcher it runs an exported build. Release builds refuse a
  scene on the command line, so the image's `override.cfg` makes the instance server the main scene.
- **Locally:** run it with `deploy/rehearsal.env`, which git ignores, with throwaway secrets and
  `DESCENT_DOMAIN=localhost`. Caddy then serves its own local certificate.
- **Rehearsing:** `node deploy/rehearse.mjs` runs the 25 checks against it.

**Telemetry (decision 0063).** Only a build with a server ever asks for or sends anything; never the
editor offline, a test or a tool.
- **Trying it locally:** point a build at a local service, say yes when asked, and read
  `crashes:list` or the `telemetry_events` table.
- **What is sent:** `Telemetry` keeps the queue and the crash mark, `TelemetryScrub` decides what
  leaves a machine, and the service's `EVENT_FIELDS` lists every field it will keep.

**The door (decision 0064).** Locally and in tests the door is open. To try it:
- start the service with `DESCENT_ENV=beta`, or with `BETA_INVITE_ONLY=1`;
- make codes with `npm run admin -- invites:create`;
- `npm run admin` with no command lists the rest.

The terms and privacy pages are in `services/game-api/public/beta/`. Changing either means changing
`TERMS_VERSION` in `config.ts`.

### Fire, and anything else that glows

A fixture that burns is painted cold, and its fire is a separate region of the
atlas. The scene draws the fire only while the thing is actually lit
(`Torch.drawn_fixtures`), and the same rule covers the extraction gate's veil: a
spent gate shows a bare arch. A flame painted into a brazier could not be taken
away, and a player reading a dark floor is reading exactly these signals.

Nothing that glows may escape the darkness, either. Every fixture draws on the
normal canvas with no material of its own, so `CanvasModulate` blacks it out with
the rest of the room and the shadow overlay covers it when it is out of sight. An
"emissive" sprite on its own canvas layer would shine out of a room the player has
never entered. `fixture_scenes_test.gd` holds both halves of this.

The light a fixture gives is a separate thing from the light on screen: the
`PointLight2D` draws the circle, and the `LightSource` registered with the
`VisibilityController` decides what is lit for concealment and for what creatures
can see. A torch is registered in `_enter_tree`, because carrying, dropping and
picking one up all reparent the node.

### Dressing a room template

A template's `prop_points` place props from `src/resources/props/`, `pit_rects` cut
holes in its floor, `bridge_rects` plank a crossing over them, `decal_density` sets
how much of the floor is stained and `stains` says with what. `light_colour` gives a
room's braziers a colour of their own: the alchemy lab is lit green by its vats.
`TemplateGeometry` checks all of it when a floor config loads, and a template that
fails stops floors generating:

- A standing prop's anchor is the bottom centre of its art, where it meets the
  floor. Its footprint must stay on open floor, clear of walls and pits.
- A hung prop (a banner, a chain) is anchored on the bottom edge of a wall that
  has floor in front of it, because only those walls show a brick face. Side and
  south walls are drawn as their tops, so nothing can hang on them.
- Every prop's art must stay inside its own cell and clear of every doorway the
  template allows. Otherwise it would show over a wall band into a room the
  player has never looked into.
- A pit sits on the tile grid, entirely on the floor.
- A bridge is floor, not a pit with planks drawn on it: the chasm is authored
  around it. It sits on the grid, stays on the floor, never overlaps a pit or a
  wall, and is at least two tiles wide, because a narrower one cannot be walked.
- Every doorway, spawn, loot point, hazard point and the focal point must be
  reachable by a body the size of the player once walls, pits and props are all
  in place.

A lit room must also keep somewhere dark **a body can stand**: 1024 square pixels
of unbroken floor out of every brazier's reach. Stone does not count, so a room
whose corners are stepped needs its lights at one end and open floor at the other.
That is why every chamber puts its braziers at the north end and leaves the corners
by the way in dark. `tools/art/` has no tool for this; `FloorValidator.check_lighting`
is the rule, and a template that breaks it stops floors generating.

Props and pits block bodies but never light or sight. Only walls and shut doors
hide anything. Props that block sort by height against the player and creatures.
Props that block nothing, like bones or a banner, draw underneath them.
`tools/capture_floor.tscn` captures a player behind and in front of the tallest
blocking prop, so the sorting can be checked by eye.

### Looking at one room at a time

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_chambers.tscn -- --output-dir=<folder> [--only=<template id>]
```

Two frames for every room of every biome: `<id>_room`, the whole cell with the
lights out and darkness off, for judging the art against `art_reference/`; and
`<id>_lit`, a viewer standing at the focal point with a torch, everything the
template lights burning, and the real darkness over it. Both are built through
`FloorBuilder.build_structure`, so a chamber is captured exactly as a floor builds
it.

### Biomes

Which biome a floor is comes from `src/resources/dungeon/biome_ladder.tres`: floors 1
to 3 are the Forgotten Catacombs, 4 to 6 the Plague Warrens (decision 0026), 7 to 9 the
Black Fortress (decision 0028), 10 to 12 the Spider Abyss (decision 0027), 13 to 15 the
Dragon Crypt (decision 0029), 16 to 18 the Void (decision 0031) and 19 onwards the Ancient
City (decision 0032). A biome is a `FloorConfig` with its own creatures, traps, stone tint
and how much harder its creatures are; adding one is a new resource and a line in the
ladder.

The Ancient City's inscriptions draw their text from `src/resources/lore/ancient_city.tres`
(`LoreBook`). A piece of history read on a run is kept in the profile's chronicle only if
the run extracts. A new entry needs only a new line in that book.

The deeper biomes' creatures are built in code (`CreatureModels`, drawn by
`CreatureView`). To look at a biome's creatures standing, walking and dead, its trap
before and after it fires, and its loot, in 3D (`--floor` picks the biome):

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    res://tools/capture_biome.tscn -- --output-dir=<folder> --floor=10 --seed=1234
```

To play a deep biome without descending to it, run a debug build with
`-- --start-floor=N` (decision 0030); a release build ignores it:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game -- --start-floor=13
```

After adding an item or a loot table, re-export the schemas the service reads
(`tools/export_schemas.gd`); `schema_export_test` fails until you do.

### Audio

Every sound is a cue in `src/resources/audio/sound_bank.tres` (decision 0033). The game asks
for cues by id and never names a file. The recordings are CC0, credited in
`game/assets/audio/CREDITS.md`. Creatures speak through `EnemyDefinition.voice`, and a biome's
ambience is `FloorConfig.ambience`. To change what something sounds like or how loud it is,
edit its cue. A new voice needs `<voice>_alert`, `_attack`, `_hurt` and `_death` cues, or
`audio_test` fails.

The fire crackle, rift hum and gas hiss are made in code. Re-run the tool after changing
`SoundSynth`:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    --script res://tools/audio/synth_sounds.gd
```

A looping track needs its loop set in its `.import` file: `loop=true` for an OGG, or
`edit/loop_mode=2` for a WAV.

## Secrets

`.env` is git ignored. `.env.example` is the committed template and must never
hold a real value. No private key, deployer key, treasury key or seed phrase
belongs in this repository, in the Godot client, or in a prompt.

### Playing online against a local server

With no server address the game plays offline, as every test does. To play against the
authoritative server instead (decision 0036):

```powershell
cd services\game-api
docker compose up -d --wait
$env:DESCENT_ENV="local"; $env:DATABASE_URL="postgres://descent:descent_local_only@127.0.0.1:55432/descent"
$env:REDIS_URL="redis://127.0.0.1:56379"; $env:API_HOST="127.0.0.1"
npx tsx src/index.ts
```

Then launch the game with `DESCENT_API_URL=http://127.0.0.1:8080`. It signs in as a new device
and logs the account id. A run needs the entry holding (decision 0014), so record one for that
account, which works only against a local server:

```powershell
npm run dev:grant -- <account id>
```

A run online is played in an instance (decision 0055, see Runs in instances), and
`node game/tools/play_smoke.mjs` plays one end to end against the server; the client-driven
`tools/online_smoke.tscn` that came before it is gone. `npm run dev:grant` also moves 20,000 coin
into the account's purse, once, so the crucible can be played locally.

**Contracts (decisions 0037, 0038, 0042).** The board's pool is
`services/game-api/content/contracts.json`, checked against the game's content when the service
starts. Hard contracts pay coin within two daily caps: `CONTRACT_TOKEN_CAP_PER_ACCOUNT` and
`CONTRACT_TOKEN_CAP_TOTAL`, the owner's 9,999 and 250,000 unless overridden. A total of `0`
leaves contracts unfunded. The goals were tuned with the economy simulation; after changing one,
run `npm run sim` and read each contract's completion rate on the report.

### Binding, dyes and repairs

Decision 0040. The dyes live in `src/resources/cosmetics/dyes.tres`. The binding price
(`Binding.VALUE_FRACTION`, `MINIMUM_COST`) and where the high-tier repair begins
(`Repair.HIGH_TIER_FROM`) are constants in the game, exported with the dyes to
`shared/schemas/premium.json`; re-export after changing any of them. In the camp, C mends (gold
below Epic, coin from Epic), B binds (pressed twice: it cannot be undone) and Y opens the dyer.

### The re-roll bench

Decision 0045. In the camp, X with gear in hand opens the bench (`RerollPanel`); a re-roll takes
two clicks, the first saying what it costs. The cap and the two prices are the service's
(`MAX_REROLLS` and `REROLL_FRACTIONS` in `src/economy/sinks.ts`), mirrored in `Reroll`, and
`tests/unit/reroll_test.gd` reads them out of the service, so changing one side alone fails the
game's tests. Online the server draws and `Reroll.take` copies its answer from
`RemoteEconomyProvider.last_answer`; offline `Reroll.apply_local` draws. The market smoke
re-rolls the sword it buys, which is the live check that the bench's price is what the server
charges.

### The economy simulation

Decision 0041. From `services/game-api`:

```powershell
npm run sim                      # every scenario: 10,000 players, 180 days, about 3.5 minutes
npm run sim -- --only=baseline   # one scenario, or several separated by commas
npm run sim -- --players=2000    # fewer players, for a quick look
npm run sim -- --render          # the page again from sim-out/summary.json, without running
npm run sim -- --before=old.json # with a before-and-after table against an earlier summary
```

It reads the same content the server boots from and needs no database, and writes
`sim-out/summary.json` and `sim-out/report.html` (git ignores `sim-out/`). Everything about how
players behave, how deadly a floor is and how long it takes is an assumption in
`src/sim/scenario.ts`; the scenarios at the end of that file try other funding, prices and
retunes (`goldScale`, `itemScale`, `saleScale`, `libraryScale`, `reagentScale`, `rareScale`).
After changing a loot table, a floor or a recipe, re-export the schemas first: the floors'
`container_means` come from the export, and `test/sim.test.ts` holds the simulation's loot
model to the server's rolls.

### A floor's treasure

Decision 0042. A container or a body rolls only Worn, Common and Uncommon gear and the other
ordinary loot. Rare and better gear, named uniques, organs, the relic and every recipe book are
the floor's treasure, in `src/resources/items/treasure.tres`. Each kind is a rate a floor and
the floors it is found on; a floor draws how many it holds, once, and hides each find in one of
its sources by the source table's `treasure_weight` (its `library_chance` for a book).

- **Online:** the server rolls the floor's treasure from the run's seed over the declared
  sources (`rollTreasure`), and a claim hands over what lies in that source.
- **Offline:** `DungeonFloor` rolls it with `TreasureTable.roll` and gives each `LootSource` its
  share.
- **Changing it:** after changing a rate or a weight, re-export the schemas (`treasure.json`,
  `loot.json`). The report's table of a run's chances shows what the change did.

### The crucible

Decision 0039. The content lives in resources, and nothing about it is authored twice:

- `src/resources/items/reagents/` holds the 42 reagents. Each names the loot tables it turns up
  in, its floors, its find weight and how many one find gives; a loot table's `reagent_chance`
  says only how often it gives up any reagent.
- `src/resources/crafting/recipes/` holds the 37 recipes and `library.tres` lists them, with
  `rules.tres` (fees, chances, burn share, book shares). Books and torn pages are made from the
  recipes at runtime by `RecipeLibrary`, and `ItemCatalogue.find_definition` and
  `all_definitions` include them, so a recipe is the one place a book's content lives. Books
  and pages are a floor's treasure (above); a loot table's `library_chance` is how likely its
  sources are to be where they lie.
- `crucible_rarity_table.tres` adds the Mythic, Relic and Artifact bands, reached only by a
  recipe.

After changing a reagent or a recipe, re-export the schemas (the server mints from
`crafting.json` and `items.json`) and, for a new look, repaint the icons with
`tools/art/paint_items.gd`. `tools/capture_crucible.tscn` captures the crucible screen in its
states; run it windowed.

### The Night Market

Decision 0043. Players sell each other items for the token, at a fixed price or at auction, and
only online: offline the screen says so and trades nothing.

- **Server:** `src/market/`. `rules.ts` holds every number: the 5% fee and its split, the price
  bounds, the durations, the limit of 20 open listings, the 5% bid step and the five-minute
  snipe window. `market.ts` lists, buys, bids, withdraws, collects and settles, `views.ts`
  browses and tells an item's history, and `routes.ts` puts them on `/v1/market/*`. The tables
  are in `migrations/0012_market.sql`. A listing that ends is settled whenever something reads
  it, and by a sweep in `src/index.ts` once a minute.
- **Game:** `MarketListing`, `MarketFilters` and `MarketSellForm` in `src/domain/market/` read the
  server's answers and check a seller's terms. `MarketApi` asks the server.
  `NightMarketScreen`, with `MarketSellPage` and `MarketPainter`, draws the three pages.
- **The refusals:** `MarketListing.REFUSALS` holds the words for each refusal the service makes.
  `market_api_test.gd` reads the service's list from `src/market/market.ts`, and the fee, the
  limits and the durations from `rules.ts`, so changing one there without the game fails the
  game's tests.
- **Price history (decision 0044):** `pricesOf` in `views.ts` answers `/v1/market/prices` and
  rides on a listing's own page; `MarketPrices` reads it in the game, and the pane draws the
  latest sales with `MarketPainter.draw_sales`. `PRICE_DAYS` and `PRICE_RECENT` are in
  `rules.ts`.
- **One player's accounts (decision 0044):** `src/accounts/marks.ts` notes, hashed, the install a
  device sends (`X-Install-Id`, from `GameApi.install_id`) and the address it plays from, and
  `relation` answers whether two accounts look like one player's. The market asks it before a
  purchase or a bid and again when an auction ends. `ADDRESS_DAYS`, `CROWDED_ADDRESS` and
  `MARK_DAYS` are its numbers.

`tools/market_smoke.tscn` trades through the game's own code against a local server, end to
end. It registers a seller and a buyer and prints both accounts, then waits up to two minutes:
grant the buyer coin with `npm run dev:grant`, and put an `iron_sword` and a Rare or better
`bone_dagger` (`rarity` 3 or more, which the rarity filter looks for) in the seller's stash with
an `INSERT` into `items`, `minted_from` starting `loot:`. The game's own `Online` autoload signs
in as well, so take the accounts from the printed `SELLER=` and `BUYER=` lines rather than from
the newest rows in `accounts`. Each player plays from an install of their own
(`GameApi.use_install_id`), since the market refuses a trade between accounts on one install. It
then lists one at a price and one at auction, finds both by every filter, buys the first,
re-rolls it at the bench's price (decision 0045), reads its kind's price history, bids on the
second, has a third account on the seller's install refused, reads both players' pages and checks
the refusals' words. The server registers five devices an hour from one address; the service
tests flush the local Redis, and its counters with it, or delete the key
`ratelimit:POST/v1/auth/device-127.0.0.1` from the local Redis. `tools/capture_market.tscn`
captures the screen's pages with made-up listings; run it windowed.

### Settings the server reads about its clients

Decision 0044. Each is empty in `.env.example`, which says what it takes.

- **`TRUST_PROXY`:** the proxies that may say a client's address. Leave it empty with no proxy in
  front, and name the load balancer when there is one, or every request appears to come from it.
- **`ACCOUNT_MARK_KEY`:** the key marks are hashed with. It is required on testnet, and a
  development key is used locally.
- **`METRICS_TOKEN`:** what `/metrics` asks for. A testnet server without it does not serve
  `/metrics`.

### The contracts

Decision 0046, milestone 10a of `docs/PHASE_10_PLAN.md`. `contracts/` holds the token
(`src/DescentToken.sol`), the vault (`src/DescentVault.sol`), the deployment script and their
tests, built with Foundry.

**Setup, once:**
- **Foundry 1.8.5:**
  - download `foundry_v1.8.5_win32_amd64.zip` from the release page on
    `github.com/foundry-rs/foundry`;
  - check it against the `.sha256` file published beside it;
  - unzip it into `tools/foundry`, which Git ignores like `tools/godot`.
- **The libraries:** run `npm ci` in `contracts/`. That installs OpenZeppelin Contracts 5.6.1 and
  forge-std 1.17.0, pinned by `package-lock.json`.
- **The compiler:** the first build fetches Solidity 0.8.30 itself.

From `contracts/`:

```powershell
..\tools\foundry\forge.exe build --sizes   # warnings fail the build
..\tools\foundry\forge.exe test            # unit, fuzz and invariant tests, about 15 seconds
..\tools\foundry\forge.exe fmt             # CI runs fmt --check
```

**Deploying to a local chain.** Start `..\tools\foundry\anvil.exe` in another terminal, then:

```powershell
$env:ADMIN_ADDRESS = "<Anvil's first account>"
$env:OPERATOR_ADDRESS = "<its second>"
..\tools\foundry\forge.exe script script/Deploy.s.sol:Deploy --rpc-url http://127.0.0.1:8545 `
    --broadcast --unlocked --sender $env:ADMIN_ADDRESS
```

- **How it signs:** `--unlocked` signs with Anvil's own accounts, so no key is typed or kept.
- **What it writes:** `deployments/31337.json`, which Git ignores.
- **Other settings:** the script's header lists the rest (`GUARDIAN_ADDRESS`, the token's name
  and the limits).
- **Chains:** it refuses every chain but Anvil and the testnet.
- **Looking around:** `cast call` and `cast send --unlocked --from <account>` reach the deployed
  contracts.

**The testnet is milestone 10b.** The owner deploys from an encrypted Foundry keystore of their
own (`--account`, never a key in a file or a prompt), and the record, `deployments/46630.json`,
is kept.

**Numbers that must agree.** The token's cap, the script's treasury and the ledger's genesis
migration have to stay the same. `services/game-api/test/chain_numbers.test.ts` fails if one
moves alone.

### Wallet sign-in

Decision 0047, milestone 10c. The game's WALLET panel, in the main menu, signs a wallet in or
links one to the account. It opens the browser at `/connect`, which the server serves from
`services/game-api/public/connect/`.

**What the server reads:**
- `PUBLIC_ORIGIN`: the page's origin, which every message names. Locally it defaults to the
  server's own address.
- `CHAIN_ID`: Anvil's 31337 when unset locally; 46630 on testnet; mainnet's 4663 always refused.
- `CHAIN_RPC_URL`: optional locally. Without it, ordinary wallets still sign in; smart-contract
  wallets and holdings need it.
- `TOKEN_CONTRACT_ADDRESS`: holdings are read only once it is set.

**The chain suite.** The main suite needs no chain. The chain suite tests smart-contract wallets
and holdings against a local Anvil. From the repository root:

```powershell
tools\foundry\anvil.exe --slots-in-an-epoch 1                    # in another terminal
cd contracts; ..\tools\foundry\forge.exe build; cd ..             # for OwnedSmartWallet and the token
cd services\game-api; npm run test:chain                          # about five seconds
```

`--slots-in-an-epoch 1` makes Anvil's `safe` block trail its newest by one, which the holding
tests rely on. The suite says so if Anvil was started without it.

**The live smoke.** It runs the game against a local server:
1. Start the server as in "Playing online against a local server", adding `PUBLIC_ORIGIN` for
   its port.
2. Run `DESCENT_API_URL=<server> Godot --headless --path game res://tools/wallet_smoke.tscn`.
3. Answer each `CODE=` it prints with `npm run dev:wallet-sign -- <code> <server>`. That plays
   the page's part with a wallet made fresh each time, and refuses any server but this
   machine's.

The smoke links a wallet to its device account, then signs a fresh wallet in and plays as it. It
never opens a browser.

**Sessions in tests and tools.** Tests and `res://tools/` keep their session in
`user://test_saves/session.cfg`, apart from the player's `user://session.cfg`. A smoke that signs
a wallet in therefore never changes which account the game itself signs in as.

**The page, by hand.** Open `/connect?code=<a live code>` in a browser with a wallet extension.
A browser with none shows the no-wallet message. `tools/capture_menu.tscn` captures the panel at
each step.

### The deposit indexer

Decision 0048, milestone 10d. `npm run indexer` reads the token's transfers up to the finalized
block, credits deposits from linked wallets once, holds the rest in `suspense`, mirrors mints
and burns, and refreshes linked wallets' holdings. It needs no Redis and no secret.

**What it reads:**
- `DATABASE_URL`;
- `CHAIN_ID` and `CHAIN_RPC_URL`;
- `TOKEN_CONTRACT_ADDRESS` and `VAULT_CONTRACT_ADDRESS`;
- `CHAIN_START_BLOCK`, the `startBlock` in `contracts/deployments/<chain id>.json`;
- optionally `DEPOSIT_CREDIT_AT` (`finalized` unless set), `INDEXER_BATCH_BLOCKS` and
  `INDEXER_POLL_MS`.

**Locally, against Anvil:**
1. Start Anvil with `--slots-in-an-epoch 1`, so the finalized block trails by two.
2. Deploy with the script, as in "The contracts".
3. Start the server with `TOKEN_CONTRACT_ADDRESS`, `VAULT_CONTRACT_ADDRESS` and
   `CHAIN_RPC_URL` set.
4. Start the indexer with the same settings plus `CHAIN_START_BLOCK`.
5. A deposit counts once two more blocks are mined: `cast rpc anvil_mine 0x2`.
6. `GET /v1/wallet/deposits` lists an account's credited deposits, and `GET /v1/chain` the
   public chain details.

**It stops on purpose** with exit code 2 if a block it had read past is ever rewritten. Look
before restarting it.

**Two copies:** a second indexer waits on the first's lock and takes over when it stops.

**Tests:** `test/indexer.test.ts` covers the rules for each kind of transfer. The chain suite,
`test/chain/indexer.chain.test.ts`, runs the indexer itself against Anvil, including a
reorganisation made with Anvil's snapshots.

### Withdrawals and the signer

Decision 0049, milestone 10e. The game asks for a withdrawal. The player's linked wallet signs
it on `/withdraw?code=` (served from `services/game-api/public/withdraw/`). `npm run signer`
pays it from the vault, and the indexer finishes it once final.

**The signer's key.** The signer is the only process with the vault's operator key:
- **Locally:** set `SIGNER_UNLOCKED_ACCOUNT` to the Anvil account the deploy script made the
  operator (`OPERATOR_ADDRESS`). Anvil signs for it, so no key exists.
- **On testnet (10b):** the owner puts `SIGNER_PRIVATE_KEY=` for a wallet made only for this in
  `services/game-api/.env.signer`, which Git ignores. Never in `.env`, never in the repository,
  never in chat.
- **At start:** the signer refuses to run unless the account holds the vault's operator role.

**Locally, against Anvil:**
1. Deploy, and start the server and the indexer, as in "The deposit indexer".
2. Start the signer with the same settings plus `SIGNER_UNLOCKED_ACCOUNT`:
   `npm run signer`.
3. Withdraw from the game's VAULT page. With no browser wallet, a request to
   `eth_signTypedData_v4` on Anvil signs as an unlocked account.
4. Mine two blocks (`cast rpc anvil_mine 0x2`) and the withdrawal is finished.

**The desk:**
```powershell
npm run withdrawals -- list review        # what waits for a person
npm run withdrawals -- approve <id>
npm run withdrawals -- reject <id> <why>  # one in review; the coin goes back
npm run withdrawals -- cancel <id> <why>  # an approved one with no release out
npm run withdrawals -- pause <why>        # stops the endpoints and the signer
npm run withdrawals -- resume
```

**New accounts wait for review.** A withdrawal from an account less than a day old waits for a
person, so a fresh local account's first withdrawals need `approve`.

**Tests:** `test/withdrawals.test.ts` covers the rules. `test/chain/withdrawals.chain.test.ts`
pays from a real vault. It covers a crash between writing a release down and broadcasting it, a
release given up only once its nonce is final, and a sighting taken back by a reorganisation.

### Burns and reconciliation

Decision 0050, milestone 10f.

**Burns.** With `VAULT_CONTRACT_ADDRESS` set, the sinks' burns wait in `burn_pending`. The
signer gathers them into a batch once `BURN_SETTLE_AT` whole tokens wait, or
`BURN_SETTLE_EVERY_HOURS` after the last batch, and burns it from the vault with `settleBurn`.
The indexer settles the batch once final. With no vault, a burn is immediate, as before.

**Reconciliation.** Once caught up, the indexer checks the books against the chain every
`RECONCILE_EVERY_MS` and pauses withdrawals on any difference. To check by hand, with the
indexer's settings:

```powershell
npm run reconcile     # exit 0: the books agree; 3: they do not, and withdrawals are paused
```

`RECONCILE_SECOND_RPC_URL` names a second provider to ask for the block it checks.

**After a pause:** find the difference with `npm run reconcile` and the desk, put it right, run
`npm run reconcile` until it agrees, then `npm run withdrawals -- resume`.

**Locally, against Anvil:** with the server, the indexer and the signer running as above,
repair an epic item for coin in the game. Set `BURN_SETTLE_AT=1` and the signer burns at once.
Mine two blocks and the indexer settles the batch.

**Live runs and the suites share one database.** Stop every live process before running a
suite. On Windows, stopping `npm run` leaves the Node process under it running, so stop it by
its process id (`Get-CimInstance Win32_Process` and `Stop-Process`). An orphaned indexer keeps
writing into the database the suites are using.

**Tests:** each sink's test checks its burn with a vault. `test/burns.test.ts` covers
settlement. `test/chain/reconcile.chain.test.ts` runs a scripted day and plants a difference.

### The vault page

Decision 0051, milestone 10g. VAULT in the main menu shows the coin in the game, the linked
wallet and what it holds, the vault's address to deposit to, the deposits and withdrawals, and
the warnings. A withdrawal takes two clicks, then the browser opens at `/withdraw?code=` for
the wallet to sign. The code is `VaultBook`, `VaultFlow` and `VaultMoney` in
`src/domain/account/`, drawn by `VaultPanel`.

**End to end, against a live server, indexer and signer on Anvil:**

```powershell
$env:DESCENT_API_URL = "http://127.0.0.1:8080"
tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    res://tools/vault_smoke.tscn -- --tokens=500
```

The smoke prints a `CODE=` for a wallet to sign in with. It then waits for a deposit to that
wallet's account, withdraws `--tokens`, and prints a `WITHDRAW_CODE=` for the wallet to sign. A
new account's withdrawal waits for `npm run withdrawals -- approve <id>`. Mine blocks until it
prints `VAULT SMOKE PASS`. It never opens a browser.

**Captures:** `tools/capture_menu.tscn` captures the vault offline, filled, and at each step of
a withdrawal (`13_vault_offline` to `19_vault_arrived`).

### Usernames

Decision 0052, milestone 11a of the Phase 11 plan. Once a wallet signs in, the wallet panel asks
for a name if the account has none. Any signed-in account can choose or change its name from
the same panel.

**Where the rules live:**
- `services/game-api/content/names.json` holds the reserved and offensive words. The service
  reads it once, the first time it checks a name, so restart it after an edit. The note at its
  top explains the two kinds of list.
- `USERNAME_RULES` in `src/accounts/usernames.ts` holds the 30 days between changes and the 30
  days a given-up name is held. Both are the owner's placeholders.
- The game checks only a name's shape as it is typed, in `UsernameChoice`
  (`src/domain/account/username_choice.gd`). It leaves every other rule to the server.

**Checking:**

```powershell
cd services\game-api; npx vitest run test/usernames.test.ts; cd ..\..
.\scripts\run_tests.ps1 -Path res://tests/unit/username_choice_test.gd
.\scripts\run_tests.ps1 -Path res://tests/integration/wallet_panel_test.gd
```

The wallet smoke ("Wallet sign-in", above) ends by naming the fresh wallet's account through the
game's own code, then checks that the server refuses a reserved name. `tools/capture_menu.tscn`
captures the naming step (`12a_wallet_name_typing` to `12d_wallet_named`).

**A local server needs migration 0019:** run `npm run migrate` before starting it.

### The instance server

Decision 0053, milestone 11b. The game itself, run headless, runs one floor for up to eighteen
players: their movement through Netfox, their doors, and the light and sight of each. It tells
each player only what that player can see.

**Playing it by hand.** Two windowed players against a server on this machine:

```powershell
node game/tools/dev_instance.mjs                 # --seed=<n> --floor=<n> --dark to vary it
```

The launcher makes a fresh ticket secret, starts the server with it, mints a ticket for each
player as the service will in 11c, and starts both. WASD walks, Shift sprints, F lights and puts
out the torch, E opens a door in reach, and Escape leaves.

**Running a server yourself:**

```powershell
$env:DESCENT_INSTANCE_SECRET = "<at least 32 characters>"
tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    res://src/scenes/net/instance_server.tscn -- --instance=dev --seed=42 --port=7777
```

A player then joins with `-- --join=127.0.0.1:7777 --ticket=<ticket>` on the game's command line,
or `DESCENT_JOIN` and `DESCENT_TICKET`. A ticket is `base64url(payload).base64url(signature)`;
`mint()` in `game/tools/dev_instance.mjs` shows how one is made. The secret never goes in the
repository.

**The smoke test.** About a minute:

```powershell
node game/tools/instance_smoke.mjs
```

It starts a server with the floor's lamps out, plus scripted players (`tools/instance_probe.tscn`,
which prints one JSON line per thing it is told). It checks that two players see each other by
torchlight and lose each other in the dark, that nothing of either reaches the other in the dark,
that a sprint is capped at a sprint whatever the steering says, that the server answers for doors,
that a forged ticket is refused, that the game itself comes in headless, walks and leaves cleanly,
and that no process prints a script error. CI runs it after the GdUnit suite.

**Pictures.** `node game/tools/dev_instance.mjs --capture=<folder>` runs one windowed player
through steps, with a scripted second player, and keeps a picture every second and a half. A
development build of the game takes `--steps=` (as `ScriptedPlayer` reads them) and
`--capture=<folder>` on its own command line too.

**Traps found building it:**
- **Node exports need `node_paths`.** A node-typed export set in a scene file needs
  `node_paths=PackedStringArray("<name>")` in the node's header, or the path never becomes a
  node. Netfox's `RollbackSynchronizer` silently did nothing until it had one.
- **Root names must match.** RPCs find nodes by path, so the server's scene, the probe's and the
  player's all name their root `Instance` and keep `World/Delvers` and `Feed` in the same places.
- **The server's visibility controller has no glow.** A controller's own glow is a light at its
  viewer, and a server has no viewer: its scene gives it a profile with no glow, or the floor's
  origin would be lit for everyone.
- **GdUnit suites share their variables between tests.** Reset anything a test changes in
  `before_test`.

### Matchmaking

Decision 0054, milestone 11c. `POST /v1/play` seats a player at once in the fullest instance
still taking parties, or starts one, and answers with where to go and a ticket. The game asks it
from the PARTY panel's ENTER THE DARK TOGETHER, which shows only while the game is online.

**Turning it on.** Online play is off until the service has a ticket secret. Locally:

```powershell
cd services\game-api
$env:INSTANCE_TICKET_SECRET = "<at least 32 characters>"   # and the usual DATABASE_URL, REDIS_URL
npx tsx src/index.ts
```

The local launcher starts instance servers as children of the service, from the repository's
`tools/godot` and `game` unless `INSTANCE_GODOT` and `INSTANCE_GAME_PATH` say otherwise. It
listens on ports from `INSTANCE_PORTS`. A new instance takes parties for
`INSTANCE_JOIN_WINDOW_SECONDS` (240) and up to `INSTANCE_MAX_PARTIES` (6). See `.env.example`.

**The smoke test.** About two minutes, against the local database:

```powershell
node game/tools/play_smoke.mjs
```

It runs the real service with a thirty-second window and checks:
- a nameless player is asked for a name;
- two players share an instance at entrances far apart;
- a player who walks off and drops is stood again exactly where they were held;
- the service hears what the instances report;
- a late player starts another instance.

It needs Docker's PostgreSQL and Redis, so it is not in CI. `instance_smoke.mjs` is.

**What to know:**
- **Entrances** are chosen by `EntrancePicker`, and who comes in where by `InstanceRoster`. Both
  are pure and unit-tested.
- **The instance's own credential** is a token in `DESCENT_INSTANCE_TOKEN`, which the service
  keeps only as a hash. An instance server started by hand has none, and reports nothing.
- **A service killed outright** cannot stop its instance servers. They end themselves once empty
  after their window, and a restarted service marks instances left from before as ended.

### Runs in instances

Decision 0055, milestone 11d. Online, every run is played in an instance. The camp's DESCEND asks
`POST /v1/play` with the packed bag and safe box, and the instance server runs the floor:
- creatures and combat;
- loot, and the pack;
- the gate and the stairs.

It reports what happened to the service under its own credential: the floor's sources, every
opening, pick-up and putting down, and how each run ended. The service rolls every source from the
instance's own loot seed and keeps every item.

**Trying it by hand.** With the service running as under Matchmaking, go to the camp, pack, and
DESCEND. Or start an instance server with no service behind it. It then rolls loot by the offline
rules from its own seed and keeps nothing, which is how the instance smoke runs:

```powershell
$env:DESCENT_INSTANCE_SECRET = "<at least 32 characters>"
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game `
    res://src/scenes/net/instance_server.tscn -- --instance=dev --seed=4242 --port=17555 --test-hooks
```

The game joins it with `-- --join=127.0.0.1:17555 --ticket=<ticket>`. In a development build, a
`--steps=` list may include `warp:<kind>` (container, creature, body, item, gold, remains, key, exit,
stairs), which an instance started with `--test-hooks` answers by standing the player beside the
nearest one.

**The smoke tests:**
- `node game/tools/instance_smoke.mjs` (in CI). The darkness checks of decision 0053, then a lit
  instance with test hooks where:
  - one player strikes another down, searches the remains and takes from them;
  - one fights a creature;
  - one leaves through the gate;
  - one goes down the stairs.
- `node game/tools/play_smoke.mjs` (local database). Matchmaking, then against the real service:
  - a player carries a sword in, opens a chest the service rolls, and leaves through the gate;
  - an insured ring left by walking away goes home when the instance ends.

**Settings:**
- `INSTANCE_TEST_HOOKS=1` starts instance servers with `--test-hooks`. For tests; a testnet server
  refuses to start with it.
- `ALLOW_CLIENT_RUNS=1` lets a player's machine drive its own run through `/v1/runs` again, as
  before decision 0055. The test suites turn it on; nothing else should, and a testnet server
  refuses it.

**What to know:**
- **Server decisions that move a delver** (a guard's stamina, a stagger, a death) are written
  against the tick they happened on, and sent to the player's machine to be run the same. Never
  change a `NetDelver`'s rollback state outside the rollback loop: Netfox puts back each tick's
  recorded state before running it.
- **Swap a delver with `free()`, not `queue_free()`.** It is the instance server's job when a
  player drops, comes back, warps or goes down the stairs. A node left out of the tree until the
  frame's end is still reached by signals already under way and by messages in flight, and Netfox
  then calls into it with no `multiplayer`.
- **A fallen delver stays in the tree, unseen,** until its player leaves, so the input their
  machine still sends has somewhere to go.
- **A body is drawn as far through its fall as it has got.** The server lays a fallen delver's
  remains in place of the falling delver after `InstanceActs.FALL_SECONDS` (1.5 s), halfway
  through the 3-second death clip, so the remains carry the tick the fall began (`fell`) and the
  way the delver faced (`f`), and every view answers `fallen_for()` by going on from there
  (`CharacterArt.fallen_for`). A creature that is dead in the first word a player is sent of it
  lies still. A view that starts a death from its first frame shows the body getting up and dying
  again.
- **A creature mirror must know what it is before it enters the floor.** The 3D view reads a
  thing's pictures as it enters and watches only its direct children, so a look dressed later is
  never drawn.

### Parties and skulls

Decision 0056, milestone 11e.

**Parties in the menu** are the service's: `GET /v1/party`, `POST /v1/party/invites` with
`{username}`, `.../invites/:id/accept` or `decline`, and `POST /v1/party/leave`. The PARTY panel asks
again every three seconds while it is open. A party's members are seated in the same instance,
whoever presses PLAY first, and come in at the same entrance.

**Parties in the dark** are the instance server's (`InstanceParties`):
- a right-click on a player in sight offers *Invite*;
- the invited player answers with Y or N within thirty seconds;
- *Leave party* is under the bars.

Their messages go through `TalkFeed` (node `Talk`), beside the `SightFeed`, which had reached the
lint's twenty public methods.

**Skulls:**
- The instance server judges each killing (`KillJudge`) and reports it with the settlement.
- The service sets the killer's `red_skull_games` (3) or `purple_skull_games` (10).
- Any run of five minutes or more counts both down, except the run that earned a skull.
- `GET /v1/account` and the instance loadout carry them; `SkullMark` draws them beside a name.

**Trying it:**
- the instance smoke's Jay, Kit and Lark invite, accept and kill;
- the play smoke's Hale and Iris make a party in the menu.

In a development build, a `--steps=` list may include `invite` (the probe) and `accept` or `decline`.

### Chat

Decision 0057, milestone 11f.

**In play:**
- Enter opens a line, and Enter says it; Escape gives it up. Begun with `/p `, it goes to the party.
- Right-click a player in sight for *Invite*, *Mute*, *Block* or *Report* (`PlayerMenu`).
- While writing, right-click a line in the list to mute or report whoever said it.
- The settings' TALK tab hides or shows the milder words.
- The camp's PARTY page lists whom the player blocked, to unblock (`BlockedPanel`).

**The pieces:**
- The instance server's `InstanceChat` (node `Chat`) decides who hears each line: `ChatRules.carries` for range and walls, the sight ledger for seen or unseen. `ChatRoom` holds the pace, mutes, blocks, the last lines said to each player, and reports. `ChatFilter` holds the words hidden.
- It all goes through `TalkFeed`: `say`, `act`, `hear` and `give_words`.

**The word lists** are the service's:
- `content/names.json` `offensive`: the slurs, hidden from everybody;
- `content/chat_words.json`: the milder words, hidden if the player chooses.

An instance server asks for both at `GET /v1/instances/:id/chat-filter`, and carries nothing said until it has them. With no service, it reads both files from `../services/game-api/content` beside the game.

**The service** keeps:
- blocks: `GET /v1/blocks`, `POST /v1/blocks {username}`, `POST /v1/blocks/:id/unblock`; and from instance servers, `POST /v1/instances/:id/blocks`;
- reports: `POST /v1/instances/:id/reports`, in `chat_reports`, deleted after thirty days by the hourly `forget` sweep in `index.ts`.

**Trying it:**
- the instance smoke's third instance, where Mira, Nell, Oak and Pell talk, block and report;
- the play smoke's Hale and Iris, against the real service.

In a development build, a `--steps=` list may include:
- `say:<words>`, with underscores for spaces and `/p_` for the party;
- for the probe, `mute`, `unmute`, `block` and `report`, about the nearest player, or `mute:line` and `report:line`, about whoever said the last unseen line.

### Voice

Decision 0058, milestone 11g.

**In play:**
- Hold V to speak aloud. A seen speaker has three bars beside their name.
- The settings' TALK page turns voices on or off, and sets their volume and the microphone.

**The pieces:**
- `VoiceMic` (node `Mic`) encodes 20 ms Opus frames with TwoVoIP while the key is held. Its encoder is made when the floor opens.
- `VoiceFeed` (node `Voice`, in all three scenes) carries frames unreliably, in order, on channel 2.
- The instance server's `InstanceVoice` (node `Speech`) passes each frame on: checked by `VoiceRules.is_voice`, held to sixty a second by `VoiceTraffic`, judged by `VoiceRules.reach` and chat's mutes and blocks.
- `VoiceSpeakers` (node `Speakers`) decodes and plays each stream, on the `Voice` bus, or `VoiceMuffled` for one through a wall.

**The library** reaches scripts only through `ClassDB`, so a build without it still runs. After adding or upgrading it, run the headless import twice. The second run loads the extension at start, as the editor does, and would have caught 6.6's crash.

**ENet's throttle** on unreliable packets is turned off on every connection (`InstanceLink.keep_unreliable`). Left on, it dropped most of a voice, and Netfox's inputs, while a floor was first shown.

**Trying it:**
- the instance smoke's fourth instance, where Quill speaks to Rook, floods, sends junk and is muted;
- in a development build, the probe's `voice:<seconds>`, `flood` and `junk` steps. `voice` speaks a tone through the game's own encoder.

To look at it windowed without sound, start the game with `--audio-driver Dummy` before the `--`.

### Load, floods and reconnects

Decision 0059, milestone 11h.

**The load test** puts eighteen players in one instance for a minute, and judges what the server reports:

```powershell
node game/tools/instance_load.mjs                     # 12 bots and 6 real players
$env:LOAD_BOTS=0; node game/tools/instance_load.mjs   # all 18 real, for a machine with cores enough
```

- **The server's report.** Every ten seconds the instance server prints `INSTANCE LOAD ...`: players, connected, bots, ticks, passes (mean, worst, slow), frames, physics, rollback, and the parts of a look.
- **What a bot is.** Bots come from `--test-hooks --bots=<n>` (`InstanceBots`): players the server simulates and looks for, telling them nothing.
- **Cores.** The tool pins the server to half the cores and the players to the rest.
- **Headroom** is reported beside the checks as a target, not tested.

**The sight benchmark** times looks alone:

```powershell
.	oolsgodotGodot_v4.7.1-stable_win64_console.exe --headless --path game res://tools/sight_bench.tscn -- --players=18
```

**Floods.** `RpcGate` holds each request kind to an allowance. A machine refused a hundred times in five seconds is let go (`InstanceServer.admit`). The probe's `spam:<count>` floods.

**Reconnects.** A fresh ticket for a player still connected takes over (`_displace`), and six connections are kept spare.

**Sight shortcuts:** things beyond sight are not asked about, nor lasting things told and unchanged. A still viewer keeps its polygon. Looks run on worker threads, spread over the ticks. Each shortcut has a test checking it against the long way; keep those tests passing if sight changes.

The probe's `warp:player:<name>` and `invite:<name>` make two test players meet and party wherever the floor put them.

### Trailer

`tools/trailer/trailer.tscn` directs the trailer: shots staged on real floors of every biome,
played by the game itself, with captions, cinema bars and music. Godot's movie maker records
it frame by frame, and ffmpeg (not part of the project) encodes the MP4:

```powershell
.\tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game `
    --write-movie trailer.avi --fixed-fps 30 res://tools/trailer/trailer.tscn
ffmpeg -i trailer.avi -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p `
    -c:a aac -b:a 192k -movflags +faststart the_descent_trailer.mp4
```

The trailer frames fights closer than play does through `ViewCamera.view_width`, which the
game itself never changes.
