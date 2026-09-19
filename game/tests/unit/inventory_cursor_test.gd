extends GdUnitTestSuite
## Guards the one thing a bag screen must never do: lose an item.
##
## Every operation is all or nothing, so these mostly test refusals. A screen
## that swaps two items in one click is the version that drops one of them.

const SPEAR: Vector2i = Vector2i(1, 3)


func _definition(id: StringName, size: Vector2i, slot: int) -> ItemDefinition:
	var definition: ItemDefinition = ItemDefinition.new()
	definition.id = id
	definition.display_name = str(id)
	definition.grid_size = size
	definition.weight = 1.0
	definition.slot = slot
	return definition


func _item(
	id: StringName, size: Vector2i = Vector2i.ONE, slot: int = ItemSlot.Slot.WEAPON
) -> ItemInstance:
	return ItemInstance.new(_definition(id, size, slot))


func _grid() -> InventoryGrid:
	return InventoryGrid.new(4, 4)


func _cursor() -> InventoryCursor:
	return InventoryCursor.new()


func _id(item: ItemInstance) -> String:
	return "" if item == null else str(item.definition.id)


# --- Lifting and putting down -------------------------------------------------


func test_an_empty_hand_holds_nothing() -> void:
	var cursor: InventoryCursor = _cursor()
	assert_bool(cursor.is_holding()).is_false()
	assert_object(cursor.get_item()).is_null()
	assert_bool(cursor.rotate_held()).is_false()


func test_taking_an_item_frees_its_cells() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"spear", SPEAR), Vector2i.ZERO)
	var cursor: InventoryCursor = _cursor()

	assert_bool(cursor.take_from_grid(grid, Vector2i(0, 2))).is_true()
	assert_int(grid.get_count()).is_equal(0)
	assert_int(grid.index_at(Vector2i(0, 1))).is_equal(InventoryGrid.NONE)


func test_taking_from_an_empty_cell_does_nothing() -> void:
	var cursor: InventoryCursor = _cursor()
	assert_bool(cursor.take_from_grid(_grid(), Vector2i(2, 2))).is_false()
	assert_bool(cursor.is_holding()).is_false()


func test_a_full_hand_cannot_take_another_item() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"a"), Vector2i.ZERO)
	grid.place(_item(&"b"), Vector2i(2, 2))

	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_bool(cursor.take_from_grid(grid, Vector2i(2, 2))).is_false()
	(
		assert_int(grid.get_count())
		. override_failure_message("a second take emptied a cell while the hand was already full")
		. is_equal(1)
	)


func test_dropping_puts_the_item_where_it_was_asked() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"a"), Vector2i.ZERO)
	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_bool(cursor.drop_on_grid(grid, Vector2i(3, 3))).is_true()
	assert_bool(cursor.is_holding()).is_false()
	assert_object(grid.item_at(Vector2i(3, 3))).is_not_null()


func test_a_refused_drop_keeps_the_item_in_hand() -> void:
	# The whole point. A drop that fails must not be a drop that deletes.
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"blocker", Vector2i(2, 2)), Vector2i(2, 2))
	grid.place(_item(&"held"), Vector2i.ZERO)

	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_bool(cursor.drop_on_grid(grid, Vector2i(2, 2))).is_false()
	assert_bool(cursor.is_holding()).is_true()
	assert_str(_id(cursor.get_item())).is_equal("held")


func test_dropping_outside_the_grid_is_refused() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"a"), Vector2i.ZERO)
	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_bool(cursor.drop_on_grid(grid, Vector2i(9, 9))).is_false()
	assert_bool(cursor.is_holding()).is_true()


# --- Rotation -----------------------------------------------------------------


func test_rotating_swaps_the_footprint() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"spear", SPEAR), Vector2i.ZERO)
	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_vector(cursor.footprint()).is_equal(Vector2i(1, 3))
	assert_bool(cursor.rotate_held()).is_true()
	assert_vector(cursor.footprint()).is_equal(Vector2i(3, 1))


func test_a_turned_item_fits_where_it_otherwise_would_not() -> void:
	# The rotation decision made real: this spear has nowhere to stand in a two
	# row bag and exactly one place to lie down.
	var grid: InventoryGrid = InventoryGrid.new(4, 2)
	var cursor: InventoryCursor = _cursor()
	grid.place(_item(&"spear", SPEAR), Vector2i.ZERO, true)
	cursor.take_from_grid(grid, Vector2i.ZERO)
	cursor.rotate_held()

	assert_bool(cursor.drop_on_grid(grid, Vector2i.ZERO)).is_false()
	cursor.rotate_held()
	assert_bool(cursor.drop_on_grid(grid, Vector2i.ZERO)).is_true()


# --- Changing your mind -------------------------------------------------------


func test_cancelling_puts_it_back_exactly_where_it_was() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"spear", SPEAR), Vector2i(1, 1), true)
	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i(2, 1))

	cursor.rotate_held()
	assert_bool(cursor.cancel(grid, null)).is_true()

	var placement: InventoryGrid.Placement = grid.placement_at(Vector2i(1, 1))
	assert_vector(placement.origin).is_equal(Vector2i(1, 1))
	(
		assert_bool(placement.rotated)
		. override_failure_message("cancelling kept a rotation the player was only trying out")
		. is_true()
	)


func test_cancelling_an_empty_hand_does_nothing() -> void:
	assert_bool(_cursor().cancel(_grid(), null)).is_false()


# --- The body ----------------------------------------------------------------


func test_equipping_from_the_hand_empties_it() -> void:
	var loadout: Loadout = Loadout.new()
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"sword"), Vector2i.ZERO)

	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_bool(cursor.drop_on_slot(loadout, ItemSlot.Slot.WEAPON)).is_true()
	assert_bool(cursor.is_holding()).is_false()
	assert_object(loadout.get_item(ItemSlot.Slot.WEAPON)).is_not_null()


func test_an_item_cannot_be_put_in_the_wrong_slot() -> void:
	var loadout: Loadout = Loadout.new()
	var grid: InventoryGrid = _grid()
	grid.place(_item(&"sword"), Vector2i.ZERO)

	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_bool(cursor.drop_on_slot(loadout, ItemSlot.Slot.HEAD)).is_false()
	assert_bool(cursor.is_holding()).is_true()


func test_what_comes_off_ends_up_in_the_hand_rather_than_nowhere() -> void:
	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.WEAPON, _item(&"worn_sword"))

	var grid: InventoryGrid = _grid()
	grid.place(_item(&"better_sword"), Vector2i.ZERO)
	var cursor: InventoryCursor = _cursor()
	cursor.take_from_grid(grid, Vector2i.ZERO)

	assert_bool(cursor.drop_on_slot(loadout, ItemSlot.Slot.WEAPON)).is_true()
	assert_str(_id(loadout.get_item(ItemSlot.Slot.WEAPON))).is_equal("better_sword")
	(
		assert_str(_id(cursor.get_item()))
		. override_failure_message("the displaced weapon was not handed back and is now nowhere")
		. is_equal("worn_sword")
	)


func test_taking_something_off_the_body_leaves_the_slot_empty() -> void:
	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.HEAD, _item(&"helm", Vector2i.ONE, ItemSlot.Slot.HEAD))

	var cursor: InventoryCursor = _cursor()
	assert_bool(cursor.take_from_slot(loadout, ItemSlot.Slot.HEAD)).is_true()
	assert_object(loadout.get_item(ItemSlot.Slot.HEAD)).is_null()
	assert_bool(cursor.is_holding()).is_true()


func test_cancelling_a_piece_taken_off_puts_it_back_on() -> void:
	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.HEAD, _item(&"helm", Vector2i.ONE, ItemSlot.Slot.HEAD))

	var cursor: InventoryCursor = _cursor()
	cursor.take_from_slot(loadout, ItemSlot.Slot.HEAD)

	assert_bool(cursor.cancel(_grid(), loadout)).is_true()
	assert_object(loadout.get_item(ItemSlot.Slot.HEAD)).is_not_null()


func test_a_piece_whose_slot_was_refilled_falls_back_to_the_bag() -> void:
	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.HEAD, _item(&"first", Vector2i.ONE, ItemSlot.Slot.HEAD))

	var cursor: InventoryCursor = _cursor()
	cursor.take_from_slot(loadout, ItemSlot.Slot.HEAD)
	loadout.equip(ItemSlot.Slot.HEAD, _item(&"second", Vector2i.ONE, ItemSlot.Slot.HEAD))

	var grid: InventoryGrid = _grid()
	assert_bool(cursor.cancel(grid, loadout)).is_true()
	assert_int(grid.get_count()).is_equal(1)
	assert_bool(cursor.is_holding()).is_false()
