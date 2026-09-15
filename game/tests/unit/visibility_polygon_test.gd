extends GdUnitTestSuite
## Guards the visibility polygon, the single source of truth that both masks the
## screen and decides what the game will admit to.


func _pillar() -> PackedVector2Array:
	return Occlusion.rect_to_segments(Rect2(30.0, -10.0, 20.0, 20.0))


func test_open_ground_produces_a_ring_at_the_view_distance() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(
		Vector2.ZERO, PackedVector2Array(), 100.0
	)
	assert_int(polygon.size()).is_greater(8)
	for point in polygon:
		assert_float(point.length()).is_equal_approx(100.0, 0.5)


func test_the_viewer_is_always_inside_its_own_polygon() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, _pillar(), 200.0)
	assert_bool(VisibilityPolygon.contains(polygon, Vector2.ZERO)).is_true()


func test_a_pillar_casts_a_shadow_behind_itself() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, _pillar(), 200.0)
	# In front of the pillar is visible.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(20.0, 0.0))).is_true()
	# Directly behind it is not.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 0.0))).is_false()
	# Beside it, clear of the shadow, is visible again.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 90.0))).is_true()


func test_polygon_is_clipped_to_the_view_distance() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(
		Vector2.ZERO, PackedVector2Array(), 80.0
	)
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(70.0, 0.0))).is_true()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(200.0, 0.0))).is_false()


func test_a_doorway_lets_sight_through_but_not_around() -> void:
	# A wall at x = 40 with a gap between y = -6 and y = 6.
	var wall: PackedVector2Array = PackedVector2Array(
		[
			Vector2(40.0, -100.0),
			Vector2(40.0, -6.0),
			Vector2(40.0, 6.0),
			Vector2(40.0, 100.0),
		]
	)
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, wall, 200.0)

	# Straight through the gap is visible.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 0.0))).is_true()
	# Off to the side, behind the solid wall, is not.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 70.0))).is_false()


func test_stepping_sideways_changes_what_the_doorway_reveals() -> void:
	# This is the behaviour that makes a corridor open up as the player moves,
	# and it is why rays are nudged either side of each corner.
	var wall: PackedVector2Array = PackedVector2Array(
		[
			Vector2(40.0, -100.0),
			Vector2(40.0, -6.0),
			Vector2(40.0, 6.0),
			Vector2(40.0, 100.0),
		]
	)
	var target: Vector2 = Vector2(120.0, 40.0)

	# A sightline from (0, y) to the target crosses the wall at (2y + 40) / 3.
	# From the centre that is 13.3, inside the solid lower wall, so the target
	# is hidden.
	var centred: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, wall, 250.0)
	assert_bool(VisibilityPolygon.contains(centred, target)).is_false()

	# From y = -20 the same sightline crosses at 0, squarely inside the gap, so
	# stepping up the corridor brings the target into view.
	var offset: PackedVector2Array = VisibilityPolygon.compute(Vector2(0.0, -20.0), wall, 250.0)
	assert_bool(VisibilityPolygon.contains(offset, target)).is_true()


func test_a_sealed_box_confines_the_viewer() -> void:
	var box: PackedVector2Array = Occlusion.rect_to_segments(Rect2(-40.0, -40.0, 80.0, 80.0))
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, box, 300.0)

	assert_bool(VisibilityPolygon.contains(polygon, Vector2(20.0, 20.0))).is_true()
	# Nothing outside the box may be seen, in any direction.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(100.0, 0.0))).is_false()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(-100.0, 0.0))).is_false()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(0.0, 100.0))).is_false()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(0.0, -100.0))).is_false()


func test_zero_view_distance_produces_no_polygon() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, _pillar(), 0.0)
	assert_int(polygon.size()).is_equal(0)
	assert_bool(VisibilityPolygon.contains(polygon, Vector2.ZERO)).is_false()


func test_contains_rejects_a_degenerate_polygon() -> void:
	(
		assert_bool(VisibilityPolygon.contains(PackedVector2Array([Vector2.ZERO]), Vector2.ZERO))
		. is_false()
	)


func test_polygon_is_deterministic() -> void:
	var first: PackedVector2Array = VisibilityPolygon.compute(Vector2(5.0, 7.0), _pillar(), 150.0)
	var second: PackedVector2Array = VisibilityPolygon.compute(Vector2(5.0, 7.0), _pillar(), 150.0)
	assert_int(first.size()).is_equal(second.size())
	for index in first.size():
		assert_vector(first[index]).is_equal(second[index])


func test_circle_helper_produces_the_requested_radius() -> void:
	var circle: PackedVector2Array = VisibilityPolygon.circle(Vector2(10.0, 10.0), 25.0, 16)
	assert_int(circle.size()).is_equal(16)
	for point in circle:
		assert_float(point.distance_to(Vector2(10.0, 10.0))).is_equal_approx(25.0, 0.001)
