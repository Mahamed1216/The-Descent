extends GdUnitTestSuite
## Map memory at the scene level: what the delver remembers is what they saw.
##
## Split from the darkness suite, whose rules these depend on. The map on M is
## drawn from this memory and from nothing else, so a cell remembered here that
## was never lit is a room's walls on the map of a player who never saw them.

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"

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


func _add_torch(position: Vector2, radius: float) -> Torch:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	add_child(torch)
	torch.global_position = position
	torch.radius = radius
	return torch


func test_explored_memory_grows_where_the_viewer_has_been() -> void:
	# Memory is what was seen, so the viewer carries a light, as a player does.
	var torch: Torch = _add_torch(Vector2.ZERO, 160.0)
	await _settle()
	var first: int = _controller.get_explored_map().get_explored_count()
	assert_int(first).is_greater(0)

	_viewer.global_position = Vector2(600.0, 0.0)
	torch.global_position = Vector2(600.0, 0.0)
	await _settle()

	assert_int(_controller.get_explored_map().get_explored_count()).is_greater(first)


func test_explored_memory_does_not_reach_through_a_wall() -> void:
	_controller.set_blocker(self, Occlusion.rect_to_segments(Rect2(60.0, -400.0, 16.0, 800.0)))
	# Lit on both sides, so the wall is the only thing that can stop the memory.
	_add_torch(Vector2.ZERO, 200.0)
	_add_torch(Vector2(240.0, 0.0), 200.0)
	await _settle()

	var explored: ExploredMap = _controller.get_explored_map()
	assert_bool(explored.is_explored(Vector2(20.0, 0.0))).is_true()
	assert_bool(explored.is_explored(Vector2(240.0, 0.0))).is_false()


func test_a_dark_room_in_plain_sight_is_not_remembered() -> void:
	# The rule the map is drawn by. Ground across an open doorway is in line of
	# sight and shows nothing while no light reaches it, and remembering it would
	# put the walls of a room the player never saw on their map.
	_add_torch(Vector2.ZERO, 120.0)
	await _settle()

	var explored: ExploredMap = _controller.get_explored_map()
	assert_bool(_controller.get_field().has_line_of_sight_to(Vector2(360.0, 0.0))).is_true()
	assert_bool(explored.is_explored(Vector2(40.0, 0.0))).is_true()
	(
		assert_bool(explored.is_explored(Vector2(360.0, 0.0)))
		. override_failure_message("ground nobody could see was remembered")
		. is_false()
	)


func test_lighting_a_room_later_puts_it_in_memory() -> void:
	_add_torch(Vector2.ZERO, 120.0)
	await _settle()
	assert_bool(_controller.get_explored_map().is_explored(Vector2(360.0, 0.0))).is_false()

	_add_torch(Vector2(360.0, 0.0), 120.0)
	await _settle()
	assert_bool(_controller.get_explored_map().is_explored(Vector2(360.0, 0.0))).is_true()
