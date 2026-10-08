# 0060: The first descent

Date: 2026-10-08
Status: Accepted. Milestone 12a of the [Phase 12 plan](../PHASE_12_PLAN.md), its first.
- **Built and tested** on this machine, offline and online.

## Context

The plan's acceptance for 12a reads: "A new player is taught each core rule the first time it matters, once, and never told what the dark hides. A HOW TO PLAY page in the menu. Works offline and online."

Before this, the game taught almost nothing:
- The use key's prompt named what was in reach.
- The main menu had one line under each entry.
- The camp's screens listed their own keys.

Nothing said that the torch is the only light, that a shut door hides a room, or that dying loses what was carried. A first player found the darkness rule by dying of it, and learned nothing from the death.

The hard constraint is the game's first rule: **darkness conceals information**. A tutorial that says "a creature is near" of one standing in an unlit room breaks it as surely as drawing the creature would.

## Decision

### Ten first lessons, each told once

[`HintBook`](../../game/src/domain/ui/hint_book.gd) holds the lessons and the rules for telling them. It knows nothing of the floor.

| Hint | Its moment | Done when the player |
|---|---|---|
| The torch, and what the dark hides | Arriving on a floor | Lights, douses or sets down the torch |
| Doors | The use key's prompt names a door | Uses the door |
| Wind | Half of it spent | |
| A creature | The first living one the player can see | |
| Searching | The prompt names something to search or pick up | Searches or picks it up |
| The pack | The first search or pick-up | Opens the pack |
| The draught | Health down to half | Drinks |
| The stairs | Seen | |
| The gate | Seen | |
| What a death costs | Dying | |

How a hint behaves:
- **Its line.** It appears in a framed line near the top of the screen, under the floor's name and the keys carried, and above the banner. It names each key as it is bound now, in the light's colour: "[F] lights or douses it."
- **How long it stays.** It stays until the player does what it says, or for ten seconds, but never less than three, so one done at once can still be read.
- **Its turn.** A hint offered while another shows waits its turn.
- **Done early.** A hint done before its turn still comes, but only for the three seconds.
- **Told means shown.** A hint is told when it reaches the screen. One that never did comes again the next time its moment comes.

### The darkness rule decides every moment

[`HintWatch`](../../game/src/scenes/ui/hint_watch.gd) notices the moments. Every one is something the player is shown, or does, never something that merely exists.

**Offline:**
- **A creature** must be one its [`Concealable`](../../game/src/scenes/vision/concealable.gd) does not hide: lit, or within dark vision, and in line of sight. A creature in an unlit room is never a moment, however near. The same goes for one lit behind a wall, or one already dead.
- **The gate and the stairs** are architecture and never concealed. They are looked for in the player's own [`VisionField`](../../game/src/domain/vision/vision_field.gd): five points across each, any of them lit and in line of sight.
- **Doors and searching** follow the use key's prompt. The prompt only names what the player can see, since concealed things are never a target.

**Online**, hints come from the instance server's feed like everything else:
- A creature, the gate or the stairs is a moment when the server shows it. The server shows a creature only while it is seen, and the gate and stairs once seen ([0053](0053-the-instance-server.md), [0055](0055-combat-creatures-and-settlement-on-the-server.md)).
- A machine that is told nothing of the dark can tell its player nothing of it either.

### Hints wait for a screen that can be read

A moment is noticed whenever it comes. Its hint waits while the floor is covered:
- the floor's name across the screen;
- the pack;
- the map;
- the menu;
- online, the chat box.

So no hint is told to a screen nobody can read. **Death** is the exception: it is told at once, over everything. The first time, the floor waits six seconds before the camp so it can be read, where it otherwise waits one and a half offline and four online. A death in the open pack now shuts the pack, so the hud is seen at all.

### Remembered in the settings, not the profile

The plan said the profile would keep the hints told. They are kept in the settings instead (`hints_seen`, `hints_enabled`):
- A lesson is about how the game plays, like a key a player chose. It is not something they own.
- The settings file is read before any profile and needs no account. Online, the profile is the server's.

A hand-written settings file can name only hints the game has, each once.

### HOW TO PLAY

[`HowToPlayPanel`](../../game/src/scenes/ui/how_to_play_panel.gd) is the second entry of the main menu. It has five pages, on the settings' plate:
- **KEYS:** every key as bound, read from the input map as it is drawn, so a key rebound in the settings is named right at once.
- **THE DARK:** what lights, what hides, being seen.
- **A RUN:** going down, the pack, the gate and the stairs, death, parties.
- **THE CAMP:** the stash, repair, insurance, binding, the crucible, the market.
- **HINTS:** hints on or off, and telling them all again.

The menu's rows moved four pixels closer so ten entries clear the line under them.

### Scripted runs are tools

The instance smoke plays the game itself headless with `--steps=`. It was writing into the real save folder, and with hints it would have marked them told for whoever plays on that machine. [`SaveService.is_test_run`](../../game/src/autoload/save_service.gd) now treats a run with scripted steps as a tool, so it uses the test folder like every other tool.

## Tests

| Suite | What it covers |
|---|---|
| `hint_book_test.gd` (15) | Shown on the next tick and told; never twice; told before, never again; off, nothing; unknown, refused; ten seconds; done at once, still three; done late, goes soon; waiting in turn; done before its turn, three seconds; death over the hint showing; fading in and out; keys named as bound, and an unbound one; every line fits the screen with a long key name |
| `hint_watch_test.gd` (12) | **A creature in the dark is never a moment**; lit and in sight it is; lit behind a wall it is not; dead it is not; **the gate unlit, or lit behind a wall, is never a moment**, and seen it is; online only what the server shows, and never a dead creature; the prompt on a door or something to search; searching brings the pack, pressing does what a hint says; hurt and winded; waiting through the banner and a covered floor, then shown and kept in the settings; death over everything, told once; hints off |
| `how_to_play_test.gd` (5) | Opened from the menu and shut with Escape; the last entry clears the line under the list; keys as bound and a rebound key at once, mouse buttons included; pages turn round, every line fits the plate, the keys page scrolls; hints off and told again |
| `game_settings_test.gd` (+2) | Hints told and hints on come back as written; a hand-written file names only real hints, each once |

**Deliberate breaks:** three were made, and each was caught:
- a creature's concealment ignored, so one in the dark was told of ("a hint told of a creature the dark hides");
- the gate looked for by line of sight alone, without light, so an unlit gate was told of;
- online, a dead creature taken for a living one.

**Captures:** `capture_interface` adds the torch's lesson on arriving and a door's at the prompt. `capture_menu` adds the KEYS, THE DARK and HINTS pages.

**Online, by eye:** the game was played windowed against a local instance server with its test hooks on, keeping a picture every second and a half. It showed, in order:
1. the torch's lesson after the floor's name;
2. the creature's lesson once the server showed a creature beside the player;
3. what a death costs, over the banner, when the creatures killed the scripted player, who does not fight.

**Everything else:**
- The whole suite (2013 cases) passes.
- The instance smoke passes every check, among them "the game itself came in, walked its steps and left cleanly" and no script errors anywhere.
- gdlint and gdformat are clean on all 600 files.

## Consequences

- **A new player is taught by playing.** Ten lessons, at most ten seconds each, told once on this machine. A player who already knows a rule sees its lesson for three seconds at most.
- **Hints are per machine.** Two players sharing a machine share what has been told. Telling them all again is one press on the HINTS page.
- **Several accounts on one machine** likewise share the lessons, and that is intended. A lesson is about the game, not the account.
- **The words are placeholders** the owner may change. They are in one table in `HintBook.WORDS`, and the HOW TO PLAY pages in `HowToPlayPanel.WORDS`.
- **The camp teaches nothing new.** Its screens keep the key lines they had.

## Questions for the owner

1. **The words.** Every hint and every page is a placeholder. Reword them freely.
2. **A guided first floor?** The lessons arrive as play brings them. A hand-built first floor, with a lit room, a door, one creature and a gate close by, would bring them in order. That is content of its own, and could be added as a milestone of its own if wanted.
3. **Hints in the camp?** The camp's screens could tell their own first lessons in the same way: the quartermaster, the crucible, the bench.
