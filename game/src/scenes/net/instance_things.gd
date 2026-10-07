class_name InstanceThings
extends RefCounted
## The lasting things on an instance's floor, as players can see them (decision 0053): its doors,
## its lamps and its furniture, each with where to look for it and what a player who sees it is
## told. Listed once when the floor is built; doors change, and are read again as they do.

## Where in the instance's numbering each kind starts.
const DOOR_IDS: int = 10_000
const LIGHT_IDS: int = 20_000
const PROP_IDS: int = 30_000

## Every lasting thing on the floor [param built] from [param plan].
var things: Array[SightLedger.Thing] = []
## Each door, by its id.
var doors: Dictionary = {}


static func of(built: FloorBuilder.Built, plan: FloorPlan) -> InstanceThings:
	var listed: InstanceThings = InstanceThings.new()
	listed._list_doors(built)
	listed._list_lamps(built)
	listed._list_furniture(plan)
	return listed


## Reads each door again, for whoever sees it next.
func refresh_doors() -> void:
	for thing in things:
		if thing.kind == SightLedger.DOOR:
			var door: Door = doors[thing.id]
			thing.state["closed"] = door.closed
			thing.state["locked"] = door.locked


func _list_doors(built: FloorBuilder.Built) -> void:
	for index in built.doors.size():
		var door: Door = built.doors[index]
		var thing: SightLedger.Thing = SightLedger.Thing.new(
			DOOR_IDS + index, SightLedger.DOOR, true
		)
		thing.points = door_points(door)
		thing.state = {
			"x": door.global_position.x,
			"y": door.global_position.y,
			"side": door.side,
			"panel": door.panel,
			"closed": door.closed,
			"locked": door.locked,
		}
		doors[thing.id] = door
		things.append(thing)


func _list_lamps(built: FloorBuilder.Built) -> void:
	for index in built.torches.size():
		var lamp: Torch = built.torches[index]
		var thing: SightLedger.Thing = SightLedger.Thing.new(
			LIGHT_IDS + index, SightLedger.LIGHT, true
		)
		thing.light = lamp.get_light_source()
		thing.state = {
			"x": lamp.global_position.x,
			"y": lamp.global_position.y,
			"r": lamp.radius,
			"c": lamp.colour,
			"e": lamp.energy,
			"sconce": lamp is WallSconce,
			"lit": lamp.lit,
		}
		things.append(thing)


func _list_furniture(plan: FloorPlan) -> void:
	var index: int = 0
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		for placement in room.definition.prop_points:
			var thing: SightLedger.Thing = SightLedger.Thing.new(
				PROP_IDS + index, SightLedger.PROP, true
			)
			var at: Vector2 = origin + placement.position
			var footprint: Rect2 = placement.footprint()
			thing.points = PackedVector2Array([at, at + Vector2(0.0, -12.0)])
			if footprint.has_area():
				var area: Rect2 = Rect2(origin + footprint.position, footprint.size).grow(-4.0)
				thing.points.append_array([area.position, area.end, area.get_center()])
			thing.state = {
				"prop": String(placement.definition.id),
				"x": at.x,
				"y": at.y,
				"flip": placement.flip,
			}
			things.append(thing)
			index += 1


## Where a door is looked for: just outside each face, along it. Shut, the panel is solid, and
## nothing inside a solid is ever in sight.
static func door_points(door: Door) -> PackedVector2Array:
	var leaf: Rect2 = Rect2(door.global_position + door.panel.position, door.panel.size)
	var points: PackedVector2Array = PackedVector2Array()
	var across: bool = leaf.size.x > leaf.size.y
	for share: float in [0.2, 0.5, 0.8]:
		if across:
			var x: float = leaf.position.x + leaf.size.x * share
			points.append_array([Vector2(x, leaf.position.y - 2.0), Vector2(x, leaf.end.y + 2.0)])
		else:
			var y: float = leaf.position.y + leaf.size.y * share
			points.append_array([Vector2(leaf.position.x - 2.0, y), Vector2(leaf.end.x + 2.0, y)])
	return points
