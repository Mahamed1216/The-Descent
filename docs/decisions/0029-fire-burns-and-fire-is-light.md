# 0029: Fire burns, and fire is light

Date: 2026-10-02
Status: Accepted. Milestone H5. The fourth biome built on [0026](0026-biomes-are-data-and-the-warrens-poison.md).

## Context

The design bible makes floors 13 to 15 the Dragon Crypt: fire, dragon equipment, elite
armour and large monsters. Fire is the first element that is also light, and the darkness
rule says light comes only from a torch, a spell, the environment or a valid special vision
effect. A crypt full of fire that lit nothing would break the fiction; fire that lit
everything would break the rule.

## Decision

### Fire is a damage kind, and it burns on

`DamageType.FIRE` joins the others, with a `fire` channel in `Resistances` and
`reduction_fire` on armour and set bonuses. A burning blow (`AttackDefinition.burn`) or a jet
of flame leaves a body burning: a dose taken at eight health a second, so it's over quickly
and hurts while it lasts. Doses add. It's the same meter poison uses, at a different rate.

Fire is fought differently from poison:

- **A draught does not put it out.** Healing doesn't stop flames.
- **A dodge does.** Rolling on the stone puts a burning delver out. That turns the dodge into
  the answer to the crypt, and the warning on screen says so.
- The health bar turns orange while burning, over poison's green.

### Fire is light, while it burns and only then

`FireLight` is a torch in all but its picture, registered with the darkness like any torch,
so what fire lights and what the game reveals can't disagree:

- A **flame jet** keeps its own time, offset by where it stands so a floor's jets don't fire
  together and a floor replays the same. Cold, it gives no light. Gathering, it glows just
  enough to warn. Roaring, it lights the room it stands in and sets alight what stands on it.
  A glimpse of a dark crypt by the light of its own traps is part of crossing one.
- An **ember** spat by a salamander lights the dark it crosses, which also shows where it
  came from.

Darkness still conceals everything else: a room with no fire burning in it is black.

### Large monsters

A creature's attack sensor grows to fit its reach (`Enemy.sensor_reach`), so a **crypt
drake**, three times a drakeling's size, can breathe a wide arc of fire further than a
skeleton can swing. Its breath is a long tell, can be blocked but not parried, and burns.
The drake is slow and almost impossible to stagger, and appears about once or twice a floor.

### The crypt

- **Crypt drakelings** come in pairs, quick, with a burning bite.
- **Crypt salamanders** keep their distance and spit embers. They take no fire.
- **Crypt drakes** are the large monsters.

They're built in code. Drakes have wings cut as scalloped membranes, horns and a long tail.

- **Rooms**: a hoard full of loot points with its flame jets either side, and a burial nave
  as its north to south passage, tombs down each side and jets between them to be crossed by
  reading their glow.
- **Look**: warm, scorched stone, and few braziers: what lights a crypt is mostly fire that
  burns things.

### Dragon equipment

**Dragonscale** is a four-piece elite set (helm, cuirass, gauntlets, greaves): nearly as
protective as blacksteel at a fraction of the weight, with fire resistance in every piece and
in its two- and four-piece rungs. The **drakefang blade** is a sword whose cuts burn. Dragon
scales are the trophy. Drakes carry the dragonscale and the blade.

## Consequences

- Floors 1 to 3 are the catacombs, 4 to 6 the Warrens, 7 to 9 the Fortress, 10 to 12 the
  Abyss, 13 onwards the Crypt.
- The item icon atlas grew a band (264 by 308) for the crypt's gear.
- Fire hits creatures as poison does: the player's drakefang sets them burning by the same
  rules.
