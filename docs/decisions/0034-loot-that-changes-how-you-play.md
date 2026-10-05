# 0034: Loot that changes how you play

Date: 2026-10-03
Status: Accepted. Milestone L1, the first of the owner's loot, economy, marketplace and party
work.

## Context

The design bible says gear should change behaviour and role, not just numbers, and that items
should have synergy. The game had eight weapons and little above tier one. Its "traits" only
multiplied stats, and a set-bonus field meant for behaviours was never read. The owner asked for
more variety per tier, each item with its own abilities and synergies, and an easy way to compare
two items for the same part of the body.

## Decision

### Abilities

An item can carry `ItemAbility` resources: a trigger and an effect, all data.

- **Event triggers** fire when something happens: on a hit, a kill, a block, a parry, a wound or a
  dodge. Each has an optional chance and cooldown.
- **Held triggers** last while a condition holds: always, below a third of your health, carrying
  no light, or carrying one.
- **One-off effects:** heal, recover stamina, burn, poison, curse, stagger, a flash of light.
- **Boosts:** damage, speed, ward (less harm taken) or quiet (less noise). A boost from an event
  lasts for its duration.

`ItemAbilities`, a component the equipment adds to the delver, listens to the fight's existing
signals and applies them. Boosts reach the game as plain multipliers:
`Player.ability_damage_scale`, `ability_move_scale`, `ability_noise_scale`, and
`Combatant.ward`. `ward` is kept separate from the organ-owned `damage_taken`, so an ability and an
organ never overwrite each other. Creatures have no slow, so striking abilities burn, poison,
curse or stagger.

"Carrying no light" rewards the darkness pillar: shadow gear is strongest when you see least and
are seen least.

### Resonance

Items carry natures (`ItemDefinition.tags`): Ember, Bone, Shadow, Venom, Iron, Blood, Void and Sun.
`ResonanceBook` gives each nature two rungs. Wear enough pieces sharing a nature, from any set and
any slot, and its power wakes. For example, a drakefang blade and an emberheart pendant are Ember
twice, which wakes Kindled: your blows set things burning.

Sets reward one armour's pieces; resonance rewards a build. Existing items were given natures that
fit them (the knight set is Iron, the assassin set Shadow, dragonscale Ember), so new finds
resonate with old ones.

A test holds every nature to appearing on enough different body slots that its highest rung can
actually be worn. It caught Bone, which was only on weapons and accessories, so the Sexton's
Buckler became Bone too.

### Thirty new items, five or more per tier

Each tier, one to six, has new weapons, shields, armour, accessories and lights. Each has its own
ability and natures, and each tier's items fit its biome:

- **Tier 1:** a gravedigger's spade that restores stamina on kills, and a bone shiv that heals on hits.
- **Tier 2:** a plague cleaver that poisons, and a vest that leeches.
- **Tier 3:** a royal warhammer that staggers, and greaves that ward at low health.
- **Tier 4:** a widow's fang, and a cinder maul that burns.
- **Tier 5:** a hexblade that curses, and boots that speed a dodge.
- **Tier 6:** a gilded greatsword that flashes on kills, and stone plate that wards always.

New weapons reuse the existing swings, with the tier's damage range, so they need no new animation.

New items drop from the shared container tables (urns, tombs, weapon racks, armour stands,
crates), each only from its tier's first floor down (`LootEntry.min_depth`).

Until the art pass, a new item is drawn and modelled as an existing item's shape in its own colour
(`ItemDefinition.look` and `look_tint`, resolved by `ItemLooks`). Every icon, ground model and held
model falls back through it.

### Comparison

`ItemComparison` takes two items for the same part of the body and lists only what changes:

- each number, as it is and as it would be (`Slash 32>20 -12`), green where the change helps and
  orange where it hurts;
- then the abilities and natures gained and lost.

The tooltip draws it as a second box beside the item:

- **At camp:** hold an item over another for the same slot.
- **In the pack:** hold one over a bag item or a worn slot, or simply hover a bag item, which
  compares it against what you wear in its place.

## Consequences

- An item's abilities are fixed by what it is, not rolled. Rarity still rolls its numbers and
  affixes.
- Adding an item, an ability or a nature is data only; the generator used for this batch is
  recorded in the milestone's notes, not in the project.
- The container tables now offer far more items, so plain early gear drops a little less often.
- All thirty new items need their own icons and models in the art pass; until then they are
  tinted versions of existing shapes.
