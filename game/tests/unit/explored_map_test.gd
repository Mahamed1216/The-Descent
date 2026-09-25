extends GdUnitTestSuite
## Guards map memory, and the rule that explored is not the same as visible.


func test_new_map_remembers_nothing() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	assert_int(map.get_explored_count()).is_equal(0)
	assert_bool(map.is_explored(Vector2.ZERO)).is_false()


func test_marking_records_the_containing_cell() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	map.mark(Vector2(20.0, 20.0))

	assert_bool(map.is_explored(Vector2(20.0, 20.0))).is_true()
	# Anywhere else in the same cell counts as explored.
	assert_bool(map.is_explored(Vector2(30.0, 30.0))).is_true()
	# The neighbouring cell does not.
	assert_bool(map.is_explored(Vector2(50.0, 20.0))).is_false()


func test_cells_are_deduplicated() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	for i in 20:
		map.mark(Vector2(20.0 + float(i) * 0.1, 20.0))
	assert_int(map.get_explored_count()).is_equal(1)


func test_negative_coordinates_map_to_distinct_cells() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	map.mark(Vector2(-8.0, -8.0))
	assert_bool(map.is_explored(Vector2(-8.0, -8.0))).is_true()
	assert_bool(map.is_explored(Vector2(8.0, 8.0))).is_false()
	assert_int(map.cell_at(Vector2(-1.0, -1.0)).x).is_equal(-1)


func test_marking_a_polygon_fills_only_what_it_covers() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	var square: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(64.0, 0.0),
			Vector2(64.0, 64.0),
			Vector2(0.0, 64.0),
		]
	)
	map.mark_polygon(square)

	assert_bool(map.is_explored(Vector2(32.0, 32.0))).is_true()
	# Well outside the polygon stays unknown, so memory never leaks through a
	# wall into a room the actor has not entered.
	assert_bool(map.is_explored(Vector2(200.0, 200.0))).is_false()
	assert_bool(map.is_explored(Vector2(-100.0, 32.0))).is_false()


func test_marking_a_degenerate_polygon_is_harmless() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	map.mark_polygon(PackedVector2Array([Vector2.ZERO, Vector2.ONE]))
	assert_int(map.get_explored_count()).is_equal(0)


func test_clear_forgets_everything() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	map.mark(Vector2(20.0, 20.0))
	map.clear()
	assert_int(map.get_explored_count()).is_equal(0)


func test_memory_survives_a_save_round_trip() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	map.mark(Vector2(20.0, 20.0))
	map.mark(Vector2(-90.0, 140.0))

	var restored: ExploredMap = ExploredMap.new()
	restored.from_dictionary(map.to_dictionary())

	assert_int(restored.get_cell_size()).is_equal(16)
	assert_int(restored.get_explored_count()).is_equal(2)
	assert_bool(restored.is_explored(Vector2(20.0, 20.0))).is_true()
	assert_bool(restored.is_explored(Vector2(-90.0, 140.0))).is_true()


func test_restoring_replaces_rather_than_merges() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	map.mark(Vector2(500.0, 500.0))
	map.from_dictionary({"cell_size": 16, "cells": [1, 1]})

	assert_int(map.get_explored_count()).is_equal(1)
	assert_bool(map.is_explored(Vector2(500.0, 500.0))).is_false()


func test_malformed_save_data_is_ignored_not_guessed() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	# An odd number of coordinates cannot describe whole cells.
	map.from_dictionary({"cell_size": 16, "cells": [1, 1, 5]})
	assert_int(map.get_explored_count()).is_equal(1)

	map.from_dictionary({})
	assert_int(map.get_explored_count()).is_equal(0)


func test_memory_stores_no_entity_information() -> void:
	# Structural guarantee, not a matter of discipline: map memory holds cell
	# coordinates and nothing else, so it cannot reveal live enemies, loot or
	# traps in a room the actor is no longer standing in.
	var map: ExploredMap = ExploredMap.new(16)
	map.mark(Vector2(20.0, 20.0))

	var saved: Dictionary = map.to_dictionary()
	assert_array(saved.keys()).contains_exactly_in_any_order(["cell_size", "cells"])
	for cell in map.get_cells():
		assert_int(typeof(cell)).is_equal(TYPE_VECTOR2I)


func test_a_cell_nothing_revealed_is_not_remembered() -> void:
	# The line of sight polygon reaches into dark rooms; memory must not. What
	# counts as revealed is asked of the caller, cell centre by cell centre.
	var map: ExploredMap = ExploredMap.new(16)
	var square: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(64.0, 0.0), Vector2(64.0, 64.0), Vector2(0.0, 64.0)]
	)
	var lit_left_half: Callable = func(centre: Vector2) -> bool: return centre.x < 32.0
	map.mark_polygon(square, lit_left_half)

	assert_bool(map.is_explored(Vector2(8.0, 8.0))).is_true()
	assert_bool(map.is_explored(Vector2(56.0, 8.0))).is_false()
	assert_int(map.get_explored_count()).is_equal(8)


func test_a_remembered_cell_is_not_asked_about_again() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	var square: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(32.0, 0.0), Vector2(32.0, 32.0), Vector2(0.0, 32.0)]
	)
	map.mark_polygon(square)
	var asked: Array[Vector2] = []
	map.mark_polygon(
		square,
		func(centre: Vector2) -> bool:
			asked.append(centre)
			return false
	)
	# Remembering is for good: a cell seen once does not go dark again because
	# its light went out.
	assert_int(asked.size()).is_equal(0)
	assert_int(map.get_explored_count()).is_equal(4)


func test_new_cells_can_be_taken_in_the_order_they_were_seen() -> void:
	var map: ExploredMap = ExploredMap.new(16)
	map.mark(Vector2(8.0, 8.0))
	map.mark(Vector2(40.0, 8.0))
	var seen_so_far: int = map.get_explored_count()
	map.mark(Vector2(40.0, 8.0))
	map.mark(Vector2(72.0, 8.0))

	assert_array(map.cells_since(0)).contains_exactly(
		[Vector2i(0, 0), Vector2i(2, 0), Vector2i(4, 0)]
	)
	assert_array(map.cells_since(seen_so_far)).contains_exactly([Vector2i(4, 0)])
	assert_array(map.cells_since(map.get_explored_count())).is_empty()

	map.clear()
	assert_array(map.cells_since(0)).is_empty()
