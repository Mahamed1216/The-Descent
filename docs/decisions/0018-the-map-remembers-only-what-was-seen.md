# 0018: The map remembers only what was seen

Date: 2026-09-25
Status: Accepted.

## Context

After playtesting, the owner asked for a map on M that starts blank and fills in as rooms
are explored. The design bible says "no perfect minimap exists" and that players do not
automatically know extraction positions, the next room, enemies, traps or other parties.
The technical architecture already allowed for this kind of map: "Previously visited
unlit rooms may appear only as noninformational map memory, never with live enemies,
players, loot, or traps."

So a map of what the player has explored does not conflict with the bible. A map of more
than that would. That made one existing rule matter for the first time. `ExploredMap` recorded every cell inside the line of sight
polygon, and line of sight ignores light. A dark room seen through an open doorway is in
line of sight and shows nothing on screen, but its cells were still remembered. Nothing
drew that memory until now. Drawn as a map, it would have shown the walls of every dark
room the player had looked towards, which is exactly what the darkness rule exists to
hide.

## Decision

### Memory is what was seen

A cell is remembered only when it is in line of sight and something reveals it: a light
that reaches it, or eyes that see without light (an organ's dark vision, or eyes adjusted
to the dark). The test is `VisionField.is_point_revealed` at the cell's centre. This is
the same test that decides whether a creature standing there would be drawn. Once a cell
is remembered, it is never asked about again. Memory is for good: a room does not drop off
the map because its brazier went out.

A room crossed in the dark is therefore mostly missing from the map. Only the strip the
player's own glow lit is remembered. That is the intended cost of carrying no light.

### Cells are one tile

Memory cells went from 64 pixels to 32, one floor tile. The old size was chosen to keep
memory approximate rather than a free survey of the floor. Remembering only what was lit
is what now prevents a free survey. At tile size, a remembered cell is a tile the player
really saw, not a block of four of which they may have seen one.

### The map is drawn from the floor's shape and the memory, and nothing else

`FloorMap` holds the floor's walls, open ground, pits and bridges tile by tile. It is
built from the same rectangles that give the floor its collision, light and sight, so the
map and the floor cannot disagree about where a wall is. `MapScreen` draws:

- the ground and pits the memory holds;
- the walls next to that ground, since a wall is seen from the room it faces.

Neither source holds a single entity, so the map cannot show a creature, an item or a trap.
This is enforced by structure, not by care: there is nowhere in either for one to be.

Doors, the extraction gate and the stairs down are marked once the ground beside them has
been remembered. They are architecture: seen once, they are known. The gate is not on the
map until then, so the bible's rule about extraction positions still holds. The player's
own position is marked, because a body knows where it is.

### Opening the map does not stop the floor

The map is drawn over the floor and the run carries on underneath it. Reading a map in a
catacomb is a risk like any other. The hud is drawn over the map, so health and stamina
stay in view while it is open.

## Consequences

- The map fills in as the player lights and looks at rooms, and a floor crossed in the
  dark stays mostly blank.
- Memory costs the frame a little. Each pass tests the unremembered cells in sight against
  the lights. To pay for it, `VisionField` now keeps the lights that could reach anything
  in sight, once per update, and tests points against those alone. This is exact rather
  than approximate: a light reaches only what is closer to it than its radius. Measured on
  a 48 room floor while walking, the whole frame went from 71 ms to 51 ms with memory off.
  Memory on costs about 2 ms of that.
- Memory is not saved. Floors are regenerated each run and nothing yet saves a run mid
  floor. `ExploredMap.to_dictionary` stores its cell size, so a saved memory would restore
  at the size it was taken at.
- `map_memory_test.gd` holds the rule at scene level: a dark room in plain sight is not
  remembered, and lighting it later puts it in memory.
