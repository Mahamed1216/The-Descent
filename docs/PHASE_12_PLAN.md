# Phase 12 plan: content and polish

Date: 8 October 2026
Status: Accepted. The owner settled the five decisions at the end on 8 October 2026, taking every recommendation. 12a, the first descent, is built and committed ([0060](decisions/0060-the-first-descent.md)). 12c, telemetry and crash reports, is built with the beta track ([0063](decisions/0063-telemetry-and-crash-reports.md)), not yet committed.

## What Phase 12 is for

**From the roadmap:** expand rooms, biomes, weapons, sets, monsters, organs, audio, effects, onboarding, accessibility, performance, telemetry, balancing and marketplace UX.

**From the bible:**
- **Weapon families.** It names ten: swords, daggers, axes, hammers, spears and polearms, bows, crossbows, shields, fist weapons and magic focuses.
- **Organs.** It names eight: Eye of Cthulhu, Golden Heart, Vampire Heart, Leviathan Lung, Spider Spine, Titan Spine, Oracle Brain and Dragon Eye.
- **Relics.** It names five: Gatekeeper, Horizon, Bellringer, Nothing and Hands of Atlas.
- **Armour sets.** It names four: Knight, Assassin, Archer and Thief.
- **Ways out.** "Some open periodically, need keys, require an item, follow a boss, or allow only one player."
- **Hidden biomes.** It names ten, from the Drowned Temple to the Celestial Observatory.
- **What remains**, in its own words: "Onboarding, accessibility, telemetry and balancing remain."

**Carried over from Phase 11:**
- **Headroom.** A full instance holds, but a pass takes 27 to 29 ms of a 33 ms tick (decision 0059).
- **Open questions.** Decisions 0055 to 0059 leave questions with the owner.

## What exists to build on

| Content | Built | Named by the bible |
|---|---|---|
| Weapon families | four: swords, daggers, axes, hammers. 19 weapons, and 4 shields | ten |
| Armour | 47 pieces; Knight, Assassin, Archer and Dragonscale sets | Knight, Assassin, Archer, Thief |
| Organs | 3: Eye of Cthulhu, Oracle Brain, Spider Spine | 8 |
| Relics | 1: the Pallid Seal | 5, none of them the Seal |
| Creatures | about twenty, across the seven biomes | |
| Biomes | all seven on the ladder | and ten hidden |
| Ways out | one: the gate | five kinds |
| Traps | spikes, caltrops, flame jets, gas vents, curse sigils, alarm glyphs | |
| Onboarding | the prompt for E, the map, the menu's hint lines | |
| Accessibility | every key rebindable; volumes | |
| Telemetry | none | |

The rules any new content must keep:
- **Darkness conceals.** Nothing new may tell a player what the dark hides: no hint, caption, marker or projectile.
- **The server decides online.** Every new rule runs on the instance server, from data the player's machine cannot touch.
- **Rare things change rules.** An organ or a relic changes how the game is played, not just its numbers.

## The milestones

| | Milestone | Needs | Acceptance |
|---|---|---|---|
| 12a | The first descent | nothing new | A new player is taught each core rule the first time it matters, once, and never told what the dark hides. A HOW TO PLAY page in the menu. Works offline and online |
| 12b | Accessibility | nothing new | Interface scale. Rarity told apart without colour. Captions for what is heard, and only what is heard. Less shake and flash. Sprint and block as toggles |
| 12c | Telemetry and crash reports | decision 1 | Nothing leaves a machine until its player says yes. Run summaries, performance samples and crash reports kept by the chosen service for a set time. Deletable on request |
| 12d | Organs, the rest | nothing new | Golden Heart, Vampire Heart, Leviathan Lung, Titan Spine and Dragon Eye: each a rule changed at a cost, installed by surgery, played the same offline and online |
| 12e | Reach and range | decision 3 | Spears that reach and catch on walls. Bows and crossbows that aim, draw or reload, and spend ammunition. Projectiles simulated by the instance server. A shot into the dark tells the shooter only what they see or hear |
| 12f | Fists, a focus, the Thief set | decision 4 | Fist weapons that shove and climb. A focus of utility magic, never damage. The bible's Thief set, rewarding interaction, secrets and escape |
| 12g | Relics | 12e | The five the bible names, each a tactic rather than a multiplier |
| 12h | The ways out | nothing new | Gates that open on a cycle, that need a key, that take an offering, that follow a guardian, and that let one through |
| 12i | Hidden floors | decision 5 | The chosen hidden biomes as rare floors, each with its own rooms, creatures and treasure |
| 12j | Headroom | decision 2 | A full instance with a pass well inside a tick, on the same machine, by the route chosen |
| 12k | Balance and the market | 12d to 12i | A combat and economy pass on the simulation, the numbers put to the owner. The Night Market searched, filtered and charted |
| 12l | Effects and sound | nothing new | Hits, guards, spells, traps and the new weapons seen and heard; new sounds for the hidden floors |

Each milestone ends as Phase 11's did: a decision, the threat model where it touches it, tests, deliberate breaks, and the report of what works, the files, how it was verified, its limits and the next step.

## The design

### 12a: the first descent

A new player learns the game by playing it, not by reading it.

- **Hints.** Each core rule is told the first time it matters, in a line at the top of the screen that stays until the player has done it, or for ten seconds. Then it is never told again. The rules:
  - the torch, and what the dark hides;
  - doors;
  - sprinting and stamina;
  - the first creature seen, and the guard and the dodge;
  - searching and picking up;
  - the pack and its weight;
  - the draught;
  - the stairs and the gate;
  - what a death costs.
- **What a hint is triggered by.** A hint follows only from what the player is shown or hears, never from what exists. "A creature is near" is never said of one the dark hides. Online, hints come from the instance server's feed like everything else, so they cannot know more than the player does.
- **Remembered.** The settings keep which hints have been told on this machine, rather than the profile as first planned: a lesson is about how the game plays, like a key a player chose, and the settings need no account (decision 0060). The HOW TO PLAY page turns hints off and can tell them all again.
- **HOW TO PLAY.** A page in the main menu: the keys as the player has bound them, the rules of darkness, extraction and death, and what the camp offers. It is drawn by the same pixel interface as everything else.

### 12b: accessibility

- **Interface scale.** The interface can be drawn larger, at 2x or 3x its pixels, for large screens and tired eyes.
- **Rarity without colour.** A rarity's mark, a letter and a shape, beside its colour wherever an item's name is written.
- **Captions for sound.** "Footsteps, east", "a door, near". Only what the hearing rule lets the player hear, from where it lets them hear it: a caption never carries more than the sound would. Off by default; on for players who cannot hear the game.
- **Less shake and flash.** Sliders for camera shake and for flashes from fire and blows.
- **Toggles.** Sprint and block can be toggled rather than held.
- **The darkness rule holds.** No brightness or contrast setting can lift the black of what is unlit, since that black is masked, not just dark.

### 12c: telemetry and crash reports

- **Consent first.** Asked once, at the first launch. Nothing is sent before a yes, and the settings can change the answer at any time.
- **What is sent:**
  - a summary of each run: depth, outcome, time, and the cause of a death;
  - performance samples: frame time and the instance's load;
  - crash reports, with paths and names removed.

  Never chat, voice, wallet addresses or anything typed.
- **Where it goes:** decision 1.
- **Kept** for ninety days, and deleted with an account on request.

### 12d: the rest of the organs

Each organ changes a rule, and each costs something:

| Organ | The rule it changes | Its cost |
|---|---|---|
| Golden Heart | gold carried protects: a death drops half of what is carried, not all | heavy: weight that rises with gold carried |
| Vampire Heart | blows landed heal | no healing from draughts or rest |
| Leviathan Lung | gas and flooded floors hold no terror; breath held through vents | sprinting costs more |
| Titan Spine | carries far more, and shoves what others cannot | slower, and loud |
| Dragon Eye | sees heat through walls: living things a short way through stone | blinded by bright fire |

Each is installed by surgery as now, and taken out the same way. Each is composed into the player's effects by the same code offline and on the instance server.

### 12e: reach and range

- **Spears and polearms** strike further. A swing that meets a wall stops there, so they rule a corridor and are clumsy in a crowded room.
- **Bows** draw, and a full draw flies further and hits harder. Holding the draw costs stamina.
- **Crossbows** are loaded slowly, and loosed at once.
- **Ammunition** is arrows and bolts: items that take bag space, and that can sometimes be picked up again (decision 3).
- **Projectiles**, online, are simulated by the instance server. They fly as physics says and stop at walls and shut doors.
- **Into the dark.** A shot loosed into the dark hits what is there. The shooter is told of a hit only if they see it, or hear it by the hearing rule, so a bow is no way to find what the dark hides. The bible's "bows reward vision" is kept literally.

### 12f: fists, a focus, the Thief set

- **Fist weapons** are fast, need no hand free of a torch, shove a body back, and let a delver climb a wall's ledge (decision 4 settles the magic).
- **A focus** casts utility only: a light thrown into a room, a moment's hearing sharpened, a door held. It never does damage in this phase.
- **The Thief set** rewards interacting:
  - quicker searches and quieter lockpicking;
  - more room in the bag;
  - at four pieces, a trap seen before it is stepped on;
  - at six, a way out one second quicker.

### 12g: relics

The five the bible names, each a tactic, not a multiplier:

| Relic | What it does |
|---|---|
| Gatekeeper | a tower shield planted to stand as a wall |
| Horizon | a bow that shows distant targets while held at full draw, within the darkness rule: only those lit |
| Bellringer | a hammer whose blows ring out across the floor, drawing everything that hears |
| Nothing | a dagger that makes no sound at all |
| Hands of Atlas | gauntlets that change how weapons and objects are handled |

### 12h: the ways out

- **The cyclic gate** stands open a minute in every five.
- **The locked gate** opens to a key found on the floor.
- **The offering gate** takes an item of a kind it names.
- **The guardian's gate** opens when its guardian falls.
- **The lone gate** lets one through, then closes for a while.

A floor has two or three kinds, so where to go out is a choice.

### 12i: hidden floors

A descent past the fourth floor sometimes leads, by a hidden stair, to a floor of a hidden biome instead of the next. Each hidden biome has:
- its own rooms and creatures;
- its own treasure, among it the rarest things in the game.

Which biomes, and how many, is decision 5.

### 12j: headroom

Decision 2. The recommended route moves the visibility polygon into native code. It is the one part of a look that GDScript cannot make cheaper: 1.1 ms of a 2.3 ms look.

### 12k: balance and the market

- **Balance.** A pass on the economy simulation and on combat, with every new weapon, organ and relic in it. The numbers go to the owner before they mean anything in real value.
- **The Night Market** gains:
  - search by name and kind;
  - filters by rarity and price;
  - a chart of what an item has sold for.

### 12l: effects and sound

- **Seen:** hits, guards, fire, gas, spells and projectiles.
- **Heard:** the new weapons, gates and floors.
- **Sources:** CC0 sound packs as before, and procedural effects drawn in code like the rest of the game.

## Tests

| Milestone | Tests |
|---|---|
| 12a | A hint is told once, at the moment its rule first matters, and never of anything the dark hides. Hints are remembered across restarts. HOW TO PLAY shows the keys as bound |
| 12b | Every scale fits on screen. Every rarity is told apart in greyscale. A caption only for what the hearing rule lets through. Toggles work as holds do |
| 12c | Nothing is sent without consent. What is sent holds nothing on the deny list. Retention is enforced |
| 12d | Each organ's rule, its cost, and the same effect offline and on the instance server |
| 12e | Reach stops at walls. Draw and reload. Ammunition is spent. Projectiles are decided by the server. A shot into the dark tells the shooter nothing they cannot see or hear |
| 12f to 12i | Each rule as written, offline and online. Hidden floors generated from seeds |
| 12j | The load test's headroom target, met |
| 12k | The economy simulation with the new content; the market's queries |

## Dependencies, and why

- **None for 12a, 12b or 12d to 12i.** They build on what is there.
- **12c** needs no outside service: telemetry goes to our own (decision 1, settled).
- **12j** needs godot-cpp and a C++ compiler in the build, for the visibility polygon in native code (decision 2, settled). Each is explained when it is added.

## Risks

- **Scope.** This is the largest phase in the roadmap. It is ordered so that each milestone stands on its own and the game is better after each.
- **Darkness.** Captions, hints, projectiles, Horizon and the Dragon Eye all touch what a player may know. Each gets a test that it tells nothing the dark hides.
- **Balance.** Organs and relics that change rules can break the economy. 12k runs the simulation with all of them in before any number is approved.
- **Privacy.** Telemetry is personal data in most jurisdictions. Nothing is collected without consent, and a legal and privacy review comes before any public test.

## Decisions for the owner

**Settled, 8 October 2026.** The owner took every recommendation:
1. telemetry is opt-in, sent to our own service, and kept ninety days;
2. headroom comes from the visibility polygon in native code;
3. arrows and bolts are items;
4. magic is one focus of utility magic, with no damage spells;
5. three hidden floors, the Drowned Temple, the Crystal Cavern and the Forgotten Prison, are found past the fourth floor.

What was put to the owner:

1. **Telemetry.**
   - **Recommended:** opt-in, sent to our own service, kept ninety days. Nothing leaves our own servers, and nothing new is added.
   - **Alternatives:**
     - a crash-reporting service such as Sentry, under a data processing agreement: richer crash reports, but a third party;
     - none until Phase 13.
2. **Headroom for a full instance** (from decision 0059).
   - **Recommended:** the visibility polygon in native code, a GDExtension of our own. It adds a C++ toolchain to the build, and should give the headroom on the same machines.
   - **Alternatives:**
     - more cores for each instance;
     - fewer players an instance, for instance twelve.
3. **Ammunition.**
   - **Recommended:** arrows and bolts are items that take bag space, and some can be picked up again. Ranged weight then competes with loot, as the bible's weight rules want.
   - **Alternative:** unlimited, paid for in stamina.
4. **Magic in Phase 12.**
   - **Recommended:** one focus of utility magic (light, hearing, holding a door) and no damage spells, as the bible puts magic: "utility, control, support, perception, and terrain".
   - **Alternative:** damage spells as well.
5. **Hidden floors.**
   - **Recommended:** three of the ten as rare floors: the Drowned Temple, the Crystal Cavern and the Forgotten Prison, each a sometimes-found stair past the fourth floor.
   - **Alternatives:**
     - all ten, as smaller hidden rooms within ordinary floors;
     - none in this phase.

**Placeholders the owner may change:** the hints' wording, telemetry's ninety days, and every organ and relic cost until 12k.

**Before any public test:** a legal and privacy review of telemetry consent, beside the one Phase 11 needs for chat and voice.
