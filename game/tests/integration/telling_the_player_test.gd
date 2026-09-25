extends GdUnitTestSuite
## What the game says to the player: the prompt for the interact key, the message
## line, and a locked door that answers instead of ignoring the key.
##
## Playtesting found every one of these missing at once. Bodies could be searched
## and nothing said so, a locked door did nothing at all when tried, and a full bag
## wrote "Bag full" into a prompt nobody could see.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(606)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _door(locked: bool = false, key: StringName = &"catacomb_key") -> Door:
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.locked = locked
	door.key_id = key
	_root.add_child(door)
	return door


func _player() -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	return player


func _told(player: Player) -> Array[String]:
	var lines: Array[String] = []
	player.told.connect(func(text: String) -> void: lines.append(text))
	return lines


# --- Doors ----------------------------------------------------------------------


func test_a_door_offers_what_pressing_the_key_would_do() -> void:
	var door: Door = _door()
	assert_str(door.get_prompt(null)).is_equal("Open")
	door.closed = false
	assert_str(door.get_prompt(null)).is_equal("Close")


func test_a_locked_door_says_it_is_locked_until_its_key_is_carried() -> void:
	var door: Door = _door(true)
	assert_str(door.get_prompt(null)).is_equal("Locked")

	RunState.grant_key(&"catacomb_key")
	assert_str(door.get_prompt(null)).is_equal("Unlock")


func test_trying_a_locked_door_tells_the_player_it_needs_a_key() -> void:
	var door: Door = _door(true)
	var player: Player = _player()
	var told: Array[String] = _told(player)

	door.interact(player)

	assert_bool(door.closed).is_true()
	assert_array(told).contains_exactly(["Locked. It needs a key."])


func test_a_lock_no_key_opens_does_not_send_anyone_looking_for_one() -> void:
	var door: Door = _door(true, &"")
	var player: Player = _player()
	var told: Array[String] = _told(player)

	door.interact(player)
	assert_array(told).contains_exactly(["Locked. No key opens it."])


func test_a_door_with_its_key_carried_opens_without_complaint() -> void:
	var door: Door = _door(true)
	var player: Player = _player()
	var told: Array[String] = _told(player)
	RunState.grant_key(&"catacomb_key")

	door.interact(player)
	assert_bool(door.closed).is_false()
	assert_array(told).is_empty()


func test_a_door_in_a_north_wall_can_be_reached_from_either_side() -> void:
	# Reach was measured to the middle of the door. A door is two walls deep, and
	# from the south its own leaf held a body further off than a hand could reach,
	# so doors in north and south walls only ever opened from one side.
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.side = RoomSide.Side.NORTH
	door.panel = RoomGeometry.door_panel(RoomSide.Side.NORTH, 64, 128)
	_root.add_child(door)
	door.global_position = Vector2(400.0, 400.0)
	var player: Player = _player()

	player.global_position = door.global_position + Vector2(0.0, 100.0)
	player.facing = Facing.Direction.NORTH
	for _frame in 4:
		await get_tree().physics_frame
	assert_object(player.get_interaction_target()).is_same(door)

	player.global_position = door.global_position + Vector2(0.0, -68.0)
	player.facing = Facing.Direction.SOUTH
	for _frame in 4:
		await get_tree().physics_frame
	assert_object(player.get_interaction_target()).is_same(door)


# --- The floor ------------------------------------------------------------------


func _floor() -> Node2D:
	var built: Node2D = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(built)
	await get_tree().process_frame
	await get_tree().process_frame
	return built


## Stands [param player] just inside the room in front of [param door], facing it.
func _face(player: Player, door: Door) -> void:
	var into: Vector2 = Vector2.RIGHT
	var facing: Facing.Direction = Facing.Direction.EAST
	match door.side:
		RoomSide.Side.NORTH:
			into = Vector2.UP
			facing = Facing.Direction.NORTH
		RoomSide.Side.SOUTH:
			into = Vector2.DOWN
			facing = Facing.Direction.SOUTH
		RoomSide.Side.WEST:
			into = Vector2.LEFT
			facing = Facing.Direction.WEST
	player.global_position = door.global_position - into * 76.0
	player.facing = facing


func test_the_prompt_on_screen_is_what_the_target_offers() -> void:
	var built: Node2D = await _floor()
	var player: Player = built.get_node("%Player")
	var hud: RunHud = built.get_node("%RunHud")
	var door: Door = built.get("_built").doors[0]
	_face(player, door)

	for _frame in 10:
		await get_tree().physics_frame
		if player.get_interaction_target() == door:
			break
	# The floor copies the target into the prompt as it processes, which is after
	# the physics step that picked it.
	await get_tree().process_frame
	await get_tree().process_frame

	assert_object(player.get_interaction_target()).is_same(door)
	assert_str(hud.get_prompt()).is_equal(door.get_prompt(player))


func test_nothing_in_reach_means_no_prompt() -> void:
	var built: Node2D = await _floor()
	var player: Player = built.get_node("%Player")
	player.global_position = Vector2(-50000.0, -50000.0)
	for _frame in 3:
		await get_tree().physics_frame
	await get_tree().process_frame
	assert_str(built.get_node("%RunHud").get_prompt()).is_empty()


func test_what_the_world_tells_the_player_reaches_the_screen() -> void:
	var built: Node2D = await _floor()
	var player: Player = built.get_node("%Player")
	player.tell("Locked. It needs a key.")
	assert_array(built.get_node("%RunHud").get_messages()).contains(["Locked. It needs a key."])


func test_the_prompt_names_the_key_it_is_for() -> void:
	# From the input map, so a rebinding cannot leave the screen naming a key
	# that no longer does anything.
	assert_str(RunHud.key_label(&"interact")).is_equal("E")
	assert_str(RunHud.key_label(&"no_such_action")).is_empty()
