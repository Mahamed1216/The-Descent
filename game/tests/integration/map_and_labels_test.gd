extends GdUnitTestSuite
## The map on M, the names over loot, and the torch in the hand, in the scene the
## game runs.
##
## The rules underneath are proved in the unit tests. These prove the floor wires
## them up so that the darkness rule still holds on screen: the map holds only what
## was seen, and a name is only written over an item that is itself being shown.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const GROUND_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const CORD: String = "res://src/resources/items/armour/pallbearers_cord.tres"

var _floor: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(606)
	_floor = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame


func after_test() -> void:
	RunState.reset()


func _player() -> Player:
	return _floor.get_node("%Player")


func _map() -> MapScreen:
	return _floor.get_node("%Map")


func _plan() -> FloorPlan:
	return _floor.get("_plan")


func _drop(at: Vector2) -> GroundItem:
	var item: ItemInstance = ItemInstance.new(load(CORD))
	var ground: GroundItem = load(GROUND_SCENE).instantiate()
	ground.setup(item)
	_floor.get_node("%Geometry").add_child(ground)
	ground.global_position = at
	return ground


# --- The map --------------------------------------------------------------------


func test_the_map_is_bound_to_m_and_starts_closed() -> void:
	assert_bool(InputMap.has_action("map")).is_true()
	assert_bool(_map().is_open()).is_false()

	var press: InputEventAction = InputEventAction.new()
	press.action = "map"
	press.pressed = true
	get_viewport().push_input(press)
	await get_tree().process_frame
	assert_bool(_map().is_open()).is_true()


func test_the_map_holds_only_what_the_player_has_seen() -> void:
	var explored: ExploredMap = _floor.get_node("%Visibility").get_explored_map()
	var known: Dictionary = _map().known_tiles()
	assert_bool(known.is_empty()).is_false()

	var floor_map: FloorMap = FloorBuilder.map_of(_plan(), load(_floor.CONFIG_PATH))
	for tile: Vector2i in known.keys():
		if known[tile] == FloorMap.Kind.WALL:
			continue
		var centre: Vector2 = (Vector2(tile) + Vector2(0.5, 0.5)) * float(floor_map.get_tile_size())
		(
			assert_bool(explored.is_explored(centre))
			. override_failure_message("the map shows ground at %s nobody saw" % tile)
			. is_true()
		)


func test_the_way_out_is_not_on_the_map_before_it_has_been_seen() -> void:
	# The bible: players do not automatically know where extraction is.
	for landmark in _map().shown_landmarks():
		assert_str(String(landmark.kind)).is_not_equal("exit")

	var exit_tile: Vector2i = Vector2i(_plan().extraction_position / 32.0)
	assert_bool(_map().known_tiles().has(exit_tile)).is_false()


# --- Names over loot ------------------------------------------------------------


func test_an_item_the_player_can_see_has_its_name_written_over_it() -> void:
	var ground: GroundItem = _drop(_player().global_position + Vector2(40.0, 0.0))
	await get_tree().process_frame
	await get_tree().process_frame

	var labels: FloorLabels = _floor.get_node("%FloorLabels")
	assert_array(labels.visible_items()).contains([ground])
	assert_str(ground.get_label()).is_equal("Pallbearer's Cord")


func test_an_item_in_the_dark_gets_no_name() -> void:
	# A name over an unlit room would say what is in it as surely as a lamp.
	var ground: GroundItem = _drop(_player().global_position + Vector2(5000.0, 5000.0))
	await get_tree().process_frame
	await get_tree().process_frame

	var labels: FloorLabels = _floor.get_node("%FloorLabels")
	assert_bool(ground.is_visible_in_tree()).is_false()
	assert_array(labels.visible_items()).not_contains([ground])


# --- The torch in the hand ------------------------------------------------------


func test_the_torch_is_drawn_as_a_torch_small_enough_to_hold() -> void:
	var torch: Torch = _player().get_torch()
	assert_str(String(torch.carried_icon)).is_equal("pitch_torch")
	var held: Rect2 = torch.carried_rect()
	assert_float(held.size.x).is_less_equal(Torch.CARRIED_BOX.x)
	assert_float(held.size.y).is_less_equal(Torch.CARRIED_BOX.y)
	assert_float(torch.carried_flame_rect().size.y).is_less(28.0)


## Lets the player settle into [param facing] and draws a frame, so the hand the
## sprite shows has been found and the torch put in it.
func _face(facing: Facing.Direction) -> void:
	_player().facing = facing
	await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().process_frame


func test_the_torch_is_held_in_the_hand_the_sprite_shows() -> void:
	# It used to stand at one fixed point beside the body, which is next to the
	# hand on average and in it never: the arms swing as the delver walks.
	var player: Player = _player()
	var torch: Torch = player.get_torch()
	await _face(Facing.Direction.SOUTH)

	var hand: HandFinder.Hand = CharacterArt.light_hand(&"player", &"idle", &"south", 0)
	var hand_one: HandFinder.Hand = CharacterArt.light_hand(&"player", &"idle", &"south", 1)
	assert_object(hand).is_not_null()
	# Facing the viewer, the character's left hand is on the right of the screen.
	assert_float(torch.hand.x).is_greater(0.0)
	var sprite: AnimatedSprite2D = player.get_node("Visual/Sheet")
	# Where the frame is drawn from: a detailed sheet is drawn scaled down to the pixel
	# sheet's size, which is what the hands are found in.
	var corner: Vector2 = sprite.offset * sprite.scale - torch.position
	var grips: Array[Vector2] = [corner + hand.grip.round(), corner + hand_one.grip.round()]
	assert_array(grips).contains([torch.hand])
	# And the fingers are drawn back over the handle.
	assert_bool(torch.has_fist()).is_true()


func test_the_torch_turns_with_the_player_and_its_light_stays_put() -> void:
	var player: Player = _player()
	var torch: Torch = player.get_torch()

	await _face(Facing.Direction.EAST)
	var east: Vector2 = torch.hand
	assert_bool(player.is_torch_behind()).is_false()

	await _face(Facing.Direction.WEST)
	# West is east mirrored, and so is the hand holding the light.
	assert_float(torch.hand.x).is_equal_approx(-east.x, 1.0)
	assert_float(torch.hand.y).is_equal_approx(east.y, 0.5)

	await _face(Facing.Direction.NORTH)
	assert_bool(player.is_torch_behind()).is_true()
	assert_bool(torch.has_fist()).is_false()

	# Only the drawing moves: what the light reveals does not depend on the hand.
	assert_vector(torch.position).is_equal(Player.TORCH_OFFSET)


func test_a_torch_set_down_stands_on_the_floor() -> void:
	var player: Player = _player()
	var torch: Torch = player.get_torch()
	player.drop_or_take_torch()
	# Its butt on the stone the player stood on, with nobody's fingers round it.
	assert_float(torch.carried_rect().end.y).is_equal(-Player.TORCH_OFFSET.y)
	assert_bool(torch.has_fist()).is_false()
	player.drop_or_take_torch()
	assert_float(torch.carried_rect().end.y).is_less(-Player.TORCH_OFFSET.y)
