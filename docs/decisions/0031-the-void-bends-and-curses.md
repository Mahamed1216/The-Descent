# 0031: The Void bends, and curses

Date: 2026-10-03
Status: Accepted. Milestone H6. The fifth biome built on [0026](0026-biomes-are-data-and-the-warrens-poison.md).

## Context

The design bible makes floors 16 to 18 The Void: reality-bending rooms, curses, assassins and
ancient organs. Each has to be a rule a player learns, not a picture, and none of them may
weaken the darkness rule.

## Decision

### Reality bends: rifts and gloom

- **Rifts** open where a room is written with them (`RoomDefinition.rifts`) and are paired
  across the whole floor when it's built, in an order drawn from the floor's seed. Stepping
  into one carries a delver out of its twin, wherever that opened: not where it looks as if
  it should lead, and the same every time the floor is built. A rift rests after use so it
  can be stepped off. It gives off its own cold violet light, a landmark the darkness rule
  allows as environmental light.
- **Gloom** (`RoomDefinition.gloom_rects`, `Gloom`) swallows light. A torch carried into it
  keeps only a third of its reach (`Torch.gloom`), and the game reveals only by what is left,
  not just by what is drawn. Darkness becomes a place: somewhere to hide, and somewhere to be
  found by something that sees in the dark. It lies on the floor as a low black pall.

### Curses

A curse (`Curse`, on every `Combatant`) makes every blow that lands land 35% harder for as long
as it lasts, up to a minute, and wears off on its own. Only **blessed water**
(`DraughtItem.lifts_curse`) lifts it sooner; a healing draught closes wounds and does nothing
for a curse. Curses come from a **hollow witch's hex** (`AttackDefinition.curse_seconds`),
thrown from range and lighting its own way, and from **curse sigils** cut in the floor. The
health bar turns cold blue while cursed.

### Backs and assassins

A blow can land harder at a back (`AttackDefinition.backstab`). The combatant decides whether
a blow came from behind the shoulders, for delvers and creatures alike, so the player's
**voidglass dagger** gets the same rule as the void assassin's blades.

A **void assassin** is a shadow until a delver is within 150 pixels of it, whatever the light
(`EnemyDefinition.seen_within`). It strikes harder from behind, then blinks away through the
dark (`blinks_after_hit`). A **rift horror** doesn't walk to its prey; it steps through the
Void to just short of it (`blink_reach`). A blink only goes to open floor along a line that
crosses no wall or shut door (`Enemy.blink_to`), and leaves a flash of violet light where it
left and where it arrived.

### An ancient organ

The **Oracle Brain** senses the eyes of every creature within 320 pixels, through walls and
the dark, noticing or not (`OrganItem.senses_creatures`, `VisionProfile.creature_sense_radius`).
It shows where eyes are and nothing else: a valid special vision effect, never a view into a
room. The tradeoff is that every blow lands 25% harder (`OrganItem.damage_taken`). Rift
horrors carry it, very rarely.

### The rest

- **Rooms**: its hollow stair, a rift hall, a gloom cloister of pillars and pooled gloom, and
  a hollow passage with gloom down its middle and a rift at each end.
- **Look**: violet-black stone, the fewest braziers of any biome, and creatures that see in the
  dark.
- **Loot**: void shards (trophies), blessed water, the voidglass dagger, the Oracle Brain.
- The deep biomes' item icons are painted by `DeepItemPainter`, so `ItemPainter` stays under
  the lint limit.

## Consequences

- Floors 16 onwards are the Void until the Ancient City is added.
- Any weapon or creature can now backstab, curse, or blink, by data.
