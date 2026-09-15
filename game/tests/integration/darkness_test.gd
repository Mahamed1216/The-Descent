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
	profile.view_distance = 240.0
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
	var subject: Dictionary = _add_entity(Vector2(60.0, 0.0))
	await _settle()

	var entity: Node2D = subject["entity"]
	var concealable: Concealable = subject["concealable"]

	# Not merely dark: actually not drawn, so nothing about it is on screen.
	assert_bool(concealable.is_concealed()).is_true()
	assert_bool(entity.visible).is_false()


func test_lighting_an_entity_reveals_it() -> void:
	var subject: Dictionary = _add_entity(Vector2(60.0, 0.0))
	_add_torch(Vector2(60.0, 0.0), 90.0)
	await _settle()

	assert_bool(subject["concealable"].is_concealed()).is_false()
	assert_bool(subject["entity"].visible).is_true()


func test_putting_the_torch_out_hides_the_entity_again() -> void:
	var subject: Dictionary = _add_entity(Vector2(60.0, 0.0))
	var torch: Torch = _add_torch(Vector2(60.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()

	torch.lit = false
	await _settle()

	assert_bool(subject["concealable"].is_concealed()).is_true()
	assert_bool(subject["entity"].visible).is_false()


func test_a_wall_hides_a_lit_entity_behind_it() -> void:
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(30.0, -60.0, 8.0, 120.0))
	_controller.set_blocker(self, wall)

	var subject: Dictionary = _add_entity(Vector2(80.0, 0.0))
	# The entity has its own light, and it must not help the viewer.
	_add_torch(Vector2(80.0, 0.0), 90.0)
	await _settle()

	assert_bool(subject["concealable"].is_concealed()).is_true()
	assert_bool(subject["entity"].visible).is_false()


func test_a_closed_door_hides_a_lit_room_and_opening_reveals_it() -> void:
	# A wall with a gap, and a door filling the gap.
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(30.0, -60.0, 8.0, 44.0))
	wall.append_array(Occlusion.rect_to_segments(Rect2(30.0, 16.0, 8.0, 44.0)))
	_controller.set_blocker(self, wall)

	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.panel = Rect2(-4.0, -16.0, 8.0, 32.0)
	add_child(door)
	door.global_position = Vector2(34.0, 0.0)
	door.closed = true

	var subject: Dictionary = _add_entity(Vector2(80.0, 0.0))
	_add_torch(Vector2(80.0, 0.0), 90.0)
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


func test_an_entity_beyond_the_torch_radius_stays_hidden() -> void:
	var near: Dictionary = _add_entity(Vector2(40.0, 0.0))
	var far: Dictionary = _add_entity(Vector2(200.0, 0.0))
	_add_torch(Vector2.ZERO, 70.0)
	await _settle()

	assert_bool(near["entity"].visible).is_true()
	# In plain line of sight down an open corridor, and still black.
	assert_bool(far["entity"].visible).is_false()


func test_an_unlit_torch_reveals_nothing() -> void:
	var subject: Dictionary = _add_entity(Vector2(40.0, 0.0))
	_add_torch(Vector2(40.0, 0.0), 90.0, false)
	await _settle()

	assert_bool(subject["entity"].visible).is_false()


func test_removing_a_torch_from_the_scene_hides_what_it_lit() -> void:
	var subject: Dictionary = _add_entity(Vector2(40.0, 0.0))
	var torch: Torch = _add_torch(Vector2(40.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()

	# A torch that is destroyed, not merely extinguished.
	torch.get_parent().remove_child(torch)
	await _settle()

	assert_bool(subject["entity"].visible).is_false()


func test_moving_out_of_range_conceals_an_entity_again() -> void:
	var subject: Dictionary = _add_entity(Vector2(40.0, 0.0))
	_add_torch(Vector2(40.0, 0.0), 60.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()

	# The view distance is the hard limit, whatever the light is doing.
	_viewer.global_position = Vector2(-400.0, 0.0)
	await _settle()

	assert_bool(subject["entity"].visible).is_false()


func test_explored_memory_grows_where_the_viewer_has_been() -> void:
	await _settle()
	var first: int = _controller.get_explored_map().get_explored_count()
	assert_int(first).is_greater(0)

	_viewer.global_position = Vector2(300.0, 0.0)
	await _settle()

	assert_int(_controller.get_explored_map().get_explored_count()).is_greater(first)


func test_explored_memory_does_not_reach_through_a_wall() -> void:
	_controller.set_blocker(self, Occlusion.rect_to_segments(Rect2(30.0, -200.0, 8.0, 400.0)))
	await _settle()

	var explored: ExploredMap = _controller.get_explored_map()
	assert_bool(explored.is_explored(Vector2(10.0, 0.0))).is_true()
	assert_bool(explored.is_explored(Vector2(120.0, 0.0))).is_false()


func test_the_field_survives_a_blocker_being_removed() -> void:
	_controller.set_blocker(self, Occlusion.rect_to_segments(Rect2(30.0, -60.0, 8.0, 120.0)))
	var subject: Dictionary = _add_entity(Vector2(80.0, 0.0))
	_add_torch(Vector2(80.0, 0.0), 90.0)
	await _settle()
	assert_bool(subject["entity"].visible).is_false()

	_controller.clear_blocker(self)
	await _settle()
	assert_bool(subject["entity"].visible).is_true()


func test_torch_keeps_its_light_source_in_step_with_its_position() -> void:
	var torch: Torch = _add_torch(Vector2(10.0, 10.0), 50.0)
	await _settle()
	assert_vector(torch.get_light_source().position).is_equal(Vector2(10.0, 10.0))

	torch.global_position = Vector2(90.0, 90.0)
	await _settle()
	assert_vector(torch.get_light_source().position).is_equal(Vector2(90.0, 90.0))


func test_a_concealable_starts_hidden_before_the_first_pass() -> void:
	# An entity must never flash on screen for the frame before visibility is
	# first computed.
	var subject: Dictionary = _add_entity(Vector2(400.0, 400.0))
	assert_bool(subject["entity"].visible).is_false()
