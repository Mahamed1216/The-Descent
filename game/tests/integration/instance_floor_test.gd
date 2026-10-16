extends GdUnitTestSuite
## One floor of an instance as its server builds it (decision 0055): everything the rules act on is
## on it, standing in its own slot, apart from the instance's other floors; its sources are listed
## in the order the service is told of them; and what comes to lie on it is seen gone once taken.


func _floor(slot: int = 0) -> InstanceFloor:
	var built: InstanceFloor = auto_free(InstanceFloor.new()) as InstanceFloor
	add_child(built)
	assert_str(built.build(4242, 1, slot, true, 6)).is_empty()
	return built


func test_the_floor_holds_what_the_rules_act_on() -> void:
	var built: InstanceFloor = _floor()
	assert_int(built.built.enemies.size()).is_greater(0)
	assert_object(built.built.extraction).is_not_null()
	assert_int(built.entrances.size()).is_equal(6)
	assert_object(built.things.exit).is_not_null()
	assert_int(built.things.creatures.size()).is_equal(built.built.enemies.size())


func test_sources_are_listed_urns_then_chests_then_bodies_then_gold() -> void:
	var built: InstanceFloor = _floor()
	var kinds: Array[String] = []
	for source in built.things.sources:
		kinds.append(source.kind)
	var urns_and_chests: int = built.built.urns.size() + built.built.containers.size()
	for index in kinds.size():
		var expected: String = "container"
		if index >= urns_and_chests:
			expected = "creature"
		if index >= urns_and_chests + built.built.enemies.size():
			expected = "gold"
		assert_str(kinds[index]).is_equal(expected)
	# Each source's place is the index the service knows it by.
	for index in built.things.sources.size():
		assert_int(built.things.sources[index].index).is_equal(index)
	var declared: Array = built.declaration()
	assert_int(declared.size()).is_equal(built.things.sources.size())
	assert_str(str(declared[0]["kind"])).is_equal("container")
	assert_bool((declared[0] as Dictionary).has("table")).is_true()


func test_a_floor_stands_in_its_own_slot_apart_from_the_others() -> void:
	var first: InstanceFloor = _floor(0)
	var second: InstanceFloor = _floor(1)
	assert_vector(second.offset()).is_not_equal(first.offset())
	# Where things stand is where they really are: the two floors' ground never meets.
	assert_bool(first.ground.get_bounds().intersects(second.ground.get_bounds())).is_false()
	for at in second.entrances:
		assert_bool(second.ground.get_bounds().has_point(second.ground.tile_at(at))).is_true()
	# And each floor sees by its own walls.
	assert_object(VisibilityController.find(second.built.enemies[0])).is_same(second.visibility)
	assert_object(VisibilityController.find(first.built.enemies[0])).is_same(first.visibility)


func test_what_lies_on_the_floor_is_seen_gone_once_taken() -> void:
	var built: InstanceFloor = _floor()
	var item: ItemInstance = ItemInstance.new(
		Profile.get_catalogue().find_definition(&"iron_sword")
	)
	var lying: SightLedger.Thing = built.lay_item(item, built.entrances[0])
	assert_str(str(lying.state["def"])).is_equal("iron_sword")
	assert_object(built.items[lying.id]).is_same(item)
	built.take(lying.id)
	assert_bool(built.items.has(lying.id)).is_false()
	assert_bool(bool(built.things.thing(lying.id).state.get("gone", false))).is_true()


func test_remains_are_shown_lying_the_way_their_delver_fell_and_since_when() -> void:
	var built: InstanceFloor = _floor()
	var left: Array[ItemInstance] = []
	var lying: SightLedger.Thing = built.lay_remains(
		"Wren", left, built.entrances[0], Facing.Direction.WEST, 1234
	)
	assert_str(str(lying.state["name"])).is_equal("Wren")
	assert_int(int(lying.state["f"])).is_equal(Facing.Direction.WEST)
	assert_int(int(lying.state["fell"])).is_equal(1234)
	assert_bool(bool(lying.state["searched"])).is_false()
