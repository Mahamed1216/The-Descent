extends GdUnitTestSuite
## Guards the data a run carries between floors.
##
## Everything here is about survival across a boundary: a save file, or a scene
## being torn down when the player takes the stairs. The failure mode is quiet.
## An item that does not come back leaves no error, only a bag that is emptier
## than the player remembers.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const SWORD: StringName = &"iron_sword"
const CUIRASS: StringName = &"knight_cuirass"
const HELM: StringName = &"knight_helm"

## One cell, so it fits the safe box. Most things do not.
const CORD: StringName = &"pallbearers_cord"


func _catalogue() -> ItemCatalogue:
	return load(CATALOGUE)


func _item(id: StringName, condition: float = 1.0) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(_catalogue().find_definition(id))
	item.set_condition(condition)
	return item


func _loaded() -> CarriedLoadout:
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.bag.place(_item(CUIRASS), Vector2i.ZERO)
	carried.worn.equip(ItemSlot.Slot.WEAPON, _item(SWORD))
	carried.worn.equip(ItemSlot.Slot.HEAD, _item(HELM))
	carried.safe_box.place(_item(CORD, 0.4), Vector2i.ZERO)
	return carried


func _round_trip(carried: CarriedLoadout) -> CarriedLoadout:
	return CarriedLoadout.from_dictionary(carried.to_dictionary(), _catalogue())


func _ids(items: Array[ItemInstance]) -> Array[String]:
	var ids: Array[String] = []
	for item in items:
		ids.append(String(item.definition.id))
	ids.sort()
	return ids


# --- The grid -----------------------------------------------------------------


func test_a_grid_comes_back_with_everything_where_it_was_put() -> void:
	var grid: InventoryGrid = InventoryGrid.new(6, 4)
	grid.place(_item(CUIRASS), Vector2i(2, 1))
	grid.place(_item(SWORD), Vector2i(0, 0), true)

	var restored: InventoryGrid = InventoryGrid.from_dictionary(grid.to_dictionary(), _catalogue())

	assert_vector(restored.get_size()).is_equal(Vector2i(6, 4))
	assert_int(restored.get_count()).is_equal(2)
	assert_object(restored.item_at(Vector2i(2, 1))).is_not_null()
	(
		assert_bool(restored.placement_at(Vector2i(0, 0)).rotated)
		. override_failure_message(
			"a rotated item came back the wrong way round, so it may no longer fit"
		)
		. is_true()
	)


func test_an_empty_grid_survives_the_trip() -> void:
	var restored: InventoryGrid = InventoryGrid.from_dictionary(
		InventoryGrid.new(3, 3).to_dictionary(), _catalogue()
	)
	assert_vector(restored.get_size()).is_equal(Vector2i(3, 3))
	assert_int(restored.get_count()).is_equal(0)


func test_an_item_that_no_longer_fits_is_moved_rather_than_dropped() -> void:
	# A later build with a smaller bag must not quietly delete what a player put
	# in it. Anywhere in the bag beats nowhere.
	var wide: InventoryGrid = InventoryGrid.new(10, 6)
	wide.place(_item(CUIRASS), Vector2i(7, 3))

	var data: Dictionary = wide.to_dictionary()
	data["width"] = 4
	data["height"] = 4

	var restored: InventoryGrid = InventoryGrid.from_dictionary(data, _catalogue())
	(
		assert_int(restored.get_count())
		. override_failure_message("shrinking the bag threw an item away instead of repacking it")
		. is_equal(1)
	)


func test_an_item_whose_base_is_gone_is_left_out_rather_than_faked() -> void:
	var grid: InventoryGrid = InventoryGrid.new(4, 4)
	grid.place(_item(SWORD), Vector2i.ZERO)

	var data: Dictionary = grid.to_dictionary()
	data["items"][0]["item"]["definition"] = "a_sword_that_was_deleted"

	assert_int(InventoryGrid.from_dictionary(data, _catalogue()).get_count()).is_equal(0)


# --- The body -----------------------------------------------------------------


func test_worn_pieces_come_back_in_the_same_slots() -> void:
	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.WEAPON, _item(SWORD))
	loadout.equip(ItemSlot.Slot.HEAD, _item(HELM))

	var restored: Loadout = Loadout.new()
	restored.from_dictionary(loadout.to_dictionary(), _catalogue())

	assert_object(restored.get_item(ItemSlot.Slot.WEAPON)).is_not_null()
	assert_str(String(restored.get_item(ItemSlot.Slot.HEAD).definition.id)).is_equal(String(HELM))


func test_loading_replaces_what_was_worn_rather_than_stacking_on_it() -> void:
	var restored: Loadout = Loadout.new()
	restored.equip(ItemSlot.Slot.CHEST, _item(CUIRASS))

	var empty: Loadout = Loadout.new()
	restored.from_dictionary(empty.to_dictionary(), _catalogue())

	(
		assert_object(restored.get_item(ItemSlot.Slot.CHEST))
		. override_failure_message(
			"an old piece survived a load and is being worn under the new loadout"
		)
		. is_null()
	)


# --- The whole run ------------------------------------------------------------


func test_a_full_carried_loadout_survives_a_round_trip() -> void:
	var restored: CarriedLoadout = _round_trip(_loaded())

	assert_int(restored.bag.get_count()).is_equal(1)
	assert_int(restored.safe_box.get_count()).is_equal(1)
	assert_int(restored.worn.get_equipped().size()).is_equal(2)
	assert_array(_ids(restored.all_items())).is_equal(
		["iron_sword", "knight_cuirass", "knight_helm", "pallbearers_cord"]
	)


func test_the_safe_box_is_too_small_for_a_weapon() -> void:
	# What stops it answering the extraction question before it is asked. Two
	# cells by two holds a relic or an organ, never the sword you walked in with.
	var carried: CarriedLoadout = CarriedLoadout.new()

	(
		assert_int(carried.safe_box.place(_item(SWORD), Vector2i.ZERO))
		. override_failure_message(
			"a full sized weapon fitted in the safe box, so nothing is ever really at risk"
		)
		. is_equal(InventoryGrid.NONE)
	)
	assert_int(carried.safe_box.place(_item(CORD), Vector2i.ZERO)).is_not_equal(InventoryGrid.NONE)


func test_condition_and_quality_survive_the_stairs() -> void:
	# Durability that resets on every floor would make condition meaningless.
	var carried: CarriedLoadout = CarriedLoadout.new()
	var worn_sword: ItemInstance = _item(SWORD, 0.23)
	worn_sword.quality = 0.77
	carried.bag.place(worn_sword, Vector2i.ZERO)

	var back: ItemInstance = _round_trip(carried).bag.item_at(Vector2i.ZERO)
	assert_float(back.condition).is_equal_approx(0.23, 0.0001)
	assert_float(back.quality).is_equal_approx(0.77, 0.0001)


func test_the_safe_box_is_kept_apart_from_the_bag() -> void:
	# They are different promises, so they must not be the same container.
	var carried: CarriedLoadout = _loaded()

	assert_array(_ids(carried.banked_items())).is_equal(["pallbearers_cord"])
	(
		assert_array(_ids(carried.items_at_risk()))
		. override_failure_message("the safe box was counted among the items a death would take")
		. is_equal(["iron_sword", "knight_cuirass", "knight_helm"])
	)


func test_what_is_at_risk_is_the_bag_and_the_body_together() -> void:
	# The owner's rule: death takes what you were wearing as well as carrying.
	var carried: CarriedLoadout = _loaded()
	assert_int(carried.items_at_risk().size()).is_equal(3)
	assert_int(carried.all_items().size()).is_equal(4)


func test_clearing_a_run_leaves_nothing_anywhere() -> void:
	var carried: CarriedLoadout = _loaded()
	carried.clear()
	assert_array(carried.all_items()).is_empty()


func test_weight_counts_the_bag_and_the_safe_box() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new()
	assert_float(carried.carried_weight()).is_equal_approx(0.0, 0.001)

	carried.bag.place(_item(CUIRASS), Vector2i.ZERO)
	var with_bag: float = carried.carried_weight()
	assert_float(with_bag).is_greater(0.0)

	carried.safe_box.place(_item(CORD), Vector2i.ZERO)
	(
		assert_float(carried.carried_weight())
		. override_failure_message(
			"banking something stopped it weighing anything, which would make the safe box free"
		)
		. is_greater(with_bag)
	)
