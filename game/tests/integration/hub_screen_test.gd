extends GdUnitTestSuite
## Proves the hub packs a run without losing anything.
##
## The cursor tests prove the rules of moving an item. These prove the hub wires
## three separate containers to them, which is where a two grid screen usually
## goes wrong: an item taken from the stash and dropped on a bag has to leave one
## and arrive in the other, exactly once.
##
## The stakes here are higher than in the pack screen. An item dropped on a
## dungeon floor is still on the floor; an item dropped here is gone.

const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const SWORD: StringName = &"iron_sword"
const CORD: StringName = &"pallbearers_cord"
const CUIRASS: StringName = &"knight_cuirass"

var _hub: HubScreen


func before_test() -> void:
	SceneRouter.enabled = false
	SceneRouter.last_requested_path = ""
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	# A character to go down with, and no kit: what is packed is the test's (decision 0069).
	Profile.data.character = Character.new(&"knight", 0)
	RunState.reset()


func after_test() -> void:
	SceneRouter.enabled = true
	RunState.reset()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _item(id: StringName) -> ItemInstance:
	return ItemInstance.new(Profile.get_catalogue().find_definition(id))


func _open() -> HubScreen:
	_hub = auto_free(load(HUB_SCENE).instantiate())
	add_child(_hub)
	await get_tree().process_frame
	return _hub


## What [param bag] holds that the player packed, leaving out the draught every
## run is issued at the door.
func _packed(bag: InventoryGrid) -> int:
	var count: int = 0
	for placement in bag.get_placements():
		if placement.item != null and not placement.item.issued:
			count += 1
	return count


func _stash_click(cell: Vector2i) -> void:
	_hub.get_node("%StashView").cell_pressed.emit(cell)


func _bag_click(cell: Vector2i) -> void:
	_hub.get_node("%BagView").cell_pressed.emit(cell)


func _safe_click(cell: Vector2i) -> void:
	_hub.get_node("%SafeView").cell_pressed.emit(cell)


## Everything that still exists anywhere, including in the player's hand.
##
## The hand counts. A refused drop leaves the item held rather than placed, and a
## counter that only looked at the grids would report a correct refusal as a
## destroyed item.
func _total_items() -> int:
	return (
		Profile.data.stash.get_count()
		+ _hub.get_entry_loadout().bag.get_count()
		+ _hub.get_entry_loadout().safe_box.get_count()
		+ (1 if _hub.is_holding_item() else 0)
	)


# --- Packing -------------------------------------------------------------------


func test_the_hub_opens_on_the_stash_as_it_was_left() -> void:
	Profile.data.deposit(_item(SWORD))
	await _open()

	assert_int(Profile.data.stash.get_count()).is_equal(1)
	(
		assert_int(_hub.get_entry_loadout().bag.get_count())
		. override_failure_message("a run began already carrying something nobody packed")
		. is_equal(0)
	)


func test_an_item_moves_from_the_stash_into_the_bag() -> void:
	Profile.data.deposit(_item(SWORD))
	await _open()

	_stash_click(Vector2i.ZERO)
	_bag_click(Vector2i.ZERO)

	assert_int(Profile.data.stash.get_count()).is_equal(0)
	assert_int(_hub.get_entry_loadout().bag.get_count()).is_equal(1)
	(
		assert_int(_total_items())
		. override_failure_message("moving an item between containers changed how many items exist")
		. is_equal(1)
	)


func test_an_item_moves_back_out_of_the_bag() -> void:
	Profile.data.deposit(_item(SWORD))
	await _open()

	_stash_click(Vector2i.ZERO)
	_bag_click(Vector2i.ZERO)
	_bag_click(Vector2i.ZERO)
	_stash_click(Vector2i(4, 4))

	assert_int(Profile.data.stash.get_count()).is_equal(1)
	assert_int(_hub.get_entry_loadout().bag.get_count()).is_equal(0)


func test_something_small_can_be_banked_in_the_safe_box() -> void:
	Profile.data.deposit(_item(CORD))
	await _open()

	_stash_click(Vector2i.ZERO)
	_safe_click(Vector2i.ZERO)

	(
		assert_int(_hub.get_entry_loadout().safe_box.get_count())
		. override_failure_message("the safe box would not take a one cell item")
		. is_equal(1)
	)
	assert_int(_total_items()).is_equal(1)


func test_a_weapon_will_not_fit_the_safe_box() -> void:
	# The rule that stops the safe box answering the extraction question before
	# it is asked, reaching the screen rather than only the domain.
	Profile.data.deposit(_item(SWORD))
	await _open()

	_stash_click(Vector2i.ZERO)
	_safe_click(Vector2i.ZERO)

	assert_int(_hub.get_entry_loadout().safe_box.get_count()).is_equal(0)
	(
		assert_bool(_hub.is_holding_item())
		. override_failure_message("a sword refused by the safe box was not left in hand")
		. is_true()
	)
	(
		assert_int(_total_items())
		. override_failure_message("a refused drop into the safe box destroyed the item")
		. is_equal(1)
	)


# --- Nothing is ever lost ------------------------------------------------------


func test_a_refused_drop_keeps_the_item_in_hand() -> void:
	Profile.data.deposit(_item(CUIRASS))
	Profile.data.deposit(_item(CUIRASS))
	await _open()

	_stash_click(Vector2i.ZERO)
	# Straight onto the other one, which cannot take it.
	var occupied: Vector2i = Profile.data.stash.get_placements()[0].origin
	_stash_click(occupied)

	(
		assert_bool(_hub.is_holding_item())
		. override_failure_message("a refused drop did not leave the item in hand")
		. is_true()
	)
	(
		assert_int(_total_items())
		. override_failure_message(
			"a refused drop lost an item, and in the hub that is gone for good"
		)
		. is_equal(2)
	)


func test_descending_while_holding_something_puts_it_back_first() -> void:
	# Otherwise the item is in no container at all: it reaches neither the stash
	# nor the run, and is simply deleted by pressing descend.
	Profile.data.deposit(_item(SWORD))
	await _open()

	_stash_click(Vector2i.ZERO)
	# In hand, and so in none of the three containers.
	assert_bool(_hub.is_holding_item()).is_true()
	assert_int(Profile.data.stash.get_count()).is_equal(0)

	_hub.descend()

	var survived: int = _packed(RunState.carried.bag) + Profile.data.stash.get_count()
	(
		assert_int(survived)
		. override_failure_message("descending while holding an item destroyed it")
		. is_equal(1)
	)


# --- Leaving for a run ---------------------------------------------------------


func test_descending_starts_a_run_carrying_exactly_what_was_packed() -> void:
	Profile.data.deposit(_item(SWORD))
	Profile.data.deposit(_item(CORD))
	await _open()

	_stash_click(Vector2i.ZERO)
	_bag_click(Vector2i.ZERO)

	var packed: CarriedLoadout = _hub.get_entry_loadout()
	_hub.descend()

	assert_int(RunState.phase).is_equal(RunState.Phase.IN_RUN)
	(
		assert_object(RunState.carried)
		. override_failure_message("the run did not take the bag the hub packed")
		. is_same(packed)
	)
	assert_int(_packed(RunState.carried.bag)).is_equal(1)


func test_what_was_left_behind_stays_in_the_stash() -> void:
	Profile.data.deposit(_item(SWORD))
	Profile.data.deposit(_item(CORD))
	await _open()

	_hub.descend()

	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message("descending emptied the stash of everything that was not taken")
		. is_equal(2)
	)


func test_the_camp_asks_for_a_character_and_goes_nowhere_without_one() -> void:
	# Decision 0069: nobody goes down without a character, and the camp asks on arriving.
	Profile.data.character = null
	await _open()
	var panel: CharacterPanel = _hub.get_node("CharacterPanel")
	assert_bool(panel.is_open()).is_true()
	panel.close()
	_hub.descend()
	assert_int(RunState.phase).is_not_equal(RunState.Phase.IN_RUN)
	assert_str(SceneRouter.last_requested_path).is_empty()
	assert_bool(panel.is_open()).is_true()


func test_making_a_character_in_the_camp_puts_its_kit_in_the_stash() -> void:
	Profile.data.character = null
	await _open()
	var panel: CharacterPanel = _hub.get_node("CharacterPanel")
	panel.make()
	await get_tree().process_frame
	assert_bool(Profile.data.has_character()).is_true()
	assert_bool(panel.is_open()).is_false()
	var knight: ClassDefinition = ClassRoster.shipped().find(Profile.data.character.class_id)
	assert_int(Profile.data.stash.get_count()).is_equal(knight.kit.size())
	_hub.descend()
	assert_int(RunState.phase).is_equal(RunState.Phase.IN_RUN)


func test_descending_heads_for_the_dungeon() -> void:
	await _open()
	_hub.descend()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.DUNGEON)


func test_each_run_gets_its_own_id() -> void:
	# Two runs sharing an id would make the second one unsettleable, because the
	# stash refuses a run it has already paid.
	await _open()
	_hub.descend()
	var first: String = RunState.run_id

	await _open()
	_hub.descend()

	assert_str(RunState.run_id).is_not_equal(first)


# --- What the screen says -------------------------------------------------------


func test_the_balance_is_shown() -> void:
	Profile.data.credit(140)
	await _open()
	assert_str(_hub.get_node("%Balance").text).contains("140")


func test_packing_weight_is_shown_as_it_changes() -> void:
	Profile.data.deposit(_item(CUIRASS))
	await _open()
	var empty: String = _hub.get_node("%Weight").text

	_stash_click(Vector2i.ZERO)
	_bag_click(Vector2i.ZERO)

	(
		assert_str(_hub.get_node("%Weight").text)
		. override_failure_message(
			"packing nine kilograms of plate did not change the weight readout"
		)
		. is_not_equal(empty)
	)


func test_an_overpacked_bag_is_flagged_in_the_readout() -> void:
	# Weight is the decision the hub exists to inform. A number that looks the
	# same at 17kg and 49kg tells the player nothing they will notice.
	await _open()
	var label: PixelLabel = _hub.get_node("%Weight")

	_hub.refresh()
	var normal: Color = label.ink

	for index in 6:
		_hub.get_entry_loadout().bag.place_auto(_item(CUIRASS))
	_hub.refresh()

	(
		assert_bool(_hub.get_entry_loadout().carried_weight() > 22.0)
		. override_failure_message("the test did not actually overpack the bag")
		. is_true()
	)
	(
		assert_object(label.ink)
		. override_failure_message(
			"an overpacked bag is shown in exactly the same colour as a light one"
		)
		. is_not_equal(normal)
	)


# --- Throwing away ----------------------------------------------------------------


func test_throwing_away_asks_once_and_then_it_is_gone_for_good() -> void:
	Profile.data.stash.place(_item(SWORD), Vector2i(0, 0))
	await _open()
	_stash_click(Vector2i(0, 0))
	assert_bool(_hub.is_holding_item()).is_true()
	var before: int = _total_items()
	# The first press only says what it would do.
	assert_bool(_hub.throw_away()).is_false()
	assert_int(_total_items()).is_equal(before)
	assert_bool(_hub.throw_away()).is_true()
	assert_int(_total_items()).is_equal(before - 1)
	assert_bool(_hub.is_holding_item()).is_false()


func test_throwing_away_with_nothing_chosen_does_nothing() -> void:
	await _open()
	var before: int = _total_items()
	assert_bool(_hub.throw_away()).is_false()
	assert_bool(_hub.throw_away()).is_false()
	assert_int(_total_items()).is_equal(before)
