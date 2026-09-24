extends GdUnitTestSuite
## Builds the scene the game actually runs.
##
## Everything else here tests the floor through [FloorBuilder], which is the
## right level for rules but never loads dungeon_floor.tscn. A unique name typed
## wrong, a signal connected to nothing or a screen bound to no equipment would
## pass every one of those and fail the moment anybody pressed play.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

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


func _screen() -> InventoryScreen:
	return _floor.get_node("%InventoryScreen")


func test_the_floor_scene_builds_and_places_the_player() -> void:
	assert_object(_player()).is_not_null()
	assert_bool(_player().get_combatant().is_dead()).is_false()
	(
		assert_int(_floor.get_node("%Geometry").get_child_count())
		. override_failure_message("the floor scene generated nothing to stand on")
		. is_greater(0)
	)


func test_the_pack_is_bound_to_the_players_own_equipment() -> void:
	var screen: InventoryScreen = _screen()
	(
		assert_object(screen)
		. override_failure_message(
			"the floor scene has no inventory screen, so Tab would do nothing in play"
		)
		. is_not_null()
	)

	screen.set_open(true)
	(
		assert_bool(screen.is_open())
		. override_failure_message(
			"the screen refused to open, which means it was never given any equipment"
		)
		. is_true()
	)


func test_opening_the_pack_takes_control_away_and_gives_it_back() -> void:
	# Otherwise sorting a bag is a free reposition, and a player can walk into a
	# room they cannot see while reading their own inventory.
	var player: Player = _player()
	assert_bool(player.input_enabled).is_true()

	_screen().set_open(true)
	assert_bool(player.input_enabled).is_false()

	_screen().set_open(false)
	assert_bool(player.input_enabled).is_true()


func test_the_hud_survives_a_frame() -> void:
	# The hud reaches into the player's body, its stamina and its torch every
	# frame. A null anywhere in that chain only shows up when it is drawn.
	await get_tree().process_frame
	var hud: RunHud = _floor.get_node("%RunHud")
	assert_object(hud).is_not_null()
	assert_bool(hud.visible).is_true()


func test_the_player_is_not_told_what_they_are_meant_to_find_out() -> void:
	# The design bible: no perfect map exists, and players do not automatically
	# know extraction positions, the next room, enemies or traps. The readout that
	# used to be on screen said all four at once, so it is a debug view now and it
	# starts switched off.
	await get_tree().process_frame
	var readout: PixelLabel = _floor.get_node("%Readout")
	(
		assert_bool(readout.visible)
		. override_failure_message("the floor is handing the player the answers")
		. is_false()
	)


func test_the_readout_still_works_for_whoever_is_building_the_floor() -> void:
	# Switched on, it still reaches into the plan, the player and the visibility
	# map, which is the chain that used to be exercised every frame.
	var readout: PixelLabel = _floor.get_node("%Readout")
	readout.visible = true
	await get_tree().process_frame
	assert_str(readout.text).contains("seed")


func test_the_player_descends_carrying_a_lit_torch() -> void:
	# The vertical slice requires carrying a torch, and the actual game had none:
	# the carried torch only ever existed in the Phase 2 sandbox, so a run was an
	# eleven pixel bubble in total darkness and F and G were bound to nothing.
	var player: Player = _player()
	var torch: Torch = player.get_torch()

	(
		assert_object(torch)
		. override_failure_message("the player entered a floor with no light at all")
		. is_not_null()
	)
	assert_bool(torch.lit).is_true()
	assert_bool(player.is_carrying_torch()).is_true()


func test_the_torch_can_be_put_out_and_relit() -> void:
	# The design bible's tradeoff: a torch shows you the room and shows the room
	# where you are, so killing it has to be available at any moment.
	var player: Player = _player()

	player.toggle_torch()
	assert_bool(player.get_torch().lit).is_false()

	player.toggle_torch()
	assert_bool(player.get_torch().lit).is_true()


func test_a_dropped_torch_stays_where_it_was_left() -> void:
	var player: Player = _player()
	var torch: Torch = player.get_torch()
	var here: Vector2 = torch.global_position

	player.drop_or_take_torch()
	assert_bool(player.is_carrying_torch()).is_false()

	player.global_position += Vector2(160.0, 0.0)
	await get_tree().process_frame

	(
		assert_vector(torch.global_position)
		. override_failure_message("a placed torch followed the player who walked away from it")
		. is_equal_approx(here, Vector2(0.5, 0.5))
	)
	assert_bool(torch.lit).is_true()

	player.drop_or_take_torch()
	assert_bool(player.is_carrying_torch()).is_true()


func test_putting_the_torch_out_leaves_every_other_fire_burning() -> void:
	# What this is here for: "turning the torch on or off affects the main light
	# in the room and not the torch in hand". The wiring was right - the toggle
	# only ever reaches the carried torch - so this proves it and keeps it
	# proved, and the rest of the fix was that a torch lit almost as much as a
	# brazier and so read as the room's light.
	var player: Player = _player()
	var carried: Torch = player.get_torch()

	var others: Array[Torch] = []
	for node in get_tree().get_nodes_in_group("torch"):
		var torch: Torch = node as Torch
		if torch != null and torch != carried and torch.lit:
			others.append(torch)
	if others.is_empty():
		return  # This seed lit no room, so there is nothing to leave alone.

	player.toggle_torch()

	assert_bool(carried.lit).is_false()
	for torch in others:
		(
			assert_bool(torch.lit)
			. override_failure_message("putting the carried torch out also killed %s" % torch.name)
			. is_true()
		)


func test_a_carried_torch_lights_far_less_than_a_brazier() -> void:
	# The half of that report which was real. At 296 against a brazier's 328 a
	# hand torch lit within a tenth of what a whole brazier did, so putting it
	# out changed the room rather than the circle around the player.
	var config: FloorConfig = load("res://src/resources/dungeon/forgotten_catacombs.tres")
	var carried: float = _player().get_torch().radius

	(
		assert_float(carried)
		. override_failure_message("a carried torch reaches as far as a brazier")
		. is_less(config.light_radius * 0.8)
	)
	assert_float(carried).is_greater(0.0)


func test_the_carried_torch_shows_a_flame_only_while_it_burns() -> void:
	# The other half: the carried light was the one light in the game with
	# nothing to look at, so putting it out altered the room and nothing on the
	# character.
	var player: Player = _player()
	var carried: Torch = player.get_torch()

	assert_array(carried.drawn_fixtures()).is_not_empty()

	player.toggle_torch()
	(
		assert_array(carried.drawn_fixtures())
		. override_failure_message("a dead torch is still showing a flame")
		. is_empty()
	)

	player.toggle_torch()
	assert_array(carried.drawn_fixtures()).is_not_empty()


func test_a_carried_torch_shows_no_bracket_to_hang_from() -> void:
	# A flame, and only a flame. A sconce drawn in mid air beside the player
	# would be worse than nothing there at all.
	var drawn: Array[StringName] = _player().get_torch().drawn_fixtures()
	for kind in drawn:
		(
			assert_bool(FixturePainter.flame_of(kind) == &"")
			. override_failure_message("%s is something that holds a fire, not a fire" % kind)
			. is_true()
		)
