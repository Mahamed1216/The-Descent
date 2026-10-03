extends GdUnitTestSuite
## The stairs down are a well walled on three sides: walked into from the south, down to the
## bottom step, and no further. Walking on past the bottom must not carry a delver up through
## the wall and out onto the floor beyond, which is how it looked before the well had walls.

const DESCENT_SCENE: String = "res://src/scenes/interactables/descent_point.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(77)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func test_the_well_is_walled_on_three_sides_and_open_to_the_south() -> void:
	var area: Rect2 = DescentPoint.footprint(Vector2.ZERO)
	var walls: Array[Rect2] = DescentPoint.well_walls()
	assert_int(walls.size()).is_equal(3)
	var mouth: Vector2 = Vector2(area.get_center().x, area.end.y - 1.0)
	for wall in walls:
		assert_bool(area.encloses(wall)).is_true()
		assert_bool(wall.has_point(mouth)).is_false()


func test_walking_on_past_the_bottom_step_stops_at_the_wall() -> void:
	var stairs: DescentPoint = auto_free(load(DESCENT_SCENE).instantiate())
	_root.add_child(stairs)
	stairs.global_position = Vector2(400.0, 400.0)
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.input_enabled = false
	player.global_position = Vector2(400.0, 440.0)
	await get_tree().physics_frame
	var top: float = DescentPoint.footprint(stairs.global_position).position.y
	for frame in 150:
		player.velocity = Vector2(0.0, -200.0)
		player.move_and_slide()
		await get_tree().physics_frame
	# Down the steps as far as the bottom, and still inside the well.
	assert_float(player.global_position.y).is_less(stairs.global_position.y)
	assert_float(player.global_position.y).is_greater(top)
