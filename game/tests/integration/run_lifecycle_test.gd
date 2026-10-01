extends GdUnitTestSuite
## The run loop, end to end on real floor scenes.
##
## The domain tests prove what a run is worth. These prove the scenes actually
## hand it over: that the bag the player packed is the bag the run owns, that
## walking downstairs does not empty it, and that reaching the gate pays it into
## a stash that is still there afterwards.
##
## This is the bible's loop step 5, "decide whether to extract or descend",
## which until now had only one of its two halves built.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const CUIRASS: StringName = &"knight_cuirass"

var _floor: Node2D


func before_test() -> void:
	# A real scene swap replaces the tree's current scene, which in a test is the
	# runner itself. The router records where the game tried to go instead, which
	# is the better assertion anyway.
	SceneRouter.enabled = false
	SceneRouter.last_requested_path = ""

	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()
	RunState.start_run(2468)


func after_test() -> void:
	SceneRouter.enabled = true
	RunState.reset()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


## Builds a floor scene for the run currently in progress.
func _enter_floor() -> Node2D:
	_floor = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame
	return _floor


func _player() -> Player:
	return _floor.get_node("%Player")


func _item(id: StringName) -> ItemInstance:
	return ItemInstance.new(Profile.get_catalogue().find_definition(id))


# --- The run owns its items ----------------------------------------------------


func test_the_bag_on_the_floor_is_the_bag_the_run_owns() -> void:
	# Adopted rather than copied. If these were two containers, every floor
	# transition would need a write back step, and the one that gets forgotten
	# loses a run's loot with no error to show for it.
	await _enter_floor()
	var equipment: Equipment = _player().get_node("Equipment")

	(
		assert_object(equipment.get_inventory().get_grid())
		. override_failure_message(
			"the player's bag is a copy of the run's, so loot will not survive the stairs"
		)
		. is_same(RunState.carried.bag)
	)
	assert_object(equipment.get_loadout()).is_same(RunState.carried.worn)


## What the run's bag holds that the run did not issue: the loot, in these tests.
func _bag_loot() -> int:
	var found: int = 0
	for placement in RunState.carried.bag.get_placements():
		if placement.item != null and not placement.item.issued:
			found += 1
	return found


func test_loot_picked_up_on_a_floor_belongs_to_the_run() -> void:
	await _enter_floor()
	var equipment: Equipment = _player().get_node("Equipment")

	assert_bool(equipment.try_pick_up(_item(CUIRASS))).is_true()
	assert_int(_bag_loot()).is_equal(1)


func test_every_run_is_issued_a_draught_and_hands_it_back() -> void:
	await _enter_floor()
	var issued: Array[ItemInstance] = []
	for placement in RunState.carried.bag.get_placements():
		if placement.item.issued:
			issued.append(placement.item)
	assert_int(issued.size()).is_equal(1)
	assert_bool(issued[0].definition is DraughtItem).is_true()

	# Extracted with it undrunk, it goes back rather than into the stash.
	var result: RunSettlement.Result = RunSettlement.settle(
		RunState.carried, RunOutcome.Kind.EXTRACTED
	)
	assert_array(result.to_stash).not_contains([issued[0]])
	assert_array(result.handed_back).contains([issued[0]])


func test_the_run_starts_armed_when_nothing_was_brought_in() -> void:
	# The development path: launching straight into a dungeon without a hub. An
	# unarmed player there is broken rather than interesting.
	await _enter_floor()
	assert_object(_player().weapon).is_not_null()


# --- Descending ----------------------------------------------------------------


func test_a_floor_has_stairs_down_somewhere_other_than_the_gate() -> void:
	await _enter_floor()
	var built: FloorBuilder.Built = _floor.get("_built")

	(
		assert_object(built.descent)
		. override_failure_message(
			"a floor was built with no way to go deeper, so there is nothing to weigh extraction against"
		)
		. is_not_null()
	)
	assert_vector(built.descent.global_position).is_not_equal(built.extraction.global_position)


func test_carried_loot_survives_descending_a_floor() -> void:
	# The reason the run owns its items at all.
	await _enter_floor()
	_player().get_node("Equipment").try_pick_up(_item(CUIRASS))
	assert_int(_bag_loot()).is_equal(1)

	var built: FloorBuilder.Built = _floor.get("_built")
	built.descent.interact(_player())

	assert_int(RunState.floor_number).is_equal(2)
	assert_int(_bag_loot()).override_failure_message("going downstairs emptied the bag").is_equal(1)


func test_the_stairs_only_answer_once() -> void:
	# Two presses would advance the floor number past the plan generated for it.
	await _enter_floor()
	var built: FloorBuilder.Built = _floor.get("_built")

	assert_bool(built.descent.interact(_player())).is_true()
	assert_bool(built.descent.interact(_player())).is_false()
	assert_int(RunState.floor_number).is_equal(2)


func test_descending_does_not_pay_the_stash() -> void:
	# You only bank loot by getting out with it. Paying on descent would make
	# the gate pointless.
	await _enter_floor()
	_player().get_node("Equipment").try_pick_up(_item(CUIRASS))

	var built: FloorBuilder.Built = _floor.get("_built")
	built.descent.interact(_player())

	assert_int(Profile.data.stash.get_count()).is_equal(0)
	assert_int(Profile.data.balance).is_equal(0)


# --- Extracting ----------------------------------------------------------------


func test_extracting_banks_the_run_and_pays_no_currency() -> void:
	await _enter_floor()
	_player().get_node("Equipment").try_pick_up(_item(CUIRASS))

	var built: FloorBuilder.Built = _floor.get("_built")
	built.extraction.interact(_player())

	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message("extracting did not put the run's loot in the stash")
		. is_greater(0)
	)
	# A run pays in loot and nothing else. Decision 0013 removed the faucet,
	# because a hard capped supply cannot fund one.
	(
		assert_int(Profile.data.balance)
		. override_failure_message("extracting paid currency, which nothing should")
		. is_equal(0)
	)


func test_what_was_worn_is_banked_too() -> void:
	await _enter_floor()
	var built: FloorBuilder.Built = _floor.get("_built")
	var worn: int = RunState.carried.worn.get_equipped().size()
	assert_int(worn).is_greater(0)

	built.extraction.interact(_player())

	assert_int(Profile.data.stash.get_count()).is_equal(worn)


func test_going_deeper_does_not_pay_more_because_nothing_pays() -> void:
	# Depth used to raise the extraction reward. It buys better loot now, and
	# only better loot: there is no depth at which a run hands over currency.
	await _enter_floor()
	_floor.get("_built").extraction.interact(_player())
	assert_int(Profile.data.balance).is_equal(0)


# --- Dying ---------------------------------------------------------------------


func test_dying_loses_the_run_and_banks_nothing() -> void:
	# "Dead players do not retain unsecured carried loot", through the real
	# scene rather than through a settlement object.
	await _enter_floor()
	_player().get_node("Equipment").try_pick_up(_item(CUIRASS))

	var lethal: DamagePacket = DamagePacket.new(9999.0, DamageType.Kind.BLUNT, 0.0)
	lethal.origin = _player().global_position + Vector2(0.0, 40.0)
	_player().receive_attack(lethal)
	await get_tree().process_frame

	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message("a dead player still banked what they were carrying")
		. is_equal(0)
	)
	assert_int(Profile.data.balance).is_equal(0)


func test_what_is_in_the_safe_box_comes_home_from_a_death() -> void:
	await _enter_floor()
	var equipment: Equipment = _player().get_node("Equipment")
	assert_object(equipment.get_safe_box()).is_not_null()
	equipment.get_safe_box().place(_item(&"pallbearers_cord"), Vector2i.ZERO)

	var lethal: DamagePacket = DamagePacket.new(9999.0, DamageType.Kind.BLUNT, 0.0)
	lethal.origin = _player().global_position + Vector2(0.0, 40.0)
	_player().receive_attack(lethal)
	await get_tree().process_frame

	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message("the safe box did not survive a real death")
		. is_equal(1)
	)


# --- Where a run sends you next -------------------------------------------------


func test_descending_rebuilds_the_floor_rather_than_going_home() -> void:
	await _enter_floor()
	_floor.get("_built").descent.interact(_player())

	(
		assert_str(SceneRouter.last_requested_path)
		. override_failure_message("taking the stairs did not load the next floor")
		. is_equal(FLOOR_SCENE)
	)


func test_extracting_sends_the_player_home() -> void:
	# Home is the hub, not the boot screen: a finished run lands where the stash
	# it just paid into is, ready to be packed again.
	await _enter_floor()
	_floor.get("_built").extraction.interact(_player())

	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.HUB)
