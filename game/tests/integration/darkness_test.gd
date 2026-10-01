extends GdUnitTestSuite
## Verifies darkness at the scene level.
##
## The unit tests prove the geometry is right. These prove the wiring is right:
## that an entity the player cannot see is actually a hidden node, not a dark
## sprite sitting in the scene with its position intact.

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"

var _controller: VisibilityController
var _viewer: Node2D


func before_test() -> void:
	_controller = auto_free(VisibilityController.new())
	var profile: VisionProfile = VisionProfile.new()
	profile.view_distance = 480.0
	profile.dark_vision_radius = 0.0
	profile.personal_glow_radius = 0.0
	_controller.vision_profile = profile
	_controller.track_explored = true
	add_child(_controller)

	_viewer = auto_free(Node2D.new())
	add_child(_viewer)
	_viewer.global_position = Vector2.ZERO
	_controller.set_viewer(_viewer)


## Lets the controller run its per frame pass.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _add_torch(position: Vector2, radius: float, lit: bool = true) -> Torch:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	add_child(torch)
	torch.global_position = position
	torch.radius = radius
	torch.lit = lit
	return torch


## An entity with a [Concealable], as an enemy or a loot pile would be.
func _add_entity(position: Vector2) -> Dictionary:
	var entity: Node2D = auto_free(Node2D.new())
	add_child(entity)
	entity.global_position = position

	var concealable: Concealable = Concealable.new()
	concealable.sample_radius = 4.0
	concealable.sample_ring_points = 4
	entity.add_child(concealable)

	return {"entity": entity, "concealable": concealable}


func test_entity_in_darkness_is_a_hidden_node() -> void:
	var subject: Dictionary = _add_entity(Vector2(120.0, 0.0))
	await _settle()

	var entity: Node2D = subject["entity"]
	var concealable: Concealable = subject["concealable"]

	# Not merely dark: actually not drawn, so nothing about it is on screen.
	assert_bool(concealable.is_concealed()).is_true()
	assert_bool(entity.visible).is_false()


func test_lighting_an_entity_reveals_it() -> void:
	var subject: Dictionary = _add_entity(Vector2(120.0, 0.0))
	_add_torch(Vector2(120.0, 0.0), 90.0)
	await _settle()

	assert_bool(subject["concealable"].is_concealed()).is_false()
	assert_bool(subject["entity"].visible).is_true()


func test_putting_the_torch_out_hides_the_entity_again() -> void:
	var subject: Dictionary = _add_entity(Vector2(120.0, 0.0))
	var torch: Torch = _add_torch(Vector2(120.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()

	torch.lit = false
	await _settle()

	assert_bool(subject["concealable"].is_concealed()).is_true()
	assert_bool(subject["entity"].visible).is_false()


func test_a_wall_hides_a_lit_entity_behind_it() -> void:
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(60.0, -120.0, 16.0, 240.0))
	_controller.set_blocker(self, wall)

	var subject: Dictionary = _add_entity(Vector2(160.0, 0.0))
	# The entity has its own light, and it must not help the viewer.
	_add_torch(Vector2(160.0, 0.0), 90.0)
	await _settle()

	assert_bool(subject["concealable"].is_concealed()).is_true()
	assert_bool(subject["entity"].visible).is_false()


func test_a_closed_door_hides_a_lit_room_and_opening_reveals_it() -> void:
	# A wall with a gap, and a door filling the gap.
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(60.0, -120.0, 16.0, 88.0))
	wall.append_array(Occlusion.rect_to_segments(Rect2(60.0, 32.0, 16.0, 88.0)))
	_controller.set_blocker(self, wall)

	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.panel = Rect2(-8.0, -32.0, 16.0, 64.0)
	add_child(door)
	door.global_position = Vector2(68.0, 0.0)
	door.closed = true

	var subject: Dictionary = _add_entity(Vector2(160.0, 0.0))
	_add_torch(Vector2(160.0, 0.0), 90.0)
	await _settle()

	(
		assert_bool(subject["entity"].visible)
		. override_failure_message("a closed door must hide the lit room behind it")
		. is_false()
	)

	door.closed = false
	await _settle()

	(
		assert_bool(subject["entity"].visible)
		. override_failure_message("opening the door must reveal the lit room")
		. is_true()
	)


func test_a_door_opened_standing_still_shows_the_room_though_a_creature_asked_first() -> void:
	# Creatures ask for the walls and lights every tick. Asking used to clear the flag
	# that tells the field to sweep again, so a door opened by a player who did not then
	# move showed nothing through it. Found by the 3D view's own capture.
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(60.0, -120.0, 16.0, 88.0))
	wall.append_array(Occlusion.rect_to_segments(Rect2(60.0, 32.0, 16.0, 88.0)))
	_controller.set_blocker(self, wall)
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.panel = Rect2(-8.0, -32.0, 16.0, 64.0)
	add_child(door)
	door.global_position = Vector2(68.0, 0.0)
	door.closed = true
	var subject: Dictionary = _add_entity(Vector2(160.0, 0.0))
	_add_torch(Vector2(160.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_false()

	door.closed = false
	_controller.get_segments()
	_controller.get_lights()
	await _settle()

	(
		assert_bool(subject["entity"].visible)
		. override_failure_message("a door opened by a viewer standing still must show the room")
		. is_true()
	)
	assert_bool(_controller.get_field().has_line_of_sight_to(Vector2(160.0, 0.0))).is_true()


func test_an_entity_beyond_the_torch_radius_stays_hidden() -> void:
	var near: Dictionary = _add_entity(Vector2(80.0, 0.0))
	var far: Dictionary = _add_entity(Vector2(400.0, 0.0))
	_add_torch(Vector2.ZERO, 140.0)
	await _settle()

	assert_bool(near["entity"].visible).is_true()
	# In plain line of sight down an open corridor, and still black.
	assert_bool(far["entity"].visible).is_false()


func test_an_unlit_torch_reveals_nothing() -> void:
	var subject: Dictionary = _add_entity(Vector2(80.0, 0.0))
	_add_torch(Vector2(80.0, 0.0), 90.0, false)
	await _settle()

	assert_bool(subject["entity"].visible).is_false()


func test_removing_a_torch_from_the_scene_hides_what_it_lit() -> void:
	var subject: Dictionary = _add_entity(Vector2(80.0, 0.0))
	var torch: Torch = _add_torch(Vector2(80.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()

	# A torch that is destroyed, not merely extinguished.
	torch.get_parent().remove_child(torch)
	await _settle()

	assert_bool(subject["entity"].visible).is_false()


func test_moving_out_of_range_conceals_an_entity_again() -> void:
	var subject: Dictionary = _add_entity(Vector2(80.0, 0.0))
	_add_torch(Vector2(80.0, 0.0), 60.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()

	# The view distance is the hard limit, whatever the light is doing.
	_viewer.global_position = Vector2(-800.0, 0.0)
	await _settle()

	assert_bool(subject["entity"].visible).is_false()


func test_the_field_survives_a_blocker_being_removed() -> void:
	_controller.set_blocker(self, Occlusion.rect_to_segments(Rect2(60.0, -120.0, 16.0, 240.0)))
	var subject: Dictionary = _add_entity(Vector2(160.0, 0.0))
	_add_torch(Vector2(160.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_false()

	_controller.clear_blocker(self)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()


func test_walls_still_hide_after_one_is_freed_without_clearing_itself() -> void:
	# Wall bodies never clear their blockers. One freed while the floor lives on must be
	# let go of, not stop the rebuild halfway and take every wall after it out of sight.
	var gone: Node = Node.new()
	_controller.set_blocker(gone, Occlusion.rect_to_segments(Rect2(-200.0, -120.0, 16.0, 240.0)))
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(60.0, -120.0, 16.0, 240.0))
	_controller.set_blocker(self, wall)
	var subject: Dictionary = _add_entity(Vector2(160.0, 0.0))
	_add_torch(Vector2(160.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_false()

	gone.free()
	# Anything that changes the walls rebuilds them, the freed owner and all.
	_controller.set_blocker(self, wall)
	await _settle()
	(
		assert_bool(subject["entity"].visible)
		. override_failure_message("the wall behind a freed one stopped hiding")
		. is_false()
	)
	assert_int(_controller.get_segments().size()).is_equal(wall.size())


func test_torch_keeps_its_light_source_in_step_with_its_position() -> void:
	var torch: Torch = _add_torch(Vector2(20.0, 20.0), 50.0)
	await _settle()
	assert_vector(torch.get_light_source().position).is_equal(Vector2(20.0, 20.0))

	torch.global_position = Vector2(180.0, 180.0)
	await _settle()
	assert_vector(torch.get_light_source().position).is_equal(Vector2(180.0, 180.0))


func test_a_concealable_starts_hidden_before_the_first_pass() -> void:
	# An entity must never flash on screen for the frame before visibility is
	# first computed.
	var subject: Dictionary = _add_entity(Vector2(800.0, 800.0))
	assert_bool(subject["entity"].visible).is_false()


# --- Walls are drawn, and nothing more ---------------------------------------


func test_a_wall_in_sight_is_drawn_but_nothing_inside_it_counts_as_seen() -> void:
	var wall: Rect2 = Rect2(80.0, -120.0, 64.0, 240.0)
	var host: Node2D = auto_free(Node2D.new())
	add_child(host)
	WallGeometry.build(host, [wall], _controller)
	await _settle()

	var field: VisionField = _controller.get_field()
	var inside_wall: Vector2 = Vector2(112.0, 0.0)
	# Drawn: the screen mask leaves the wall's depth uncovered.
	assert_bool(VisibilityPolygon.contains(field.get_display_polygon(), inside_wall)).is_true()
	# Not seen: concealment still stops at the surface.
	assert_bool(field.has_line_of_sight_to(inside_wall)).is_false()
	# And the room behind stays covered on screen.
	(
		assert_bool(VisibilityPolygon.contains(field.get_display_polygon(), Vector2(180.0, 0.0)))
		. is_false()
	)


func test_a_shut_door_draws_only_the_half_facing_the_viewer() -> void:
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.panel = RoomGeometry.door_panel(RoomSide.Side.EAST, 16, 32)
	door.side = RoomSide.Side.EAST
	add_child(door)
	door.global_position = Vector2(120.0, 0.0)
	door.closed = true
	await _settle()

	var display: PackedVector2Array = _controller.get_field().get_display_polygon()
	assert_bool(VisibilityPolygon.contains(display, Vector2(104.0, 0.0))).is_true()
	(
		assert_bool(VisibilityPolygon.contains(display, Vector2(136.0, 0.0)))
		. override_failure_message("the far half of a shut door belongs to the next room")
		. is_false()
	)


func test_a_door_casts_light_from_two_halves() -> void:
	# One occluder per half, so light from the far room cannot light the near face.
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.panel = RoomGeometry.door_panel(RoomSide.Side.NORTH, 16, 32)
	door.side = RoomSide.Side.NORTH
	add_child(door)

	var occluders: Array[LightOccluder2D] = []
	for child in door.get_children():
		if child is LightOccluder2D:
			occluders.append(child)
	assert_int(occluders.size()).is_equal(2)

	door.closed = false
	for occluder in occluders:
		assert_bool(occluder.visible).is_false()


func test_wall_occluders_let_light_fall_on_the_wall_itself() -> void:
	# Culling off shades every pixel inside the occluder, which renders a wall
	# painted inside its own rectangle black beside a burning torch.
	var occluder: LightOccluder2D = auto_free(WallGeometry.make_light_occluder(Rect2(0, 0, 64, 64)))
	assert_int(occluder.occluder.cull_mode).is_equal(OccluderPolygon2D.CULL_COUNTER_CLOCKWISE)
