extends GdUnitTestSuite
## The "inventory placement and weight are tested" acceptance test, grid half.
##
## Rotation is the reason packing is a skill: a full grid will often still take
## one more thing if you turn it. These prove it fits when it should, refuses
## when it should not, and never leaves a cell wrongly marked.


func _item(size: Vector2i, weight: float = 1.0, id: StringName = &"thing") -> ItemInstance:
	var definition: ItemDefinition = ItemDefinition.new()
	definition.id = id
	definition.display_name = str(id)
	definition.grid_size = size
	definition.weight = weight
	var instance: ItemInstance = ItemInstance.new(definition)
	instance.set_condition(1.0)
	return instance


func _grid(width: int = 6, height: int = 4) -> InventoryGrid:
	return InventoryGrid.new(width, height)


## Counts how many cells report an occupant, for leak checking.
func _occupied_cells(grid: InventoryGrid) -> int:
	var total: int = 0
	var size: Vector2i = grid.get_size()
	for y in size.y:
		for x in size.x:
			if grid.index_at(Vector2i(x, y)) != InventoryGrid.NONE:
				total += 1
	return total


# --- Placement -------------------------------------------------------------


func test_an_item_occupies_exactly_its_footprint() -> void:
	var grid: InventoryGrid = _grid()
	var index: int = grid.place(_item(Vector2i(2, 3)), Vector2i(1, 0))

	assert_int(index).is_not_equal(InventoryGrid.NONE)
	assert_int(_occupied_cells(grid)).is_equal(6)
	assert_int(grid.index_at(Vector2i(1, 0))).is_equal(index)
	assert_int(grid.index_at(Vector2i(2, 2))).is_equal(index)
	assert_int(grid.index_at(Vector2i(0, 0))).is_equal(InventoryGrid.NONE)
	assert_int(grid.index_at(Vector2i(3, 0))).is_equal(InventoryGrid.NONE)


func test_placement_rejects_an_overlap() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(Vector2i(2, 2)), Vector2i(0, 0))

	assert_bool(grid.can_place(_item(Vector2i(2, 2)), Vector2i(1, 1), false)).is_false()
	assert_int(grid.place(_item(Vector2i(2, 2)), Vector2i(1, 1))).is_equal(InventoryGrid.NONE)
	assert_int(_occupied_cells(grid)).is_equal(4)


func test_placement_rejects_going_out_of_bounds() -> void:
	var grid: InventoryGrid = _grid(4, 4)
	assert_bool(grid.can_place(_item(Vector2i(2, 2)), Vector2i(3, 0), false)).is_false()
	assert_bool(grid.can_place(_item(Vector2i(2, 2)), Vector2i(0, 3), false)).is_false()
	assert_bool(grid.can_place(_item(Vector2i(1, 1)), Vector2i(-1, 0), false)).is_false()
	assert_int(_occupied_cells(grid)).is_equal(0)


func test_taking_an_item_frees_exactly_its_own_cells() -> void:
	var grid: InventoryGrid = _grid()
	var first: int = grid.place(_item(Vector2i(2, 2)), Vector2i(0, 0))
	grid.place(_item(Vector2i(2, 2)), Vector2i(2, 0))

	assert_object(grid.take(first)).is_not_null()
	assert_int(_occupied_cells(grid)).is_equal(4)
	assert_int(grid.index_at(Vector2i(0, 0))).is_equal(InventoryGrid.NONE)
	assert_int(grid.index_at(Vector2i(2, 0))).is_not_equal(InventoryGrid.NONE)


func test_taking_a_missing_placement_is_harmless() -> void:
	assert_object(_grid().take(99)).is_null()


func test_the_cell_freed_by_a_take_can_be_reused() -> void:
	var grid: InventoryGrid = _grid(2, 2)
	var index: int = grid.place(_item(Vector2i(2, 2)), Vector2i(0, 0))
	grid.take(index)
	assert_int(grid.place(_item(Vector2i(2, 2)), Vector2i(0, 0))).is_not_equal(InventoryGrid.NONE)


# --- Rotation --------------------------------------------------------------


func test_rotation_swaps_the_footprint() -> void:
	var spear: ItemInstance = _item(Vector2i(1, 3))
	assert_vector(InventoryGrid.footprint_of(spear, false)).is_equal(Vector2i(1, 3))
	assert_vector(InventoryGrid.footprint_of(spear, true)).is_equal(Vector2i(3, 1))


func test_a_rotated_item_fits_where_it_otherwise_would_not() -> void:
	# The whole point of rotation. A 1x3 will not stand in a grid three wide and
	# one tall, but it lies down happily.
	var grid: InventoryGrid = InventoryGrid.new(3, 1)
	var spear: ItemInstance = _item(Vector2i(1, 3))

	assert_bool(grid.can_place(spear, Vector2i(0, 0), false)).is_false()
	assert_bool(grid.can_place(spear, Vector2i(0, 0), true)).is_true()


func test_rotating_in_place_does_not_collide_with_itself() -> void:
	var grid: InventoryGrid = _grid()
	var index: int = grid.place(_item(Vector2i(1, 3)), Vector2i(0, 0))

	assert_bool(grid.rotate_at(index)).is_true()
	assert_int(_occupied_cells(grid)).is_equal(3)
	assert_int(grid.index_at(Vector2i(2, 0))).is_equal(index)
	assert_int(grid.index_at(Vector2i(0, 2))).is_equal(InventoryGrid.NONE)


func test_rotating_is_refused_when_blocked_and_changes_nothing() -> void:
	var grid: InventoryGrid = InventoryGrid.new(3, 3)
	var spear: int = grid.place(_item(Vector2i(1, 3)), Vector2i(0, 0))
	grid.place(_item(Vector2i(2, 1), 1.0, &"block"), Vector2i(1, 0))

	assert_bool(grid.rotate_at(spear)).is_false()
	# Untouched: still standing, still owning its original column.
	assert_int(grid.index_at(Vector2i(0, 2))).is_equal(spear)
	assert_int(_occupied_cells(grid)).is_equal(5)


func test_rotating_a_missing_placement_is_harmless() -> void:
	assert_bool(_grid().rotate_at(42)).is_false()


# --- Auto-fit --------------------------------------------------------------


func test_auto_fit_packs_towards_the_top_left() -> void:
	var grid: InventoryGrid = _grid()
	var index: int = grid.place_auto(_item(Vector2i(1, 1)))
	assert_int(grid.index_at(Vector2i(0, 0))).is_equal(index)


func test_auto_fit_prefers_the_natural_orientation() -> void:
	# A spear that can stand should stand, not lie down.
	var grid: InventoryGrid = _grid()
	var index: int = grid.place_auto(_item(Vector2i(1, 3)))
	assert_bool(grid.get_placements()[0].rotated).is_false()
	assert_int(grid.index_at(Vector2i(0, 2))).is_equal(index)


func test_auto_fit_rotates_when_only_a_turned_gap_remains() -> void:
	# The packing skill, proven: a grid with no upright room still takes it.
	var grid: InventoryGrid = InventoryGrid.new(4, 3)
	grid.place(_item(Vector2i(4, 2), 1.0, &"slab"), Vector2i(0, 0))

	var index: int = grid.place_auto(_item(Vector2i(1, 3)))
	assert_int(index).is_not_equal(InventoryGrid.NONE)
	assert_bool(grid.get_placements()[1].rotated).is_true()


func test_auto_fit_fails_cleanly_on_a_full_grid() -> void:
	var grid: InventoryGrid = InventoryGrid.new(2, 2)
	grid.place(_item(Vector2i(2, 2)), Vector2i(0, 0))

	var spare: ItemInstance = _item(Vector2i(1, 1))
	assert_bool(grid.is_full_for(spare)).is_true()
	assert_int(grid.place_auto(spare)).is_equal(InventoryGrid.NONE)
	assert_int(grid.get_count()).is_equal(1)


func test_auto_fit_on_an_empty_item_is_harmless() -> void:
	var grid: InventoryGrid = _grid()
	assert_int(grid.place_auto(null)).is_equal(InventoryGrid.NONE)
	assert_bool(grid.find_fit(null).found).is_false()


# --- Weight ----------------------------------------------------------------


func test_weight_sums_across_everything_carried() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(Vector2i(1, 1), 2.5, &"a"), Vector2i(0, 0))
	grid.place(_item(Vector2i(1, 1), 4.0, &"b"), Vector2i(1, 0))

	assert_float(grid.total_weight()).is_equal_approx(6.5, 0.001)


func test_weight_falls_when_something_is_taken_out() -> void:
	var grid: InventoryGrid = _grid()
	var heavy: int = grid.place(_item(Vector2i(1, 1), 9.0, &"anvil"), Vector2i(0, 0))
	grid.place(_item(Vector2i(1, 1), 1.0, &"pin"), Vector2i(1, 0))

	grid.take(heavy)
	assert_float(grid.total_weight()).is_equal_approx(1.0, 0.001)


func test_clearing_empties_both_the_cells_and_the_weight() -> void:
	var grid: InventoryGrid = _grid()
	grid.place(_item(Vector2i(2, 2), 5.0), Vector2i(0, 0))
	grid.clear()

	assert_int(_occupied_cells(grid)).is_equal(0)
	assert_float(grid.total_weight()).is_equal_approx(0.0, 0.001)
	assert_int(grid.get_count()).is_equal(0)
