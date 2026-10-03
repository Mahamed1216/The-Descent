# 0027: The Abyss: webs, lurkers, and a spine

Date: 2026-10-02
Status: Accepted. Milestone H3. The second biome built on [0026](0026-biomes-are-data-and-the-warrens-poison.md).

## Context

The design bible makes floors 10 to 12 the Spider Abyss: webs, vertical paths, poison,
climbing and strange organs. Its config and its nest over the chasm already existed and
were generated and validated, but nothing lived there and nothing loaded it.

The bible puts the Black Fortress at floors 7 to 9, before the Abyss. The Abyss came first
because its config and its nest were already built; until the Fortress is, the Warrens go
on down to floor 9, as the ladder does for any gap.

## Decision

### Webs hold, and nobody dodges out of one

A body can be held (`Snare`): it moves at a share of its speed and cannot dodge until the
web gives. Nothing is hurt by it; the danger is what arrives while it lasts. Two webs hold
for as long and as tightly as the worse of the two, not the sum. Webs come two ways:

- **Web snares** fill most of the Abyss's hazard points: walked into, a web holds for two
  and a half seconds at a quarter speed, and is torn. Only a delver is held.
- **A web weaver's bite** spits silk (`AttackDefinition.snare_seconds` and
  `snare_keeps`): a bite that lands holds; one that is blocked or parried does not.

### Something hangs from the ceiling

An **abyss lurker** (`EnemyDefinition.ambush_reach`) waits on the ceiling. It can't be
struck or locked on to while it hangs, and it doesn't move. It drops on something it can
see that comes within reach beneath it, on what its perception knows, as any creature
acts. In 3D it hangs upside down just under the top of the walls (`Enemy.lift`) and turns
over as it drops. It is in plain sight to a torch that reaches the floor beneath it, so
looking up is the counter. Darkness hides it exactly as it hides anything else.

### The spiders

- **Cave spiders** come two to a spawn point: quick, low, venomous.
- **Web weavers** web what they bite.
- **Abyss lurkers** are big, slow to stagger, and drop from the ceiling.

They're built in code, eight legs each splayed out and sweeping round the hip
(`CreatureModels.Role.SWEEP`), in three sizes from one builder. Dead, a spider lies on its
back with its legs curled in.

### An organ can change the body, not only the sight

`OrganItem` gains `web_hold`, `poison_taken` and `healing_taken`, applied to the player at
the start of each floor by `OrganEffects.apply_to_body`, as vision already was. An organ
must still be a tradeoff: its validation counts these on both sides. The first to use them
is the **Spider Spine**, the bible's own example. Webs can't hold a body that has one and
poison mostly passes it by (a quarter of each dose), but draughts heal half. It is about as
rare as the Eye of Cthulhu, and only a lurker carries one.

### The rest

- **Rooms**: the nest, a cocoon hall, and the web chasm as its north to south passage: a
  planked walkway over the drop with its one trap point on the walkway. The catacombs lend
  their entrance, hall, flooded gallery and extraction.
- **Loot**: spider silk and venom sacs (trophies), antidotes, the gear of what was caught,
  and the spine. Each has an icon, a model lying on the floor, a catalogue row and an export.
- **Look**: cold blue-grey stone, fewer lit rooms than any biome above, and creatures that
  see in the dark.

## Consequences

- Floors 1 to 3 are the catacombs, 4 to 9 the Warrens, 10 onwards the Abyss.
- `tools/capture_biome.tscn` replaces the Warrens-only capture: it reads any biome's
  creatures, trap and loot from its config.
- Climbing as a way between floors is not part of this; the rope already exists for getting
  out.
