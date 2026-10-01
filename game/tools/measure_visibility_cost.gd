extends Node
## Times one pass of the visibility controller, part by part, walking a real floor: at
## the entrance and at a loot point in each of the first rooms, a few small steps at
## each, which is what a pass costs while the player walks.
##
## The pass runs every time the viewer moves two pixels, so its cost is the cost of
## walking. It also casts the sight polygon the old way, every ray against every nearby
## wall, beside the way it is cast now, and says whether the two ever disagree: a faster
## polygon that was a different polygon would be a hole in the darkness.
##
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/measure_visibility_cost.gd -- --seed=1234 --places=16
##
## Headless is fine: nothing here is drawn.

const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const PROFILE: String = "res://src/resources/vision/default_vision_profile.tres"

## How many steps are taken at each place, and how far each is, in pixels.
const STEPS: int = 4
const STEP: float = 6.0

## How far apart two vertices may be and still be the same vertex, in pixels.
const SAME: float = 0.001

var _totals: Dictionary = {}
var _worst: Dictionary = {}
var _count: int = 0
var _disagreements: int = 0


func _ready() -> void:
	var seed_value: int = 1234
	var place_limit: int = 16
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			seed_value = argument.trim_prefix("--seed=").to_int()
		elif argument.begins_with("--places="):
			place_limit = argument.trim_prefix("--places=").to_int()

	RunState.start_run(seed_value)
	var config: FloorConfig = load(CONFIG)
	var plan: FloorPlan = (
		FloorGenerator.generate(config, DeterministicRng.new(seed_value), 1, seed_value).plan
	)
	var controller: VisibilityController = VisibilityController.new()
	controller.vision_profile = load(PROFILE)
	controller.track_explored = false
	add_child(controller)
	var level: Node2D = Node2D.new()
	add_child(level)
	FloorBuilder.build(plan, config, level, controller)
	controller.call("_rebuild_segments")
	controller.call("_rebuild_lights")

	var segments: PackedVector2Array = controller.get_segments()
	var lights: Array[LightSource] = controller.get_lights()
	var solids: Array[Rect2] = controller.get("_solid_list")
	var profile: VisionProfile = controller.vision_profile
	var field: VisionField = VisionField.new()
	var memory: ExploredMap = ExploredMap.new()
	var grid: WallGrid = WallGrid.of(segments)

	var places: Array[Vector2] = [plan.entrance_position]
	for room in plan.rooms:
		if places.size() >= place_limit:
			break
		if not room.definition.loot_points.is_empty():
			places.append(plan.cell_origin(room.cell) + room.definition.loot_points[0])

	for place in places:
		for step in STEPS:
			var origin: Vector2 = place + Vector2(float(step) * STEP, float(step % 2) * STEP)
			var started: int = Time.get_ticks_usec()
			var before: PackedVector2Array = _polygon_the_old_way(
				origin, segments, profile.view_distance
			)
			_note("polygon, the old way", started)
			started = Time.get_ticks_usec()
			var polygon: PackedVector2Array = VisibilityPolygon.compute(
				origin, segments, profile.view_distance
			)
			_note("polygon", started)
			if not _same(before, polygon):
				_disagreements += 1
			started = Time.get_ticks_usec()
			var near: PackedVector2Array = grid.near(origin, profile.view_distance)
			VisibilityPolygon.compute(origin, near, profile.view_distance)
			_note("polygon through the grid", started)
			_time_the_polygon(origin, near, profile.view_distance)
			started = Time.get_ticks_usec()
			# The same walls every time, as while the player walks: nothing opened or shut.
			field.update(origin, profile, segments, lights, solids, 1)
			_note("field update, all of it", started)
			started = Time.get_ticks_usec()
			WallReveal.extend(origin, polygon, solids)
			_note("wall reveal", started)
			started = Time.get_ticks_usec()
			memory.mark_polygon(field.get_polygon(), field.is_point_revealed)
			_note("map memory", started)
			_count += 1

	print(
		(
			"COST %d segments, %d lights, %d solids, %d passes at %d places"
			% [segments.size() / 2, lights.size(), solids.size(), _count, places.size()]
		)
	)
	for part: String in _totals:
		print(
			(
				"COST   %-26s mean %8.2f ms   worst %8.2f ms"
				% [
					part,
					float(_totals[part]) / float(_count) / 1000.0,
					float(_worst[part]) / 1000.0
				]
			)
		)
	print("COST polygons that differ from the old way: %d" % _disagreements)
	get_tree().quit(0)


## The sight polygon as it was cast before the walls were sorted into slices: every ray
## against every wall near the viewer. Kept here, and only here, to measure against.
func _polygon_the_old_way(
	origin: Vector2, segments: PackedVector2Array, radius: float
) -> PackedVector2Array:
	var nearby: PackedVector2Array = Occlusion.cull_to_radius(origin, segments, radius)
	var angles: PackedFloat32Array = VisibilityPolygon._gather_angles(
		origin, nearby, VisibilityPolygon.DEFAULT_BOUNDARY_RAYS
	)
	angles.sort()
	angles = VisibilityPolygon._without_duplicates(angles)
	var hits: PackedVector2Array = PackedVector2Array()
	for angle in angles:
		var direction: Vector2 = Vector2.RIGHT.rotated(angle)
		var hit: float = Occlusion.ray_hit_distance(origin, direction, nearby, radius)
		hits.append(origin + direction * (radius if hit < 0.0 else minf(hit, radius)))
	hits = VisibilityPolygon._sorted_by_bearing(origin, hits, angles)
	var polygon: PackedVector2Array = PackedVector2Array()
	for point in hits:
		if (
			polygon.is_empty()
			or polygon[polygon.size() - 1].distance_to(point) > VisibilityPolygon.MERGE_DISTANCE
		):
			polygon.append(point)
	if (
		polygon.size() > 2
		and polygon[0].distance_to(polygon[polygon.size() - 1]) <= VisibilityPolygon.MERGE_DISTANCE
	):
		polygon.remove_at(polygon.size() - 1)
	return polygon


## The sight polygon's own steps, each timed: sorting the walls, gathering the rays,
## casting them, and putting the hits in order.
func _time_the_polygon(origin: Vector2, segments: PackedVector2Array, radius: float) -> void:
	var started: int = Time.get_ticks_usec()
	var lines: SightLines = SightLines.around(origin, segments, radius)
	_note("  walls sorted", started)
	started = Time.get_ticks_usec()
	var angles: PackedFloat32Array = VisibilityPolygon._gather_angles(
		origin, lines.walls(), VisibilityPolygon.DEFAULT_BOUNDARY_RAYS
	)
	angles.sort()
	angles = VisibilityPolygon._without_duplicates(angles)
	_note("  rays gathered (%d)" % angles.size(), started)
	started = Time.get_ticks_usec()
	var hits: PackedVector2Array = PackedVector2Array()
	for angle in angles:
		var direction: Vector2 = Vector2.RIGHT.rotated(angle)
		var hit: float = lines.hit_distance(direction, angle, radius)
		hits.append(origin + direction * (radius if hit < 0.0 else minf(hit, radius)))
	_note("  rays cast", started)
	started = Time.get_ticks_usec()
	VisibilityPolygon._sorted_by_bearing(origin, hits, angles)
	_note("  hits put in order", started)


func _same(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if a.size() != b.size():
		return false
	for index in a.size():
		if a[index].distance_to(b[index]) > SAME:
			return false
	return true


func _note(part: String, started: int) -> void:
	var spent: int = Time.get_ticks_usec() - started
	_totals[part] = int(_totals.get(part, 0)) + spent
	_worst[part] = maxi(int(_worst.get(part, 0)), spent)
