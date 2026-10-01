extends GdUnitTestSuite
## The 3D picture's geometry, as rules: where a point of the plane stands in it, what each
## tile of ground is, and the meshes built from a floor's rectangles.

# --- Where things stand -----------------------------------------------------------


func test_a_point_on_the_plane_comes_back_from_the_picture() -> void:
	for point: Vector2 in [Vector2.ZERO, Vector2(96.0, -40.0), Vector2(-1234.5, 777.25)]:
		var seen: Vector3 = WorldSpace.to_view(point, 1.5)
		assert_float(seen.y).is_equal(1.5)
		assert_vector(WorldSpace.to_plane(seen)).is_equal_approx(point, Vector2(0.001, 0.001))


func test_a_metre_is_a_floor_tile() -> void:
	assert_float(WorldSpace.metres(32.0)).is_equal(1.0)
	var room: Rect2 = WorldSpace.rect_metres(Rect2(64.0, 32.0, 640.0, 448.0))
	assert_vector(room.position).is_equal(Vector2(2.0, 1.0))
	assert_vector(room.size).is_equal(Vector2(20.0, 14.0))


# --- What the ground is -----------------------------------------------------------


func _shape() -> FloorShape:
	# A room of floor with a pit in it, a bridge over the pit, and a wall along the top.
	return FloorShape.new(
		[Rect2(0.0, 0.0, 256.0, 32.0)],
		[Rect2(0.0, 32.0, 256.0, 192.0)],
		[Rect2(64.0, 96.0, 128.0, 64.0)],
		[Rect2(64.0, 96.0, 32.0, 64.0)],
		32
	)


func test_each_tile_is_what_the_rectangle_over_its_centre_says() -> void:
	var grid: GroundGrid = GroundGrid.new(_shape())
	assert_int(grid.kind_at(Vector2i(0, 0))).is_equal(GroundGrid.Kind.WALL)
	assert_int(grid.kind_at(Vector2i(0, 1))).is_equal(GroundGrid.Kind.FLOOR)
	assert_int(grid.kind_at(Vector2i(3, 3))).is_equal(GroundGrid.Kind.PIT)
	# A bridge is kept apart from floor, where the map calls both ground.
	assert_int(grid.kind_at(Vector2i(2, 3))).is_equal(GroundGrid.Kind.BRIDGE)
	assert_int(grid.kind_at(Vector2i(40, 40))).is_equal(GroundGrid.Kind.NONE)


func test_ground_comes_out_as_runs_covering_every_floor_tile_once() -> void:
	var grid: GroundGrid = GroundGrid.new(_shape())
	var runs: Array[Rect2] = grid.runs_of(GroundGrid.Kind.FLOOR)
	var area: float = 0.0
	for run in runs:
		area += run.get_area()
	var tiles: int = 0
	var bounds: Rect2i = grid.get_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			if grid.kind_at(Vector2i(x, y)) == GroundGrid.Kind.FLOOR:
				tiles += 1
	assert_float(area).is_equal(float(tiles * 32 * 32))
	# Merged along each row, so far fewer runs than tiles.
	assert_int(runs.size()).is_less(tiles / 2)


# --- Meshes -----------------------------------------------------------------------


## Every triangle of [param mesh]'s surface [param surface], as [a, b, c, normal].
func _triangles(mesh: ArrayMesh, surface: int) -> Array[Array]:
	var arrays: Array = mesh.surface_get_arrays(surface)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		indices = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		for index in vertices.size():
			indices.append(index)
	var found: Array[Array] = []
	for start in range(0, indices.size(), 3):
		(
			found
			. append(
				[
					vertices[indices[start]],
					vertices[indices[start + 1]],
					vertices[indices[start + 2]],
					normals[indices[start]],
				]
			)
		)
	return found


func test_a_wall_is_a_box_with_its_sides_and_its_top_apart() -> void:
	var mesh: ArrayMesh = ViewMeshes.walls([Rect2(0.0, 0.0, 64.0, 32.0)], 3.0)
	assert_int(mesh.get_surface_count()).is_equal(2)
	# Four sides of two triangles, and a top of two.
	assert_int(_triangles(mesh, 0).size()).is_equal(8)
	assert_int(_triangles(mesh, 1).size()).is_equal(2)
	var aabb: AABB = mesh.get_aabb()
	assert_vector(aabb.position).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.001)
	assert_vector(aabb.size).is_equal_approx(Vector3(2.0, 3.0, 1.0), Vector3.ONE * 0.001)


func test_every_face_is_wound_to_be_seen_from_outside() -> void:
	# Godot draws the clockwise side of a triangle, so the side it draws is the one the
	# winding's normal points away from. A face wound the other way is culled from outside.
	var mesh: ArrayMesh = ViewMeshes.walls([Rect2(32.0, 64.0, 96.0, 64.0)], 2.0)
	var centre: Vector3 = mesh.get_aabb().get_center()
	for surface in mesh.get_surface_count():
		for triangle in _triangles(mesh, surface):
			var a: Vector3 = triangle[0]
			var wound: Vector3 = (triangle[2] - a).cross(triangle[1] - a).normalized()
			var normal: Vector3 = triangle[3]
			assert_float(wound.dot(normal)).is_greater(0.99)
			assert_float((a - centre).dot(normal)).is_greater(0.0)


func test_brick_courses_run_level_round_a_corner() -> void:
	# The texture is laid along the world, so where two faces meet at a corner the height
	# read from each is the same and the courses line up.
	var up: float = 1.25
	var south: Vector2 = ViewMeshes.uv_of(Vector3(3.0, up, 2.0), Vector3.BACK)
	var east: Vector2 = ViewMeshes.uv_of(Vector3(3.0, up, 2.0), Vector3.RIGHT)
	assert_float(south.y).is_equal(east.y)
	assert_float(south.y).is_equal(-up)


func test_a_pit_has_sides_only_where_it_meets_solid_ground() -> void:
	var grid: GroundGrid = GroundGrid.new(_shape())
	var mesh: ArrayMesh = ViewMeshes.pits(grid, grid.get_bounds(), 4.0)
	var floor_triangles: int = 0
	var side_triangles: int = 0
	for triangle in _triangles(mesh, 0):
		var normal: Vector3 = triangle[3]
		if normal.y > 0.5:
			floor_triangles += 1
			assert_float((triangle[0] as Vector3).y).is_equal(-4.0)
		else:
			side_triangles += 1
	# Eight tiles of pit and bridge, each with a floor at the bottom.
	assert_int(floor_triangles).is_equal(16)
	# The drop's edge: four tiles along the top and bottom, two up each end.
	assert_int(side_triangles).is_equal(24)


func test_an_empty_list_builds_an_empty_mesh() -> void:
	assert_int(ViewMeshes.walls([], 3.0).get_surface_count()).is_equal(0)
	assert_int(ViewMeshes.ground([]).get_surface_count()).is_equal(0)
