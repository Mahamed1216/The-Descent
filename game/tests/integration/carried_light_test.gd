extends GdUnitTestSuite
## Proves the light a player carries comes from what they are wearing.
##
## The design bible: "A carried torch occupies a hand unless attached equipment
## permits otherwise." The lantern is that equipment, and the only thing it buys
## is the hand back. It is dimmer, heavier and cannot be put down, so a test that
## only checked it lights up would miss the entire point of it.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const TORCH: StringName = &"pitch_torch"
const LANTERN: StringName = &"bone_lantern"
const BUCKLER: StringName = &"bone_buckler"

var _floor: Node2D


func before_test() -> void:
	SceneRouter.enabled = false
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()
	RunState.start_run(1717)


func after_test() -> void:
	SceneRouter.enabled = true
	RunState.reset()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _item(id: StringName) -> ItemInstance:
	return ItemInstance.new(Profile.get_catalogue().find_definition(id))


func _definition(id: StringName) -> ItemDefinition:
	return Profile.get_catalogue().find_definition(id)


func _enter_floor() -> Player:
	_floor = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame
	return _floor.get_node("%Player")


# --- What the loadout decides --------------------------------------------------


func test_a_torch_occupies_a_hand_and_a_lantern_does_not() -> void:
	var loadout: Loadout = Loadout.new()

	loadout.equip(ItemSlot.Slot.OFFHAND, _item(TORCH))
	(
		assert_bool(loadout.has_free_hand())
		. override_failure_message(
			"a torch in the offhand left the hand free, so the upgrade buys nothing"
		)
		. is_false()
	)

	loadout.unequip(ItemSlot.Slot.OFFHAND)
	loadout.equip(ItemSlot.Slot.LIGHT, _item(LANTERN))

	(
		assert_bool(loadout.has_free_hand())
		. override_failure_message("a lantern strapped to the body still cost a hand")
		. is_true()
	)
	assert_object(loadout.get_light()).is_not_null()


func test_a_lantern_and_a_torch_together_burn_the_lantern() -> void:
	# Asking a player to unequip the torch they already own before the thing they
	# paid for takes effect would make the upgrade feel like a downgrade.
	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.OFFHAND, _item(TORCH))
	loadout.equip(ItemSlot.Slot.LIGHT, _item(LANTERN))

	assert_str(String(loadout.get_light().id)).is_equal(String(LANTERN))


func test_the_freed_hand_can_hold_something_else() -> void:
	# The whole reason to buy one. Nothing is authored for the offhand yet except
	# the torch itself, so the shield is built here: the point being proved is
	# that the slot is genuinely free and still accepts something, not that any
	# particular item exists to put in it.
	var shield: ItemDefinition = ItemDefinition.new()
	shield.id = &"test_shield"
	shield.display_name = "Test Shield"
	shield.slot = ItemSlot.Slot.OFFHAND
	shield.grid_size = Vector2i(2, 2)
	shield.weight = 4.0

	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.LIGHT, _item(LANTERN))

	var carried: ItemInstance = ItemInstance.new(shield)
	(
		assert_object(loadout.equip(ItemSlot.Slot.OFFHAND, carried))
		. override_failure_message("the hand the lantern freed would not take anything")
		. is_null()
	)
	assert_object(loadout.get_item(ItemSlot.Slot.OFFHAND)).is_same(carried)
	(
		assert_str(String(loadout.get_light().id))
		. override_failure_message("filling the freed hand put the lantern out")
		. is_equal(String(LANTERN))
	)


func test_carrying_nothing_that_burns_is_darkness_rather_than_an_error() -> void:
	assert_object(Loadout.new().get_light()).is_null()


# --- What the item itself declares ---------------------------------------------


func test_only_a_torch_can_be_left_burning_on_the_floor() -> void:
	# A torch lights a room you mean to come back through. A lantern is strapped
	# on, and never being able to leave it is the price of never holding it.
	assert_bool((_definition(TORCH) as LightItem).can_be_placed).is_true()
	assert_bool((_definition(LANTERN) as LightItem).can_be_placed).is_false()


func test_the_lantern_is_not_simply_a_better_torch() -> void:
	# It buys a hand, not more light. A brighter lantern would make the torch
	# pointless and the upgrade automatic.
	var torch: LightItem = _definition(TORCH)
	var lantern: LightItem = _definition(LANTERN)

	(
		assert_float(lantern.light_radius)
		. override_failure_message("the lantern outshines the torch, so there is no decision left")
		. is_less(torch.light_radius)
	)
	assert_float(lantern.weight).is_greater(torch.weight)


func test_a_light_in_the_wrong_slot_is_reported() -> void:
	var misplaced: LightItem = LightItem.new()
	misplaced.id = &"chest_candle"
	misplaced.slot = ItemSlot.Slot.CHEST
	misplaced.grid_size = Vector2i.ONE

	assert_str("\n".join(misplaced.describe_problems())).contains("hand or in the light slot")


func test_a_body_worn_light_that_claims_it_can_be_put_down_is_reported() -> void:
	var contradiction: LightItem = LightItem.new()
	contradiction.id = &"loose_lantern"
	contradiction.slot = ItemSlot.Slot.LIGHT
	contradiction.grid_size = Vector2i.ONE
	contradiction.can_be_placed = true

	assert_str("\n".join(contradiction.describe_problems())).contains("cannot be put down")


# --- Through to the light in the world -----------------------------------------


func test_a_run_begins_carrying_a_lit_torch() -> void:
	var player: Player = await _enter_floor()

	(
		assert_object(player.light_item)
		. override_failure_message("the player descended with nothing equipped that burns")
		. is_not_null()
	)
	assert_str(String(player.light_item.id)).is_equal(String(TORCH))
	assert_bool(player.get_torch().lit).is_true()
	assert_bool(player.has_free_hand()).is_false()


func test_equipping_a_lantern_changes_the_light_in_the_world() -> void:
	var player: Player = await _enter_floor()
	var before: float = player.get_torch().radius

	var equipment: Equipment = player.get_node("Equipment")
	equipment.get_loadout().equip(ItemSlot.Slot.LIGHT, _item(LANTERN))

	(
		assert_float(player.get_torch().radius)
		. override_failure_message(
			"swapping to a lantern did not change the light actually being carried"
		)
		. is_not_equal(before)
	)
	assert_bool(player.has_free_hand()).is_true()


func test_losing_every_light_leaves_the_player_in_the_dark() -> void:
	# A legitimate and dangerous state rather than an error. Dropping your torch
	# down a hole should be survivable and frightening.
	var player: Player = await _enter_floor()
	var equipment: Equipment = player.get_node("Equipment")

	equipment.get_loadout().unequip(ItemSlot.Slot.OFFHAND)

	assert_object(player.light_item).is_null()
	(
		assert_bool(player.get_torch().lit)
		. override_failure_message("the light kept burning with nothing equipped to burn")
		. is_false()
	)


# --- The hand a shield takes ---------------------------------------------------


func test_a_shield_in_the_off_hand_leaves_no_torch_to_light_or_put_down() -> void:
	# Playtesting found a torch burning in the shield hand. Equipping the shield put the
	# torch in the bag, and the light lit itself again at a keypress anyway.
	var player: Player = await _enter_floor()
	var torch: Torch = player.get_torch()
	var told: Array[String] = []
	player.told.connect(func(text: String) -> void: told.append(text))

	player.get_node("Equipment").get_loadout().equip(ItemSlot.Slot.OFFHAND, _item(BUCKLER))
	assert_object(player.shield).is_not_null()
	assert_object(player.light_item).is_null()
	assert_bool(torch.lit).is_false()
	assert_bool(player.has_free_hand()).is_false()

	player.toggle_torch()
	(
		assert_bool(torch.lit)
		. override_failure_message("a torch lit in the hand holding a shield")
		. is_false()
	)
	assert_array(told).contains(["Your off hand holds the bone buckler."])
	# Nothing drawn in the hand: no torch, no flame.
	assert_str(String(torch.carried_icon)).is_empty()
	assert_array(torch.drawn_fixtures()).is_empty()

	player.drop_or_take_torch()
	assert_bool(player.is_carrying_torch()).is_true()
	assert_int(told.size()).is_equal(2)


func test_a_lantern_burns_beside_a_shield_and_stays_strapped_on() -> void:
	# What the lantern is for: the shield and a light at once.
	var player: Player = await _enter_floor()
	var loadout: Loadout = player.get_node("Equipment").get_loadout()
	loadout.equip(ItemSlot.Slot.OFFHAND, _item(BUCKLER))
	loadout.equip(ItemSlot.Slot.LIGHT, _item(LANTERN))
	assert_str(String(player.light_item.id)).is_equal(String(LANTERN))

	player.toggle_torch()
	assert_bool(player.get_torch().lit).is_true()
	var told: Array[String] = []
	player.told.connect(func(text: String) -> void: told.append(text))
	player.drop_or_take_torch()
	(
		assert_bool(player.is_carrying_torch())
		. override_failure_message("a lantern strapped to the body was put down")
		. is_true()
	)
	assert_array(told).contains(["The bone lantern is strapped on."])


func test_a_torch_set_down_can_be_taken_up_again_under_a_lantern() -> void:
	# Setting a light down is what a lantern cannot do; taking one back up is not.
	var player: Player = await _enter_floor()
	player.drop_or_take_torch()
	assert_bool(player.is_carrying_torch()).is_false()
	player.get_node("Equipment").get_loadout().equip(ItemSlot.Slot.LIGHT, _item(LANTERN))
	player.drop_or_take_torch()
	assert_bool(player.is_carrying_torch()).is_true()


# --- The light the game holds, not just the one on screen -----------------------


func test_the_carried_torch_is_a_light_the_game_knows_about() -> void:
	# The engine light and the [LightSource] are two different things, and only the
	# second one decides what is lit: whether a creature can see you, whether loot
	# in front of you is drawn at all. A torch that lit the screen while the game
	# held no light for it walked the player around inside a circle of light with
	# everything in it still hidden.
	var player: Player = await _enter_floor()
	var controller: VisibilityController = _floor.get_node("%Visibility")

	(
		assert_array(controller.get_lights())
		. override_failure_message("the carried torch lights the screen but not the game")
		. contains([player.get_torch().get_light_source()])
	)
	(
		assert_bool(
			LightField.is_lit(
				player.global_position + Vector2(40.0, 0.0),
				controller.get_lights(),
				controller.get_segments()
			)
		)
		. is_true()
	)


func test_putting_the_torch_down_and_taking_it_back_keeps_it_a_light() -> void:
	# Both of those reparent the node, which is what broke it in the first place.
	var player: Player = await _enter_floor()
	var controller: VisibilityController = _floor.get_node("%Visibility")
	var source: LightSource = player.get_torch().get_light_source()

	player.drop_or_take_torch()
	await get_tree().process_frame
	assert_bool(player.is_carrying_torch()).is_false()
	(
		assert_array(controller.get_lights())
		. override_failure_message("a torch left burning on the floor stopped being a light")
		. contains([source])
	)

	player.drop_or_take_torch()
	await get_tree().process_frame
	assert_bool(player.is_carrying_torch()).is_true()
	(
		assert_array(controller.get_lights())
		. override_failure_message("picking the torch back up stopped it being a light")
		. contains([source])
	)
