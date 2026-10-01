extends GdUnitTestSuite
## The faster sight is the same sight. Walls are sorted into slices of the turn, ordered
## nearest first, and found through a grid; none of that may change a single answer, so
## each is checked against the plain method, every ray against every wall, on seeded
## random layouts of walls, from places inside rooms, in corridors and inside walls.
##
## A faster polygon that was a different polygon would be a hole in the darkness.

## How many layouts, and how many places in each, the answers are compared at.
const LAYOUTS: int = 10
const PLACES: int = 8
const SIGHT: float = 420.0


## A floor's worth of walls in a square [param extent] across: a ring round the edge and
## rectangles strewn inside it, some touching, some overlapping, as rooms are built.
func _walls(rng: DeterministicRng, extent: float) -> PackedVector2Array:
	var rects: Array[Rect2] = [
		Rect2(0.0, 0.0, extent, 16.0),
		Rect2(0.0, extent - 16.0, extent, 16.0),
		Rect2(0.0, 0.0, 16.0, extent),
		Rect2(extent - 16.0, 0.0, 16.0, extent),
	]
	for index in 26:
		var size: Vector2 = Vector2(rng.next_float(16.0, 160.0), rng.next_float(16.0, 96.0))
		if rng.chance(0.5):
			size = Vector2(size.y, size.x)
		var at: Vector2 = Vector2(
			rng.next_float(0.0, extent - size.x), rng.next_float(0.0, extent - size.y)
		)
		rects.append(Rect2(at.floor(), size.floor()))
	return Occlusion.rects_to_segments(rects)


## The sight polygon as it was cast before any of this: every ray against every wall.
func _plain_polygon(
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


func test_the_sliced_sweep_is_the_plain_sweep_everywhere() -> void:
	var rng: DeterministicRng = DeterministicRng.new(4711)
	for layout in LAYOUTS:
		var walls: PackedVector2Array = _walls(rng, 1000.0)
		for place in PLACES:
			var origin: Vector2 = Vector2(rng.next_float(0.0, 1000.0), rng.next_float(0.0, 1000.0))
			var plain: PackedVector2Array = _plain_polygon(origin, walls, SIGHT)
			var sliced: PackedVector2Array = VisibilityPolygon.compute(origin, walls, SIGHT)
			assert_int(sliced.size()).override_failure_message(str(origin)).is_equal(plain.size())
			for index in mini(plain.size(), sliced.size()):
				(
					assert_float(sliced[index].distance_to(plain[index]))
					. override_failure_message("vertex %d from %s" % [index, origin])
					. is_less_equal(0.001)
				)


func test_a_light_sees_through_its_slices_exactly_what_it_saw_through_every_wall() -> void:
	var rng: DeterministicRng = DeterministicRng.new(1066)
	for layout in LAYOUTS:
		var walls: PackedVector2Array = _walls(rng, 800.0)
		var light: Vector2 = Vector2(rng.next_float(0.0, 800.0), rng.next_float(0.0, 800.0))
		var lines: SightLines = SightLines.around(light, walls, 300.0)
		for sample in 60:
			var point: Vector2 = (
				light
				+ Vector2.RIGHT.rotated(rng.next_float(0.0, TAU)) * (rng.next_float(0.0, 300.0))
			)
			(
				assert_bool(lines.sees(point))
				. override_failure_message("%s from %s" % [point, light])
				. is_equal(Occlusion.has_line_of_sight(light, point, walls))
			)


func test_the_grid_finds_exactly_the_walls_measuring_every_wall_finds() -> void:
	var rng: DeterministicRng = DeterministicRng.new(1415)
	for layout in LAYOUTS:
		var walls: PackedVector2Array = _walls(rng, 1200.0)
		var grid: WallGrid = WallGrid.of(walls)
		for place in PLACES:
			var point: Vector2 = Vector2(
				rng.next_float(-100.0, 1300.0), rng.next_float(-100.0, 1300.0)
			)
			var reach: float = rng.next_float(40.0, 500.0)
			assert_array(Array(grid.near(point, reach))).is_equal(
				Array(Occlusion.cull_to_radius(point, walls, reach))
			)


func test_a_wall_touching_the_viewer_is_tested_by_every_ray() -> void:
	# Standing on a wall's line, it spans no clean arc; it must still stop every ray it
	# crosses.
	var walls: PackedVector2Array = Occlusion.rect_to_segments(Rect2(0.0, 0.0, 200.0, 20.0))
	var slices: VisibilityPolygon.Slices = VisibilityPolygon.sort_into_slices(
		Vector2(100.0, 0.0), walls
	)
	assert_int(slices.everywhere.size()).is_greater(0)
	assert_array(VisibilityPolygon.compute(Vector2(100.0, 0.0), walls, 300.0)).is_equal(
		_plain_polygon(Vector2(100.0, 0.0), walls, 300.0)
	)
