extends GdUnitTestSuite
## Encodes the four Phase 2 acceptance criteria as executable rules:
## an unlit adjacent room is black, closed doors block vision, a long corridor
## disappears past light range, and removing a torch immediately hides live
## information.

const ROOM_WALL_X: float = 60.0


func _profile(view_distance: float = 190.0) -> VisionProfile:
	var profile: VisionProfile = VisionProfile.new()
	profile.view_distance = view_distance
	profile.dark_vision_radius = 0.0
	profile.personal_glow_radius = 0.0
	return profile


## Two rooms separated by a wall at x = 60 with a doorway gap between y = -8
## and y = 8. The viewer stands at the origin in the left room.
func _two_rooms_with_doorway() -> PackedVector2Array:
	return PackedVector2Array(
		[
			Vector2(ROOM_WALL_X, -120.0),
			Vector2(ROOM_WALL_X, -8.0),
			Vector2(ROOM_WALL_X, 8.0),
			Vector2(ROOM_WALL_X, 120.0),
		]
	)


func _closed_door() -> PackedVector2Array:
	return PackedVector2Array([Vector2(ROOM_WALL_X, -8.0), Vector2(ROOM_WALL_X, 8.0)])


func _torch(position: Vector2, radius: float = 70.0) -> LightSource:
	return LightSource.new(position, radius)


# --- Acceptance: an unlit adjacent room is black ---------------------------


func test_adjacent_room_in_line_of_sight_but_unlit_stays_hidden() -> void:
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = [_torch(Vector2.ZERO, 40.0)]
	field.update(Vector2.ZERO, _profile(), _two_rooms_with_doorway(), lights)

	var beyond_doorway: Vector2 = Vector2(100.0, 0.0)
	# The doorway is open, so there is nothing blocking sight.
	assert_bool(field.has_line_of_sight_to(beyond_doorway)).is_true()
	# It is still black, because no light reaches it.
	assert_bool(field.is_point_revealed(beyond_doorway)).is_false()
	assert_bool(field.is_point_visible(beyond_doorway)).is_false()


func test_lighting_the_adjacent_room_reveals_it() -> void:
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = [_torch(Vector2.ZERO, 40.0), _torch(Vector2(100.0, 0.0))]
	field.update(Vector2.ZERO, _profile(), _two_rooms_with_doorway(), lights)

	assert_bool(field.is_point_visible(Vector2(100.0, 0.0))).is_true()


# --- Acceptance: closed doors block vision ---------------------------------


func test_closed_door_hides_a_lit_room_behind_it() -> void:
	var segments: PackedVector2Array = _two_rooms_with_doorway()
	segments.append_array(_closed_door())

	var field: VisionField = VisionField.new()
	# A torch is burning in the far room, and it must not help.
	var lights: Array[LightSource] = [_torch(Vector2(100.0, 0.0))]
	field.update(Vector2.ZERO, _profile(), segments, lights)

	assert_bool(field.has_line_of_sight_to(Vector2(100.0, 0.0))).is_false()
	assert_bool(field.is_point_visible(Vector2(100.0, 0.0))).is_false()


func test_opening_the_door_reveals_the_lit_room() -> void:
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = [_torch(Vector2(100.0, 0.0))]
	# The same scene with the door segment removed.
	field.update(Vector2.ZERO, _profile(), _two_rooms_with_doorway(), lights)

	assert_bool(field.is_point_visible(Vector2(100.0, 0.0))).is_true()


func test_closed_door_also_stops_the_light_itself() -> void:
	var segments: PackedVector2Array = _two_rooms_with_doorway()
	segments.append_array(_closed_door())
	var lights: Array[LightSource] = [_torch(Vector2(100.0, 0.0))]
	# Light must stop at a closed door, not merely be masked by it.
	assert_bool(LightField.is_lit(Vector2(10.0, 0.0), lights, segments)).is_false()


func test_a_wall_hides_what_is_directly_behind_it() -> void:
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = [_torch(Vector2.ZERO, 200.0)]
	field.update(Vector2.ZERO, _profile(), _two_rooms_with_doorway(), lights)

	# Straight through the solid part of the wall, well away from the doorway.
	assert_bool(field.is_point_visible(Vector2(100.0, 60.0))).is_false()


# --- Acceptance: long corridors disappear ----------------------------------


func test_a_lit_corridor_still_ends_at_the_view_distance() -> void:
	var field: VisionField = VisionField.new()
	# A light far larger than the view distance, so only the view limit applies.
	var lights: Array[LightSource] = [_torch(Vector2.ZERO, 2000.0)]
	field.update(Vector2.ZERO, _profile(120.0), PackedVector2Array(), lights)

	assert_bool(field.is_point_visible(Vector2(100.0, 0.0))).is_true()
	assert_bool(field.is_point_visible(Vector2(400.0, 0.0))).is_false()


func test_an_unlit_corridor_ends_at_the_light_radius() -> void:
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = [_torch(Vector2.ZERO, 60.0)]
	field.update(Vector2.ZERO, _profile(400.0), PackedVector2Array(), lights)

	assert_bool(field.is_point_visible(Vector2(30.0, 0.0))).is_true()
	# Beyond the torch, the corridor is in line of sight but black.
	assert_bool(field.has_line_of_sight_to(Vector2(200.0, 0.0))).is_true()
	assert_bool(field.is_point_visible(Vector2(200.0, 0.0))).is_false()


# --- Acceptance: removing a torch immediately hides information -------------


func test_extinguishing_a_torch_hides_the_room_at_once() -> void:
	var torch: LightSource = _torch(Vector2(40.0, 0.0))
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = [torch]
	var target: Vector2 = Vector2(60.0, 0.0)

	field.update(Vector2.ZERO, _profile(), PackedVector2Array(), lights)
	assert_bool(field.is_point_visible(target)).is_true()

	# No recompute, no frame boundary: the answer changes the moment it is out.
	torch.enabled = false
	assert_bool(field.is_point_visible(target)).is_false()


func test_dropping_the_only_light_leaves_nothing_visible() -> void:
	var field: VisionField = VisionField.new()
	var empty: Array[LightSource] = []
	field.update(Vector2.ZERO, _profile(), PackedVector2Array(), empty)

	assert_bool(field.is_point_visible(Vector2(20.0, 0.0))).is_false()
	assert_bool(field.is_point_visible(Vector2.ZERO)).is_false()


# --- Special vision ---------------------------------------------------------


func test_dark_vision_reveals_without_any_light() -> void:
	var profile: VisionProfile = _profile()
	profile.dark_vision_radius = 90.0

	var field: VisionField = VisionField.new()
	var empty: Array[LightSource] = []
	field.update(Vector2.ZERO, profile, PackedVector2Array(), empty)

	assert_bool(field.is_point_visible(Vector2(50.0, 0.0))).is_true()
	# It is a radius, not permission to see the whole floor.
	assert_bool(field.is_point_visible(Vector2(150.0, 0.0))).is_false()


func test_dark_vision_still_cannot_see_through_walls() -> void:
	var profile: VisionProfile = _profile()
	profile.dark_vision_radius = 300.0

	var segments: PackedVector2Array = _two_rooms_with_doorway()
	segments.append_array(_closed_door())

	var field: VisionField = VisionField.new()
	var empty: Array[LightSource] = []
	field.update(Vector2.ZERO, profile, segments, empty)

	assert_bool(field.is_point_visible(Vector2(100.0, 60.0))).is_false()


func test_light_sensitivity_reports_being_dazzled() -> void:
	var profile: VisionProfile = _profile()
	profile.light_sensitivity_threshold = 0.5

	var field: VisionField = VisionField.new()
	var bright: Array[LightSource] = [_torch(Vector2.ZERO, 100.0)]
	field.update(Vector2.ZERO, profile, PackedVector2Array(), bright)
	assert_bool(field.is_viewer_dazzled()).is_true()

	var empty: Array[LightSource] = []
	field.update(Vector2.ZERO, profile, PackedVector2Array(), empty)
	assert_bool(field.is_viewer_dazzled()).is_false()


# --- Multi point sampling ---------------------------------------------------


func test_an_entity_is_visible_if_any_sampled_point_is() -> void:
	var field: VisionField = VisionField.new()
	var lights: Array[LightSource] = [_torch(Vector2.ZERO, 60.0)]
	field.update(Vector2.ZERO, _profile(), PackedVector2Array(), lights)

	var straddling: PackedVector2Array = PackedVector2Array(
		[Vector2(300.0, 0.0), Vector2(30.0, 0.0)]
	)
	assert_bool(field.is_any_point_visible(straddling)).is_true()

	var far_away: PackedVector2Array = PackedVector2Array(
		[Vector2(300.0, 0.0), Vector2(320.0, 0.0)]
	)
	assert_bool(field.is_any_point_visible(far_away)).is_false()


func test_field_before_update_reveals_nothing() -> void:
	assert_bool(VisionField.new().is_point_visible(Vector2.ZERO)).is_false()


func test_a_light_that_does_not_dazzle_leaves_the_viewer_clear_sighted() -> void:
	var profile: VisionProfile = _profile()
	profile.light_sensitivity_threshold = 0.45
	profile.dazzled_view_multiplier = 0.2

	# A viewer's own glow: on top of the viewer and above the threshold.
	var glow: LightSource = LightSource.new(Vector2.ZERO, 22.0)
	glow.intensity = 0.55
	glow.dazzles = false
	var lights: Array[LightSource] = [glow]

	var field: VisionField = VisionField.new()
	field.update(Vector2.ZERO, profile, PackedVector2Array(), lights)
	assert_bool(field.is_viewer_dazzled()).is_false()
	assert_float(field.effective_view_distance()).is_equal(profile.view_distance)
	# It still lights what it lights. Only glare ignores it.
	assert_float(field.light_level_at(Vector2.ZERO)).is_greater(0.45)


func test_culling_distant_walls_never_changes_the_answer() -> void:
	# The field drops walls too far away to block any lighting ray, so deciding
	# whether one urn is lit costs rays against a room rather than against a
	# floor. That is only allowed if it is exact, so this asks the same questions
	# of a field holding a whole floor's walls and of one holding only the near
	# wall, and requires the same answers.
	var profile: VisionProfile = _profile(190.0)
	var torch: LightSource = LightSource.new(Vector2(40.0, 0.0), 150.0)
	var lights: Array[LightSource] = [torch]

	var near: PackedVector2Array = _two_rooms_with_doorway()
	var far: PackedVector2Array = near.duplicate()
	# Walls a long way off, which cannot stand between the torch and anything the
	# viewer can see, and so must not change a single verdict.
	for step in 200:
		var x: float = 4000.0 + float(step) * 64.0
		far.append(Vector2(x, -2000.0))
		far.append(Vector2(x, 2000.0))

	var culled: VisionField = VisionField.new()
	culled.update(Vector2.ZERO, profile, far, lights)
	var whole: VisionField = VisionField.new()
	whole.update(Vector2.ZERO, profile, near, lights)

	var disagreements: Array[String] = []
	for y in range(-160, 161, 20):
		for x in range(-160, 241, 20):
			var point: Vector2 = Vector2(float(x), float(y))
			if culled.is_point_visible(point) != whole.is_point_visible(point):
				disagreements.append("%d,%d" % [x, y])
	(
		assert_array(disagreements)
		. override_failure_message(
			"culling changed the verdict at %s" % [disagreements.slice(0, 5)]
		)
		. is_empty()
	)


func test_a_wall_inside_the_lighting_reach_is_still_obeyed() -> void:
	# The other half of the rule above: the cull must not be so keen that it
	# drops the wall the light is actually standing behind. Without this the
	# test above would pass on a field that had stopped looking at walls at all.
	var profile: VisionProfile = _profile(400.0)
	var torch: LightSource = LightSource.new(Vector2(200.0, 0.0), 300.0)
	var lights: Array[LightSource] = [torch]

	var field: VisionField = VisionField.new()
	field.update(Vector2.ZERO, profile, _two_rooms_with_doorway(), lights)
	# Behind the wall from the viewer, and the torch is on the far side of it.
	assert_bool(field.is_point_visible(Vector2(ROOM_WALL_X - 10.0, 90.0))).is_false()


func test_standing_still_keeps_the_polygon_and_a_wall_changed_makes_it_again() -> void:
	# An instance server looks many times a second for players standing still: the polygon stands
	# while nothing it rests on changes, and is made again the moment a wall does (decision 0059).
	var field: VisionField = VisionField.new()
	var profile: VisionProfile = VisionProfile.new()
	var origin: Vector2 = Vector2(100.0, 100.0)
	# A light beyond where the wall will stand, lighting what is there whether or not it is seen.
	var lights: Array[LightSource] = [
		LightSource.new(origin, 300.0), LightSource.new(Vector2(250.0, 100.0), 200.0)
	]
	var open: PackedVector2Array = PackedVector2Array()
	field.update(origin, profile, open, lights, [], 1)
	var before: PackedVector2Array = field.get_polygon()
	field.update(origin, profile, open, lights, [], 1)
	assert_array(Array(field.get_polygon())).is_equal(Array(before))
	assert_bool(field.is_point_visible(Vector2(200.0, 100.0))).is_true()
	# A wall stands up beside the viewer: the same place, other walls, another polygon.
	var walled: PackedVector2Array = PackedVector2Array(
		[Vector2(130.0, 0.0), Vector2(130.0, 200.0)]
	)
	field.update(origin, profile, walled, lights, [], 2)
	# Still lit by the light beyond, and hidden only by the wall between: by the polygon.
	assert_bool(field.is_point_visible(Vector2(200.0, 100.0))).is_false()
	assert_bool(field.is_point_visible(Vector2(110.0, 100.0))).is_true()
