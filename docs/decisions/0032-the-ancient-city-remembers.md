# 0032: The Ancient City remembers

Date: 2026-10-03
Status: Accepted. Milestone H7. The sixth biome built on [0026](0026-biomes-are-data-and-the-warrens-poison.md).

## Context

The design bible makes floor 19 onwards the Ancient City: unique items, hidden history and
ancient guardians. Each has to be a rule a player can learn, not just a picture. None of
them may weaken the darkness rule, the server's authority over what a run brings home, or
the economy.

## Decision

### One of a kind

`ItemDefinition.unique` marks a named unique. `ItemFactory.roll` gives one the **Named
Unique** rung of the rarity ladder, full quality, full condition and no random affixes,
whatever rarity was asked for. It is the same item every time, so it is known by what it
does, not by its roll. The tooltip says "One of a kind". Three exist:

- **The Sunblade**, a sword that gives its own light while held
  (`WeaponItem.gives_light`, kept by the player as `weapon_light`). It lights the way as a
  torch does and leaves both hands free. It cannot be put out, and it shows its bearer to
  everything. Sentinels guard it, very rarely.
- **The Crown of the Last King**, a crown worn as a helm. It gives little protection, but
  it is light and its wearer is heard less. Revenant guards wear it, very rarely.
- **The Lamp of the Ancients**, the artifact: a light that reaches 400 pixels and needs no
  hand. It is the brightest thing a delver can carry, and it lights them up for everything
  else as well.

What uniques are worth at the store is set by the existing rarity table (`Store.RARITY_WORTH`).
Nothing here touches the token. Uniques are loot like any other: banked at the gate, lost
with a death, and validated by the server on settlement.

### Hidden history

**Inscriptions** are written into rooms (`RoomDefinition.inscriptions`). Which piece of the
city's history each one bears is drawn from the floor's seed out of `LoreBook`, so no two on
a floor repeat while there are pieces left. Reading one tells its text and records it in
`CarriedLoadout.discoveries`, which survives a mid-run save.

Knowledge is carried like loot. Through the gate, `RunSettlement` puts it in the result and
`PlayerProfile.discoveries` keeps each piece once, for good. A death loses it, and so does a
death covered by a relic. The hub shows how much of the chronicle has been read. A save
written before the city loads with an empty chronicle.

### Ancient guardians

- **Ancient sentinels** are stone golems set among statues, and asleep
  (`EnemyDefinition.wakes_within`, `Enemy.dormant`). Asleep, a sentinel neither moves nor
  breathes. It wakes when something it can see comes within 120 pixels, or at once when
  struck, and the hall hears it wake. It is slow and hard to hurt with anything but a
  hammer.
- **Lamplighters** carry their own light (`EnemyDefinition.carries_light`) and throw lances
  of light (`projectile_look = &"lance"`) while keeping their distance. The light is
  environmental light the darkness rule allows. It shows a lamplighter coming, and it
  shows whatever it finds.
- **Revenant guards** are gilt halberdiers built on the fortress soldier. Their halberd
  out-reaches a sword and bites a guard. Too close, they swing the haft round (the existing
  `close_attack`) to throw a delver back out.

### Wards

An **alarm glyph** (`AlarmGlyph`) does no harm. Stepped on, it flares white for two seconds,
lighting the room, and rings through the stone loud enough to bring what is near. Light and
sound are the two things a delver hides by. It fires once.

### The rest

- **Rooms**: the sunken gate, an archive of tablet stacks with two inscriptions, the plaza
  of kings with statues and a ward, and a colonnade passage.
- **Look**: golden stone, more of it lit than anywhere since the catacombs (lit rooms 0.3).
  Every lit room still keeps a dark patch, which the floor validator enforces.
- The deep creature models moved into `CityCreatureModels`, so `CreatureModels` stays under
  the lint limit.

## Consequences

- Floor 19 onwards is the Ancient City.
- Any weapon can give light, any creature can sleep or carry a light, and any item can be one
  of a kind, all by data.
- Art for the deep biomes is code-built until the owner has image credits for a proper pass.
