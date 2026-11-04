# 0069: Characters and classes

Date: 2026-11-03
Status: Accepted. Milestone 13a of the [Phase 13 plan](../PHASE_13_PLAN.md): characters, and the
Knight and the Assassin. The Ranger (13b) and the Mystic (13c) are listed and not yet playable.

## Context

On 28 October 2026 the owner asked for a typical RPG class choice: a player chooses what kind of
fighter to be before playing, and starts with that class's basic weapons and stats. A character is
given its kit once; if it dies, the player makes another. Looks can be saved and applied again.

Before anything was built the owner was shown where this went against what was written, and
decided each point:

- **CLAUDE.md** says roles come from equipment ("equipment defined roles") and warns against "a
  generic stat driven action RPG". The bible says "there are no stats to put points into, because a
  delver is what they wear". The owner chose for a class to set base stats as well as a kit.
- **Phase 12's decision 4** kept magic to utility. The owner allowed damage spells, with mana and
  mana draughts (13c).
- **Death.** A death used to cost only what was carried. Now the character dies too.
- **An organ** fitted by surgery passes to the next character (the owner took the recommendation:
  losing one at every death would end organ surgery as a coin sink).

## Decision

### An account plays one living character at a time

- A character is a class, a look (13d) and when it was made ([Character]).
- The account keeps everything else: the stash, gold, coin, the skulls, the name and the organ.
- PLAY without a living character is refused (`needs_character`), and offline the camp will not
  go down without one. The camp asks for one on arriving, after a death, and at the door.
- A death or an abandonment ends the character, however much a relic or a policy brought home.
  This covers every way a run can end in one: the instance server's settlement, the client's own
  routes, a stale run closed, an instance swept, and a run left to expire. The camp then says who
  fell.

### A class sets the body's numbers

[ClassDefinition] holds health, stamina, mana, pace and carrying room. The numbers are fixed:
there are no levels and nothing to put points into. Gear still decides what a delver can do (a bow
shoots, a focus casts) and still adds to the numbers.

| | Health | Stamina | Mana | Pace | Carry |
|---|---|---|---|---|---|
| (before classes) | 130 | 100 | none | 100% | 22 |
| Knight | 160 | 90 | 20 | 95% | 26 |
| Assassin | 110 | 120 | 30 | 108% | 20 |
| Ranger (13b) | 120 | 110 | 30 | 104% | 22 |
| Mystic (13c) | 100 | 90 | 100 | 100% | 20 |

The numbers are placeholders until 13e.

[ClassEffects] gives a body its class:
- offline, on the player as each floor begins;
- online, on the delver the instance server stands, before it enters the tree, from the class the
  service names in the loadout;
- on the player's own machine, from the class in the server's stand message, so the steps it takes
  ahead of the server's word are the server's.

A body's authored profiles are kept, so a class given twice is not applied twice.

### The kit is given once, and is used and repaired, nothing more

- Making a character puts its class's kit in the stash: worn, below the middle of its range, and
  each piece marked with the character (`kit_of`).
- A kit piece is worn, packed, carried and repaired like anything else.
- It is refused at the quartermaster, the market, insurance, binding, re-rolls, dyes, light
  upgrades, and drops for another player in an instance.
- When its character dies, what is left of the kit is lost wherever it is: in the stash, still
  carried, or where the death dropped it. Nobody else ever carries it home.
- So the kit is given once, a new character never goes down with nothing, and no kit can be farmed
  by making and losing characters. A kit that will not fit in the stash is refused whole, and no
  character is made.

### Where it lives

- **Offline:** [PlayerProfile] holds the character and the fallen, at save format 7. A v6 save has
  no character, and its stash is untouched.
- **Online:** the service holds them. Migration 0026 adds the `characters` table (one living
  character to an account, enforced by a unique index) and `items.kit_of`.
- `POST /v1/characters` makes a character and mints its kit.
- `GET /v1/stash` answers the living character and the fallen.
- The instance server's loadout carries the class.
- The classes reach the service as `shared/schemas/classes.json`, exported from the Godot resources
  like every other schema.

## Consequences

- A death costs more than it did, by the owner's choice. The stash and coin are untouched.
- Runs a player's machine drives itself (`clientRuns`, a development mode) do not ask for a
  character; a death there still ends one.
- The Ranger and the Mystic are shown in the camp as coming. Their kits need the bow (13b) and the
  focus (13c).
- Every class has the mana it will spend from 13c. Nothing spends it yet.
