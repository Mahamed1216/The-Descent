extends SceneTree
## Measures what a bigger floor costs, before the room count is raised.
##
## The floors have to grow so six parties of three are not on top of each other
## from the first minute (see the bible's floor size constraint). Two paths were
## identified by reading as the ones that scale with the whole floor rather than
## with what is near the viewer, and reading is not measuring:
##
##   - [VisionField] keeps its segments unculled, and every [Concealable] on the
##     floor is tested against them each frame;
##   - every enemy asks the controller for the whole floor's segments ten times a
##     second for sight and hearing.
##
## So this prints, per room count: how long a floor takes to generate, how many
## attempts it needed, how many wall segments it ends up with, how long the
## occlusion build takes, and how long one visibility update and one line of
## sight query cost against that segment list.
##
## Run from the repository root:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/measure_floor_cost.gd
##
## Headless is fine here: nothing is rendered, only counted.

const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const PROFILE: String = "res://src/resources/vision/default_vision_profile.tres"

## The room counts to compare. Twelve is today's floor; forty eight is the
## target; sixty is the export range's ceiling.
const COUNTS: Array[int] = [12, 24, 36, 48, 60]

## Seeds per room count, so a single unlucky layout does not read as a trend.
const SEEDS: int = 8

## Line of sight queries per sample, because one is too fast to time.
const QUERIES: int = 200


func _initialize() -> void:
	var profile: VisionProfile = load(PROFILE) as VisionProfile
	print(
		(
			"rooms  gen ms  attempts  segments  occl ms  update ms  %d floor los  %d field  ok"
			% [QUERIES, QUERIES]
		)
	)
	for count in COUNTS:
		_measure(count, profile)
	quit(0)


func _measure(count: int, profile: VisionProfile) -> void:
	var config: FloorConfig = (load(CONFIG) as FloorConfig).duplicate(true)
	config.room_count = count

	var generated: float = 0.0
	var attempts: int = 0
	var made: int = 0
	var last: FloorPlan = null

	for seed_index in SEEDS:
		var rng: DeterministicRng = DeterministicRng.new(7_000_000 + seed_index)
		var began: int = Time.get_ticks_usec()
		var result: FloorGenerator.Result = FloorGenerator.generate(config, rng, 1, rng.get_seed())
		generated += float(Time.get_ticks_usec() - began) / 1000.0
		attempts += result.attempts
		if result.plan != null:
			made += 1
			last = result.plan

	if last == null:
		print(
			(
				"%5d  %6.1f  %8.2f  no layout reached the required shape"
				% [count, generated / float(SEEDS), float(attempts) / float(SEEDS)]
			)
		)
		return

	var walls: Array[Rect2] = _blockers(last, config)
	var began_occlusion: int = Time.get_ticks_usec()
	var segments: PackedVector2Array = Occlusion.rects_to_segments(walls)
	var occlusion_ms: float = float(Time.get_ticks_usec() - began_occlusion) / 1000.0

	var origin: Vector2 = last.entrance_position
	# A burning torch on the viewer, because without one every visibility test
	# fails at the cheap polygon check and the ray cast this is here to measure
	# never runs.
	var torch: LightSource = LightSource.new(origin, config.light_radius)
	var lights: Array[LightSource] = [torch]

	var field: VisionField = VisionField.new()
	var began_update: int = Time.get_ticks_usec()
	field.update(origin, profile, segments, lights)
	var update_ms: float = float(Time.get_ticks_usec() - began_update) / 1000.0

	# What a naive consumer pays: one ray against every wall on the floor. Kept as
	# the baseline the culling is judged against rather than as anything the game
	# still does.
	# Close enough to be inside the sweep and inside the torch, so the lighting
	# ray really is cast rather than skipped.
	var target: Vector2 = origin + Vector2(96.0, 64.0)
	var began_los: int = Time.get_ticks_usec()
	for i in QUERIES:
		Occlusion.has_line_of_sight(origin, target, segments)
	var los_ms: float = float(Time.get_ticks_usec() - began_los) / 1000.0

	# What the field actually pays now: the same question asked the way
	# `_apply_concealment` asks it, against walls culled to the lighting reach.
	var began_field: int = Time.get_ticks_usec()
	for i in QUERIES:
		field.is_point_visible(target)
	var field_ms: float = float(Time.get_ticks_usec() - began_field) / 1000.0

	print(
		(
			"%5d  %6.1f  %8.2f  %8d  %7.2f  %9.2f  %10.2f  %6.2f  %d/%d"
			% [
				count,
				generated / float(SEEDS),
				float(attempts) / float(SEEDS),
				segments.size() / 2,
				occlusion_ms,
				update_ms,
				los_ms,
				field_ms,
				made,
				SEEDS,
			]
		)
	)


## Every wall on the floor, which is what sight is cast against. The same
## rectangles `FloorBuilder` gives the occluder, so this measures the real list
## rather than an approximation of it.
func _blockers(plan: FloorPlan, config: FloorConfig) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		for wall in RoomGeometry.perimeter_walls(
			room.door_mask, plan.cell_size, config.wall_thickness, config.door_width
		):
			rects.append(Rect2(origin + wall.position, wall.size))
		for wall in room.definition.interior_walls:
			rects.append(Rect2(origin + wall.position, wall.size))
	return rects
