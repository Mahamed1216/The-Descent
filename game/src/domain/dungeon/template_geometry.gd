class_name TemplateGeometry
extends RefCounted
## Whether a room template's shape works inside the walls a floor gives it.
##
## A template is authored once and placed in any cell, behind perimeter walls it
## never sees. Everything it places has to survive the thickest of those walls,
## and its own interior walls have to sit on the tile grid the floor is drawn on.
## Checked from [method FloorConfig.describe_problems], so a template that breaks
## any of this stops a floor generating rather than shipping one with a key inside
## a pillar.
##
## Perimeter walls are checked as four full bands, ignoring doorway gaps. Which
## sides open depends on the cell, so a point has to be clear of all four.


## Every problem with [param template] under [param config]. Empty means sound.
static func describe_problems(template: RoomDefinition, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if template == null or config == null:
		return problems

	problems.append_array(_wall_problems(template, config))
	problems.append_array(_pit_problems(template, config))
	problems.append_array(_bridge_problems(template, config))
	problems.append_array(_prop_problems(template, config))
	problems.append_array(_point_problems(template, config))
	# Reachability last, and only for a room whose pieces are individually sound:
	# a path around a prop that is itself inside a wall proves nothing.
	if problems.is_empty():
		problems.append_array(TemplateReach.describe_problems(template, config))
	return problems


## Whether [param local] is too close to a wall, pit or blocking prop of
## [param template] for anything to stand there, in the cell's own pixels.
##
## The perimeter band is the wall's thickness plus the clearance, because an actor
## has to fit between the wall's face and itself. The floor validator uses this
## same rule for a generated plan, so a template that passes here cannot fail there.
static func is_blocked(template: RoomDefinition, config: FloorConfig, local: Vector2) -> bool:
	var margin: float = float(config.wall_thickness) + FloorValidator.SPAWN_CLEARANCE
	var open: Rect2 = Rect2(Vector2.ZERO, Vector2(config.cell_size)).grow(-margin)
	if not open.has_point(local):
		return true
	for obstacle in interior_obstacles(template):
		if obstacle.grow(FloorValidator.SPAWN_CLEARANCE).has_point(local):
			return true
	return false


## Everything inside the room that stops a body: interior walls, pits and the
## footprints of blocking props, in the cell's own pixels.
static func interior_obstacles(template: RoomDefinition) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	rects.append_array(template.interior_walls)
	rects.append_array(template.pit_rects)
	for placement in template.prop_points:
		if placement != null and placement.footprint().has_area():
			rects.append(placement.footprint())
	return rects


## Whether [param local] is inside any wall at all, with no clearance.
static func is_inside_wall(template: RoomDefinition, config: FloorConfig, local: Vector2) -> bool:
	for solid in solids(template, config):
		if solid.has_point(local):
			return true
	return false


## The four perimeter bands and every interior wall, in the cell's own pixels.
static func solids(template: RoomDefinition, config: FloorConfig) -> Array[Rect2]:
	var size: Vector2 = Vector2(config.cell_size)
	var edge: float = float(config.wall_thickness)
	var rects: Array[Rect2] = [
		Rect2(0.0, 0.0, size.x, edge),
		Rect2(0.0, size.y - edge, size.x, edge),
		Rect2(0.0, 0.0, edge, size.y),
		Rect2(size.x - edge, 0.0, edge, size.y),
	]
	rects.append_array(template.interior_walls)
	return rects


## Interior walls: on the grid, inside the cell, and never leaving a slot too
## narrow to walk through between themselves and another wall.
##
## A gap one tile wide is narrower than a body. It cannot be walked, it cannot be
## drawn as anything but a crack of floor, and it hides whatever falls into it.
static func _wall_problems(template: RoomDefinition, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var tile: int = config.tile_size
	var cell: Rect2 = Rect2(Vector2.ZERO, Vector2(config.cell_size))
	var all: Array[Rect2] = solids(template, config)
	var first_interior: int = 4
	var narrowest: float = float(tile * 2)

	for index in range(first_interior, all.size()):
		var wall: Rect2 = all[index]
		if not _on_grid(wall, tile):
			problems.append(
				"%s: interior wall %s is off the %d pixel grid" % [template.id, wall, tile]
			)
		if not cell.encloses(wall):
			problems.append("%s: interior wall %s leaves the cell" % [template.id, wall])
		for other in range(0, index):
			var gap: float = gap_between(wall, all[other])
			if gap > 0.0 and gap < narrowest:
				problems.append(
					(
						"%s: interior wall %s leaves a %d pixel slot against %s"
						% [template.id, wall, roundi(gap), all[other]]
					)
				)
	return problems


## Pits: on the grid, like any tile, and wholly inside the floor.
static func _pit_problems(template: RoomDefinition, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var floor: Rect2 = RoomGeometry.interior(config.cell_size, config.wall_thickness)
	for pit in template.pit_rects:
		if not _on_grid(pit, config.tile_size):
			problems.append(
				"%s: pit %s is off the %d pixel grid" % [template.id, pit, config.tile_size]
			)
		if not floor.encloses(pit):
			problems.append("%s: pit %s is not wholly on the floor" % [template.id, pit])
		for wall in template.interior_walls:
			if wall.intersects(pit):
				problems.append("%s: pit %s runs under a wall" % [template.id, pit])
	return problems


## Bridges: on the grid, wholly on the floor, never under a wall or over a pit, and
## wide enough to walk.
##
## Wide enough is two tiles. A one tile crossing is narrower than a body, which
## would make the room's only route across the chasm impassable, and the
## reachability check would be the first thing to notice.
static func _bridge_problems(template: RoomDefinition, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var floor: Rect2 = RoomGeometry.interior(config.cell_size, config.wall_thickness)
	var narrowest: float = float(config.tile_size * 2)
	for bridge in template.bridge_rects:
		if not _on_grid(bridge, config.tile_size):
			problems.append(
				"%s: bridge %s is off the %d pixel grid" % [template.id, bridge, config.tile_size]
			)
		if not floor.encloses(bridge):
			problems.append("%s: bridge %s is not wholly on the floor" % [template.id, bridge])
		if minf(bridge.size.x, bridge.size.y) < narrowest:
			problems.append("%s: bridge %s is too narrow to walk" % [template.id, bridge])
		for pit in template.pit_rects:
			if pit.intersects(bridge):
				problems.append("%s: bridge %s runs over the pit %s" % [template.id, bridge, pit])
		for wall in template.interior_walls:
			if wall.intersects(bridge):
				problems.append("%s: bridge %s runs under a wall" % [template.id, bridge])
	return problems


## Props: known kinds, drawn inside their own cell and clear of every doorway, hung
## on a visible brick face if they hang, and otherwise standing on open floor with
## their whole footprint clear of walls and pits.
##
## Drawn inside the cell because a wall shows only what belongs to its own side. A
## statue whose head reached over the wall band into the next cell would be lit by
## that room's torch and seen from it, and would tell a player what stands in a
## room they have never looked into.
static func _prop_problems(template: RoomDefinition, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var floor: Rect2 = RoomGeometry.interior(config.cell_size, config.wall_thickness)
	var cell: Rect2 = Rect2(Vector2.ZERO, Vector2(config.cell_size))
	var doorways: Array[Rect2] = doorway_gaps(template, config)
	for placement in template.prop_points:
		if placement == null or placement.definition == null:
			problems.append("%s: a prop has no definition" % template.id)
			continue
		var label: String = (
			"%s: prop %s at %s" % [template.id, placement.definition.id, placement.position]
		)
		for problem in placement.definition.describe_problems():
			problems.append("%s: %s" % [template.id, problem])

		var art: Rect2 = placement.art_rect()
		if not cell.encloses(art):
			problems.append("%s is drawn outside its cell" % label)
		for gap in doorways:
			if gap.intersects(art):
				problems.append("%s is drawn across a doorway" % label)

		if placement.definition.mounted:
			var mounting: String = _mounting_problem(template, config, placement)
			if mounting != "":
				problems.append("%s %s" % [label, mounting])
			continue

		if (
			not floor.has_point(placement.position)
			or is_inside_wall(template, config, placement.position)
		):
			problems.append("%s does not stand on the floor" % label)
		for pit in template.pit_rects:
			if pit.has_point(placement.position):
				problems.append("%s stands over a pit" % label)

		var footprint: Rect2 = placement.footprint()
		if not footprint.has_area():
			continue
		if not floor.encloses(footprint):
			problems.append("%s reaches into the walls" % label)
		for obstacle in template.interior_walls + template.pit_rects:
			if obstacle.intersects(footprint):
				problems.append("%s overlaps %s" % [label, obstacle])
	return problems


## Why a hung prop does not hang on a visible face, or nothing if it does.
##
## Only a wall with floor in front of it shows a brick face; every other wall is
## drawn as its top. So a hung prop's anchor sits in a wall, or on its lower edge,
## no more than a tile above that edge, with open floor below and the wall running
## the prop's whole width.
static func _mounting_problem(
	template: RoomDefinition, config: FloorConfig, placement: PropPlacement
) -> String:
	var anchor: Vector2 = placement.position
	var art: Rect2 = placement.art_rect()
	var floor: Rect2 = RoomGeometry.interior(config.cell_size, config.wall_thickness)
	for solid in solids(template, config):
		var within_x: bool = anchor.x >= solid.position.x and anchor.x < solid.end.x
		var within_y: bool = anchor.y > solid.position.y and anchor.y <= solid.end.y
		if not (within_x and within_y):
			continue
		if solid.end.y - anchor.y > float(config.tile_size):
			return "hangs above the face of its wall"
		var in_front: Vector2 = Vector2(anchor.x, solid.end.y + 1.0)
		if not floor.has_point(in_front) or is_inside_wall(template, config, in_front):
			return "hangs on a wall with no floor in front of it"
		if art.position.x < solid.position.x or art.end.x > solid.end.x:
			return "hangs past the end of its wall"
		return ""
	return "hangs on no wall"


## The openings a doorway could cut through the perimeter, one for each side the
## template allows, in the cell's own pixels.
static func doorway_gaps(template: RoomDefinition, config: FloorConfig) -> Array[Rect2]:
	var cell: Rect2 = Rect2(Vector2.ZERO, Vector2(config.cell_size))
	var gaps: Array[Rect2] = []
	for side in RoomSide.to_array(template.allowed_doors):
		var panel: Rect2 = RoomGeometry.door_panel(side, config.wall_thickness, config.door_width)
		var centre: Vector2 = RoomGeometry.door_offset(side, config.cell_size)
		gaps.append(Rect2(centre + panel.position, panel.size).intersection(cell))
	return gaps


## Both ends of every climb in [param template]: each must be somewhere a body can stand.
static func _climb_ends(template: RoomDefinition) -> Array[Vector2]:
	var ends: Array[Vector2] = []
	for climb in template.climbs:
		ends.append(Vector2(climb.x, climb.y))
		ends.append(Vector2(climb.z, climb.w))
	return ends


static func _point_problems(template: RoomDefinition, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var named: Dictionary = {
		"enemy spawn": template.enemy_spawns,
		"hazard point": template.hazard_points,
		"loot point": template.loot_points,
		"focal point": [template.resolve_focal_point(config.cell_size)],
		"climb end": _climb_ends(template),
		"rift": template.rifts,
		"inscription": template.inscriptions,
	}
	for kind: String in named.keys():
		for point: Vector2 in named[kind]:
			if is_blocked(template, config, point):
				problems.append(
					"%s: %s %s is blocked by a wall, pit or prop" % [template.id, kind, point]
				)

	for point in template.light_points:
		if is_inside_wall(template, config, point):
			problems.append("%s: light %s is inside a wall" % [template.id, point])
			continue
		for obstacle in interior_obstacles(template):
			if obstacle.has_point(point):
				problems.append("%s: light %s stands in a pit or on a prop" % [template.id, point])
				break

	# A sconce hangs on a wall: outside it, and close enough to be mounted on it.
	for point in template.sconce_points:
		if is_inside_wall(template, config, point):
			problems.append("%s: sconce %s is inside a wall" % [template.id, point])
		elif distance_to_nearest_wall(template, config, point) > float(config.tile_size):
			problems.append("%s: sconce %s is not mounted on any wall" % [template.id, point])
	return problems


## Distance from [param local] to the closest wall surface.
static func distance_to_nearest_wall(
	template: RoomDefinition, config: FloorConfig, local: Vector2
) -> float:
	var nearest: float = INF
	for solid in solids(template, config):
		nearest = minf(nearest, local.distance_to(local.clamp(solid.position, solid.end)))
	return nearest


## The clear distance between two rectangles that face each other across a gap,
## zero if they touch or overlap, and -1 if they only meet diagonally, where there
## is no slot to walk into.
static func gap_between(a: Rect2, b: Rect2) -> float:
	var overlap_x: bool = a.position.x < b.end.x and b.position.x < a.end.x
	var overlap_y: bool = a.position.y < b.end.y and b.position.y < a.end.y
	if overlap_x and overlap_y:
		return 0.0
	if overlap_x:
		return maxf(0.0, maxf(b.position.y - a.end.y, a.position.y - b.end.y))
	if overlap_y:
		return maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
	return -1.0


static func _on_grid(rect: Rect2, tile: int) -> bool:
	for value in [rect.position.x, rect.position.y, rect.size.x, rect.size.y]:
		if not is_zero_approx(fposmod(value, float(tile))):
			return false
	return true
