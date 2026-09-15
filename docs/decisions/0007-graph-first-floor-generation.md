# 0007: Floors are a graph first and geometry second

Date: 2026-09-15
Status: Accepted

## Context

The architecture requires a room graph to be generated first and compatible
templates instantiated into it afterwards, with connectivity, extraction
reachability, door alignment, spawn safety and minimum route length all
validated. The acceptance bar is one hundred seeds passing.

Free placement with carved corridors was rejected. It makes door alignment a
geometry problem to be solved repeatedly and badly, and it makes connectivity
something to hope for and then check.

## Decision

Rooms occupy cells on a grid. Generation runs in a fixed order:

1. Grow a connected blob of cells by walking, with occasional jumps for branches.
2. Build a **spanning tree** over adjacent cells. Connectivity is then a
   property of the algorithm rather than a lucky outcome.
3. Add a few extra edges for loops. An extraction game whose floors are all dead
   ends has no escape routes.
4. Put extraction at the graph-furthest room from the entrance, measured in
   doors passed through.
5. Fit templates to the connections each cell turned out to need.

**Perimeter walls are generated, not authored.** A template describes only its
interior; the walls and doorway gaps come from the room's door mask. Two
neighbouring cells cut their gap at the centre of the shared edge, so openings
line up because they are computed from the same numbers. Door alignment stops
being a thing anyone can get wrong.

**A locked door may never be the only route to extraction.** The generator locks
a door only where extraction survives without the key, and places the key in a
room reachable without opening that same door. `FloorValidator` re-derives both
from scratch rather than trusting the generator.

Named RNG streams (`layout`, `connections`, `templates`, `locks`, `contents`)
mean arming a trap cannot shift the layout. Retries are streams too, so attempt
three is always attempt three.

## Consequences

- A floor can be generated and proven correct without building a single node,
  which is what makes a hundred seed test affordable.
- `FloorBuilder` decides nothing. It walks an already validated plan, and feeds
  walls through `WallGeometry`, so Phase 2 darkness applies to procedural floors
  with no extra work.
- A floor that breaks its own contract is refused rather than half built. The
  player is never stranded somewhere unreachable.
- Biomes are data. The Plague Warrens are a new `FloorConfig` and new templates,
  not new code.
- `collapsed_choke` allows only north and south with exactly two doors, so
  template compatibility is a real constraint rather than a formality. A config
  is rejected up front unless it also contains a template accepting all four
  sides, or some unlucky seed would eventually have no legal filling.
- Rooms are one cell each. Multi-cell rooms, which the design bible's boss
  spaces and arenas will want, are not supported yet.

## The validator is tested against deliberate sabotage

A validator that always returned "no problems" would pass the hundred seed
acceptance test and ship broken floors. `floor_validator_test.gd` feeds each
check a plan that breaks it specifically: an orphaned room, a sealed extraction,
every door locked, a door facing the wrong way, an opening onto empty space, a
template forced into a room it rejects, a spawn inside a wall.
