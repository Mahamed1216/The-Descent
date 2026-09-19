extends SceneTree
## What shape the generator actually makes, so the content numbers are set from
## measurement rather than from arithmetic on the old ones.
##
## Prints, per room count: how far apart the entrance and extraction end up, how
## many cells sit on a straight run with exactly two opposite neighbours (which
## is what the passage templates fill), how many authored hazard, spawn and loot
## points a floor offers, and how often generation succeeds.
##
## The route length is the one that cannot simply be scaled: a compact blob of
## forty eight cells has a graph diameter far short of four times a twelve cell
## one, so a route requirement set by multiplying would fail every attempt.
##
## Run from the repository root:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/measure_floor_shape.gd

const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const COUNTS: Array[int] = [12, 24, 36, 48, 60]
const SEEDS: int = 24


func _initialize() -> void:
	print("rooms  route min/med/max  passages  hazards  spawns  loot  ok")
	for count in COUNTS:
		_measure(count)
	quit(0)


func _measure(count: int) -> void:
	var config: FloorConfig = (load(CONFIG) as FloorConfig).duplicate(true)
	config.room_count = count
	# Out of the way, so the shape being measured is the one growth makes rather
	# than the one this requirement filters for.
	config.min_route_length = 1

	var routes: Array[int] = []
	var passages: int = 0
	var hazards: int = 0
	var spawns: int = 0
	var loot: int = 0
	var made: int = 0

	for seed_index in SEEDS:
		var rng: DeterministicRng = DeterministicRng.new(9_000_000 + seed_index)
		var result: FloorGenerator.Result = FloorGenerator.generate(config, rng, 1, rng.get_seed())
		if result.plan == null:
			continue
		made += 1
		var plan: FloorPlan = result.plan
		routes.append(plan.route_length(plan.entrance_index, plan.extraction_index))
		passages += _passages(plan)
		for room in plan.rooms:
			hazards += room.definition.hazard_points.size()
			spawns += room.definition.enemy_spawns.size()
			loot += room.definition.loot_points.size()

	if made == 0:
		print("%5d  no layout reached the required shape" % count)
		return

	routes.sort()
	print(
		(
			"%5d  %9d/%d/%-5d  %8.1f  %7.1f  %6.1f  %4.1f  %d/%d"
			% [
				count,
				routes[0],
				routes[routes.size() / 2],
				routes[routes.size() - 1],
				float(passages) / float(made),
				float(hazards) / float(made),
				float(spawns) / float(made),
				float(loot) / float(made),
				made,
				SEEDS,
			]
		)
	)


## Cells whose only two neighbours are opposite each other, which is the shape
## the passage templates are the only ones willing to fill.
func _passages(plan: FloorPlan) -> int:
	var found: int = 0
	for index in plan.rooms.size():
		var mask: int = plan.rooms[index].door_mask
		if mask == RoomSide.Side.NORTH | RoomSide.Side.SOUTH:
			found += 1
		elif mask == RoomSide.Side.EAST | RoomSide.Side.WEST:
			found += 1
	return found
