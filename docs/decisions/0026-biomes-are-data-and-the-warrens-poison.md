# 0026: Biomes are data, and the Warrens poison

Date: 2026-10-02
Status: Accepted. Milestones H1 and H2. The first biome below the catacombs; the Spider
Abyss and the deeper bands follow the same shape.

## Context

Every floor was the Forgotten Catacombs. The design bible gives the descent a band of
floors to each biome, each with its own creatures, rooms, hazards and loot, and floors 4 to
6 are the Plague Warrens: poison, disease, rats, thieves and contaminated loot. The Warrens
and the Abyss already had configs of their own, built so their chambers were generated and
validated, but nothing loaded them and nothing lived in them.

Two things were also found wrong on the way. Every creature fought with a hundred health
and no guard whatever its definition said, because the combatant beneath it was set up
before the creature handed it its numbers. And a creature's `body_radius` was never used:
every body was the same size.

## Decision

### A biome is a `FloorConfig`, and the ladder says which floor is which

`FloorConfig` carries the biome: its name, its first floor, its creatures and how often
each is chosen, how much harder they are than the catacombs' and how much harder again each
floor deeper, the colour its stone is tinted in 3D, and the traps its hazard points are
filled with. `BiomeLadder` (`biome_ladder.tres`) lists the biomes shallowest first; a floor
is the deepest biome that has begun by it, and the deepest goes on below its last floor
until a deeper one is added. A new biome is a new resource and a line in the ladder, not new
code.

A creature's health and blows are scaled by `creature_scale(depth)`: the biome's own scale
times one plus a tenth for each floor below its first. The player is told where they are:
the biome is named across the screen on arriving and kept beside the floor number on the
hud.

### Creatures fight as written

The combatant is given its creature's health, resistances, guard and stagger as the
creature enters the tree, before either is ready. The owner chose the authored values:
a rattler has 26 health, a warrior 46 behind its guard, a hulk 120. A creature's body is as
wide as its `body_radius`.

### Poison is a damage kind that works over time

`DamageType.POISON` joins slash, pierce and blunt. A blow can carry a dose
(`AttackDefinition.poison`); a cloud lays one each half second. A dose is reduced by the
body's poison resistance as it goes in, then taken at three health a second until it is
spent, and doses add. The undead take none. Any draught clears the blood as it heals, and
the hud's health bar turns green while poisoned. Armour can resist it
(`ArmourItem.reduction_poison`), through the same points-then-conversion as every other
kind.

### The Warrens

- **Plague rats** come three to a spawn point (`EnemyDefinition.pack_size`): weak, quick,
  small, and their bite festers. They take no poison.
- **Warren thieves** cut gold from the purse with every blow that lands
  (`steals_gold`), then run (`flee_seconds`, the new `FLEE` state). What a thief stole it
  drops where it falls. The purse is the run's carried gold, which the client already owns
  until the gate banks it; nothing here touches the token or the service's ledger.
- **Plague carriers** are slow, swollen and hard to stagger, slam with a poisoned fist, and
  burst into a cloud of poison when they die (`death_cloud_radius`).
- **Gas vents** fill most of its hazard points: stepped on while ready, a vent breathes out
  a cloud and fills again eight seconds later. Spike plates fill the rest.
- **Rooms**: the alchemy lab, a rat nest, and a sewer as its north to south passage, with
  slime stains; the catacombs lend their entrance, hall, flooded gallery and extraction.
  Its stone is tinted green-grey.
- **Loot**: antidote (a light draught), plague mask (head armour that keeps out most of a
  dose), rat tail and carrier's bile (trophies). Each has an icon, a model lying on the
  floor, and a row in the catalogue and the exported schemas.

### Its creatures are built in code

The owner chose code-built creatures over generated, rigged ones for the new biomes: no
generation credits, and tuned by editing numbers. `CreatureModels` builds each from a
handful of solid parts, each about the joint it turns on; `CreatureView` turns them by hand
each frame from what the 2D world says: legs swing as fast as the creature really walks,
the body bobs, a bite or a blow is drawn back through the wind-up and snaps forward in the
moment it can land, a hit throws it back, and a death tips it over. A creature names itself
on its visual (`CharacterArt.CHARACTER`) and leaves its placeholder body undrawn while the
3D view is drawing the floor, so `CardView` stands its model in its place. Its parts use the
furniture's material, so darkness hides them exactly as it hides a crate.

### The cloud is stippled

Everything in the fixture atlas is solid or clear, so the cloud a vent or a carrier leaves
is stippled rather than see-through: thinner towards its edge, where fewer of its pixels
are laid, and the whole drawn at four fifths so a trap under it still reads. It lies flat,
and is blacked out with the floor wherever the player cannot see.

## Consequences

- Floors 1 to 3 are the catacombs and 4 onwards the Warrens, until the Abyss is wired in.
- A biome that names no creatures or traps is peopled and trapped as the catacombs are, so
  a test's bare config still builds.
- The rest of the catacombs' cast are generated models and the Warrens' are code-built; a
  later biome may use either.
- `shared/schemas/` were re-exported for the new items and loot tables; the service's loot
  roller passes against them.
