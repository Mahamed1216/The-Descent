extends GdUnitTestSuite
## Name labels over a pile of loot must all be readable.


func _overlaps(rects: Array[Rect2]) -> int:
	var count: int = 0
	for a in rects.size():
		for b in range(a + 1, rects.size()):
			if rects[a].intersects(rects[b]):
				count += 1
	return count


func test_labels_that_do_not_touch_stay_where_they_are() -> void:
	var wanted: Array[Rect2] = [Rect2(0, 0, 100, 20), Rect2(200, 0, 100, 20)]
	assert_array(LabelStack.arrange(wanted)).is_equal(wanted)


func test_a_pile_of_labels_is_lifted_apart() -> void:
	# Three drops a tile apart, as a body scatters them: the names are far wider
	# than the gaps between the items.
	var wanted: Array[Rect2] = [
		Rect2(100, 100, 120, 20), Rect2(130, 104, 90, 20), Rect2(80, 96, 150, 20)
	]
	var placed: Array[Rect2] = LabelStack.arrange(wanted)

	assert_int(_overlaps(wanted)).is_greater(0)
	assert_int(_overlaps(placed)).is_equal(0)
	# Only ever moved up or down, so each still sits over its own item.
	for index in wanted.size():
		assert_float(placed[index].position.x).is_equal(wanted[index].position.x)
		assert_float(placed[index].position.y).is_less_equal(wanted[index].position.y)


func test_the_lowest_label_keeps_its_place() -> void:
	var wanted: Array[Rect2] = [Rect2(0, 50, 100, 20), Rect2(10, 60, 100, 20)]
	var placed: Array[Rect2] = LabelStack.arrange(wanted)
	assert_that(placed[1]).is_equal(wanted[1])
	assert_float(placed[0].end.y).is_less_equal(placed[1].position.y)


func test_the_same_labels_are_always_placed_the_same_way() -> void:
	var wanted: Array[Rect2] = [Rect2(0, 0, 50, 20), Rect2(0, 0, 50, 20), Rect2(0, 0, 50, 20)]
	var first: Array[Rect2] = LabelStack.arrange(wanted)
	assert_array(LabelStack.arrange(wanted)).is_equal(first)
	assert_int(_overlaps(first)).is_equal(0)
