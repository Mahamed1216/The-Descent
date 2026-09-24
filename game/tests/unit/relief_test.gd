extends GdUnitTestSuite
## Normal maps made from flat painted art: the convention they are stored in, and that
## each kind of relief faces the way a light needs it to.
##
## Every assertion here is about direction, because direction is the whole point: a
## torch has to light the side of a stone or a body that faces it and leave the far
## side dark, and a normal map that points the wrong way lights exactly the wrong half.


func _flat_field(size: Vector2i, height: float = 0.0) -> PackedFloat32Array:
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size.x * size.y)
	heights.fill(height)
	return heights


## A picture of one solid block in the middle of clear space.
func _block(size: Vector2i, block: Rect2i, colour: Color = Color(0.5, 0.45, 0.4)) -> Image:
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(block, colour)
	return image


# --- The convention ---------------------------------------------------------------


func test_a_surface_facing_out_of_the_screen_is_stored_flat() -> void:
	assert_that(Relief.encode(Vector3(0.0, 0.0, 1.0))).is_equal(Relief.FLAT)


func test_green_is_stored_up_the_screen() -> void:
	# Godot reads a 2D normal map green up and turns it onto the screen's y down
	# itself. Measured in the engine before anything relied on it: a normal stored
	# this way round and tilted north is lit by a light to its north.
	var north: Color = Relief.encode(Vector3(0.0, -1.0, 1.0))
	assert_float(north.g).is_greater(0.5)
	var south: Color = Relief.encode(Vector3(0.0, 1.0, 1.0))
	assert_float(south.g).is_less(0.5)
	var east: Color = Relief.encode(Vector3(1.0, 0.0, 1.0))
	assert_float(east.r).is_greater(0.5)


func test_decoding_undoes_encoding() -> void:
	for normal in [Vector3(0.3, -0.4, 0.87), Vector3(-0.6, 0.1, 0.79), Vector3(0, 0, 1)]:
		var back: Vector3 = Relief.decode(Relief.encode(normal))
		assert_float(back.distance_to(normal.normalized())).is_less(0.02)


# --- Heights to normals ----------------------------------------------------------------


func test_level_ground_faces_straight_out() -> void:
	var size: Vector2i = Vector2i(6, 6)
	for normal in Relief.normals_of(_flat_field(size, 3.0), size):
		assert_float(normal.distance_to(Vector3(0, 0, 1))).is_less(0.0001)


func test_a_slope_faces_downhill() -> void:
	# Rising to the east, so the surface leans back towards the west.
	var size: Vector2i = Vector2i(8, 8)
	var heights: PackedFloat32Array = _flat_field(size)
	for y in size.y:
		for x in size.x:
			heights[y * size.x + x] = float(x)
	var middle: Vector3 = Relief.normals_of(heights, size)[4 * size.x + 4]
	assert_float(middle.x).is_less(0.0)
	assert_float(absf(middle.y)).is_less(0.0001)
	# One pixel up for every pixel across is forty five degrees.
	assert_float(middle.x).is_equal_approx(-sqrt(0.5), 0.001)


func test_a_wrapped_field_joins_its_edges() -> void:
	# A tile laid beside copies of itself: the bump along its west edge is also just
	# past its east edge, in the next copy along, so the ground rises beyond the east
	# edge and that edge leans back to the west. Unwrapped, nothing is there.
	var size: Vector2i = Vector2i(6, 6)
	var heights: PackedFloat32Array = _flat_field(size)
	for y in size.y:
		heights[y * size.x] = 2.0
	var wrapped: PackedVector3Array = Relief.normals_of(heights, size, true)
	var clamped: PackedVector3Array = Relief.normals_of(heights, size, false)
	var east_edge: int = 3 * size.x + size.x - 1
	assert_float(wrapped[east_edge].x).is_less(0.0)
	assert_float(clamped[east_edge].x).is_equal_approx(0.0, 0.0001)


# --- Objects -------------------------------------------------------------------------


func test_a_body_rounds_away_from_the_viewer_at_its_edges() -> void:
	# Each side of a silhouette faces outwards, so a light on that side lights it.
	var albedo: Image = _block(Vector2i(24, 24), Rect2i(4, 4, 16, 16))
	var map: Image = Relief.object_map(albedo, 4.0, 0.0)
	assert_float(Relief.decode(map.get_pixel(4, 12)).x).is_less(-0.3)
	assert_float(Relief.decode(map.get_pixel(19, 12)).x).is_greater(0.3)
	assert_float(Relief.decode(map.get_pixel(12, 4)).y).is_less(-0.3)
	assert_float(Relief.decode(map.get_pixel(12, 19)).y).is_greater(0.3)


func test_the_middle_of_a_broad_body_is_level() -> void:
	var albedo: Image = _block(Vector2i(40, 40), Rect2i(4, 4, 32, 32))
	var map: Image = Relief.object_map(albedo, 4.0, 0.0)
	assert_float(Relief.decode(map.get_pixel(20, 20)).z).is_greater(0.99)


func test_where_there_is_no_art_the_map_is_flat() -> void:
	var albedo: Image = _block(Vector2i(24, 24), Rect2i(6, 6, 8, 8))
	var map: Image = Relief.object_map(albedo, 4.0, 2.0)
	assert_bool(_faces_out(map.get_pixel(1, 1))).is_true()
	assert_bool(_faces_out(map.get_pixel(22, 22))).is_true()


func test_painted_detail_stands_out_of_the_body() -> void:
	# A dark stripe painted across a broad body is sunk into it, so its two sides
	# lean in towards it and a light catches one side and not the other.
	var albedo: Image = _block(Vector2i(40, 40), Rect2i(2, 2, 36, 36), Color(0.7, 0.7, 0.7))
	albedo.fill_rect(Rect2i(19, 8, 2, 24), Color(0.1, 0.1, 0.1))
	var flat: Image = Relief.object_map(albedo, 4.0, 0.0)
	var detailed: Image = Relief.object_map(albedo, 4.0, 4.0)
	assert_float(absf(Relief.decode(flat.get_pixel(18, 20)).x)).is_less(0.05)
	assert_float(Relief.decode(detailed.get_pixel(18, 20)).x).is_greater(0.1)
	assert_float(Relief.decode(detailed.get_pixel(21, 20)).x).is_less(-0.1)


func test_an_area_is_worked_alone() -> void:
	# A character sheet is worked cell by cell. What lies outside an area must not
	# change the relief inside it, however close it sits.
	var albedo: Image = _block(Vector2i(40, 20), Rect2i(2, 2, 14, 14))
	var alone: Image = Relief.object_map(albedo, 4.0, 2.0, [Rect2i(0, 0, 18, 20)])
	albedo.fill_rect(Rect2i(19, 2, 14, 14), Color(0.9, 0.9, 0.9))
	var crowded: Image = Relief.object_map(albedo, 4.0, 2.0, [Rect2i(0, 0, 18, 20)])
	assert_that(crowded.get_region(Rect2i(0, 0, 18, 20)).get_data()).is_equal(
		alone.get_region(Rect2i(0, 0, 18, 20)).get_data()
	)


func test_the_distance_to_the_edge_is_counted_in_pixels() -> void:
	var size: Vector2i = Vector2i(9, 9)
	var solid: PackedByteArray = PackedByteArray()
	solid.resize(81)
	solid.fill(1)
	var distance: PackedFloat32Array = Relief.distance_to_clear(solid, size)
	# The field's own edge counts as clear, so its border is one step in.
	assert_float(distance[0]).is_equal_approx(1.0, 0.01)
	assert_float(distance[4 * 9 + 4]).is_equal_approx(5.0, 0.01)


func test_a_dome_rises_steeply_at_its_edge_and_levels_off() -> void:
	var previous: float = -1.0
	var previous_rise: float = INF
	for step in range(1, 8):
		var height: float = Relief.dome(float(step), 5.0)
		assert_float(height).is_greater_equal(previous)
		var rise: float = height - maxf(previous, 0.0)
		assert_float(rise).is_less_equal(previous_rise + 0.0001)
		previous_rise = rise
		previous = height
	assert_float(Relief.dome(20.0, 5.0)).is_equal_approx(5.0, 0.0001)


# --- Surfaces ------------------------------------------------------------------------


func test_a_stone_bevels_down_into_its_joints() -> void:
	# A single stone with mortar round it: each side of the stone leans out over the
	# joint beside it.
	var tile: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	tile.fill(Color(0.05, 0.05, 0.05))
	tile.fill_rect(Rect2i(1, 1, 14, 14), Color(0.5, 0.5, 0.5))
	var joints: PackedByteArray = Relief.joints_darker_than(tile, 0.1)
	var heights: PackedFloat32Array = Relief.surface_heights(tile, joints, 3.0, 2.0, 0.0)
	var normals: PackedVector3Array = Relief.normals_of(heights, Vector2i(16, 16), true)
	assert_float(normals[8 * 16 + 1].x).is_less(-0.2)
	assert_float(normals[8 * 16 + 14].x).is_greater(0.2)
	assert_float(normals[1 * 16 + 8].y).is_less(-0.2)
	assert_float(normals[14 * 16 + 8].y).is_greater(0.2)
	assert_float(normals[8 * 16 + 8].z).is_greater(0.99)


func test_a_joint_is_found_by_how_dark_it_is() -> void:
	var tile: Image = Image.create(2, 1, false, Image.FORMAT_RGBA8)
	tile.set_pixel(0, 0, Color(0.05, 0.05, 0.06))
	tile.set_pixel(1, 0, Color(0.4, 0.4, 0.4))
	var joints: PackedByteArray = Relief.joints_darker_than(tile, 0.1)
	assert_int(joints[0]).is_equal(1)
	assert_int(joints[1]).is_equal(0)


func test_a_wall_face_is_turned_to_face_the_room() -> void:
	var turned: Vector3 = Relief.tilt_south(Vector3(0, 0, 1), deg_to_rad(45.0))
	assert_float(turned.y).is_equal_approx(sqrt(0.5), 0.001)
	assert_float(turned.z).is_equal_approx(sqrt(0.5), 0.001)
	# A brick's top bevel still leans further north than its face does, so the top of
	# a brick catches light from above the wall.
	var top_bevel: Vector3 = Relief.tilt_south(Vector3(0, -0.5, 0.87).normalized(), deg_to_rad(45))
	assert_float(top_bevel.y).is_less(turned.y)


## Whether a stored normal faces straight out of the screen. Eight bits a channel
## cannot hold the half way value exactly, so flat is within a step of it.
func _faces_out(colour: Color) -> bool:
	return Relief.decode(colour).distance_to(Vector3(0.0, 0.0, 1.0)) < 0.01
