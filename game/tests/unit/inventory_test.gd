extends GdUnitTestSuite
## The "inventory weight is tested" acceptance test.
##
## Weight only matters if it reaches the movement curve, so these follow it all
## the way through to [MovementSolver], rather than stopping at a number in a
## bag.


func _item(weight: float, size: Vector2i = Vector2i.ONE, id: StringName = &"thing") -> ItemInstance:
	var definition: ItemDefinition = ItemDefinition.new()
	definition.id = id
	definition.grid_size = size
	definition.weight = weight
	var instance: ItemInstance = ItemInstance.new(definition)
	instance.set_condition(1.0)
	return instance


func _inventory(capacity: float = 20.0) -> Inventory:
	return Inventory.new(6, 4, capacity)


func _profile() -> MovementProfile:
	var profile: MovementProfile = MovementProfile.new()
	profile.base_speed = 60.0
	profile.encumbered_speed_multiplier = 0.5
	profile.overload_penalty = 2.0
	return profile


# --- Weight and capacity ---------------------------------------------------


func test_an_empty_inventory_weighs_nothing() -> void:
	var inventory: Inventory = _inventory()
	assert_float(inventory.get_carried_weight()).is_equal_approx(0.0, 0.001)
	assert_float(inventory.get_load_ratio()).is_equal_approx(0.0, 0.001)
	assert_bool(inventory.is_overloaded()).is_false()


func test_carried_weight_accumulates() -> void:
	var inventory: Inventory = _inventory()
	inventory.try_add(_item(4.0, Vector2i.ONE, &"a"))
	inventory.try_add(_item(6.0, Vector2i.ONE, &"b"))

	assert_float(inventory.get_carried_weight()).is_equal_approx(10.0, 0.001)
	assert_float(inventory.get_load_ratio()).is_equal_approx(0.5, 0.001)


func test_taking_something_out_lightens_the_load() -> void:
	var inventory: Inventory = _inventory()
	inventory.try_add(_item(10.0))
	assert_float(inventory.get_carried_weight()).is_equal_approx(10.0, 0.001)

	# Placement ids start at zero, so the first thing added is index zero.
	assert_object(inventory.take(0)).is_not_null()
	assert_float(inventory.get_carried_weight()).is_equal_approx(0.0, 0.001)


func test_raising_capacity_lowers_the_ratio() -> void:
	# What the accessory is for: the same load, carried more easily.
	var inventory: Inventory = _inventory(10.0)
	inventory.try_add(_item(8.0))
	assert_float(inventory.get_load_ratio()).is_equal_approx(0.8, 0.001)

	inventory.set_capacity(20.0)
	assert_float(inventory.get_load_ratio()).is_equal_approx(0.4, 0.001)


func test_capacity_can_never_be_zero() -> void:
	# A capacity of zero would divide by nothing and make every ratio infinite.
	var inventory: Inventory = _inventory()
	inventory.set_capacity(0.0)
	assert_float(inventory.get_capacity()).is_greater(0.0)


func test_overload_is_reported_once_on_each_crossing() -> void:
	var inventory: Inventory = _inventory(10.0)
	var events: Array[bool] = []
	inventory.overloaded.connect(func(state: bool) -> void: events.append(state))

	inventory.try_add(_item(6.0, Vector2i.ONE, &"a"))
	assert_array(events).is_empty()

	inventory.try_add(_item(6.0, Vector2i.ONE, &"b"))
	assert_array(events).is_equal([true])

	inventory.take(0)
	assert_array(events).is_equal([true, false])


func test_a_full_grid_refuses_more_even_under_capacity() -> void:
	# Space and weight are separate limits. A light thing still needs room.
	var inventory: Inventory = Inventory.new(1, 1, 100.0)
	assert_bool(inventory.try_add(_item(0.1, Vector2i.ONE, &"a"))).is_true()
	assert_bool(inventory.try_add(_item(0.1, Vector2i.ONE, &"b"))).is_false()
	assert_float(inventory.get_carried_weight()).is_equal_approx(0.1, 0.001)


func test_being_over_capacity_does_not_stop_you_picking_things_up() -> void:
	# Weight slows you down; it does not refuse loot. Whether to carry it out is
	# the player's decision, not the inventory's.
	var inventory: Inventory = _inventory(5.0)
	inventory.try_add(_item(20.0, Vector2i.ONE, &"anvil"))
	assert_bool(inventory.is_overloaded()).is_true()

	assert_bool(inventory.try_add(_item(1.0, Vector2i.ONE, &"coin"))).is_true()


# --- Through to the movement curve -----------------------------------------


func test_weight_drives_the_player_encumbrance_ratio() -> void:
	# The hook Phase 1 left behind, finally connected. The ratio an inventory
	# reports is exactly what the movement curve consumes.
	var profile: MovementProfile = _profile()
	var inventory: Inventory = _inventory(20.0)

	var unburdened: float = MovementSolver.target_speed(profile, false, inventory.get_load_ratio())
	assert_float(unburdened).is_equal_approx(60.0, 0.001)

	inventory.try_add(_item(20.0, Vector2i(2, 2), &"hoard"))
	var laden: float = MovementSolver.target_speed(profile, false, inventory.get_load_ratio())

	assert_float(inventory.get_load_ratio()).is_equal_approx(1.0, 0.001)
	assert_float(laden).is_equal_approx(30.0, 0.001)


func test_overloading_is_punished_beyond_the_normal_curve() -> void:
	var profile: MovementProfile = _profile()
	var inventory: Inventory = _inventory(10.0)

	inventory.try_add(_item(10.0, Vector2i(2, 2), &"full"))
	var full: float = MovementSolver.target_speed(profile, false, inventory.get_load_ratio())

	inventory.try_add(_item(10.0, Vector2i(2, 2), &"extra"))
	var over: float = MovementSolver.target_speed(profile, false, inventory.get_load_ratio())

	assert_float(over).is_less(full * 0.6)
	assert_float(over).is_greater(0.0)


func test_a_lightening_affix_changes_what_the_curve_sees() -> void:
	# Affixes reach all the way through composition into movement.
	var lighten: AffixDefinition = AffixDefinition.new()
	lighten.id = &"feathered"
	lighten.kind = AffixDefinition.Kind.PROPERTY
	lighten.weight_scale = 0.5

	var plain: ItemInstance = _item(10.0)
	var feathered: ItemInstance = _item(10.0)
	feathered.affixes = [lighten]

	var inventory: Inventory = _inventory(10.0)
	inventory.try_add(feathered)

	assert_float(feathered.get_weight()).is_less(plain.get_weight())
	assert_float(inventory.get_load_ratio()).is_equal_approx(0.5, 0.001)


func test_clearing_drops_everything() -> void:
	var inventory: Inventory = _inventory()
	inventory.try_add(_item(5.0))
	inventory.clear()

	assert_float(inventory.get_carried_weight()).is_equal_approx(0.0, 0.001)
	assert_array(inventory.get_items()).is_empty()


func test_the_change_signal_fires_for_every_mutation() -> void:
	var inventory: Inventory = _inventory()
	var changes: Array[int] = [0]
	inventory.changed.connect(func() -> void: changes[0] += 1)

	inventory.try_add(_item(1.0, Vector2i.ONE, &"a"))
	inventory.set_capacity(30.0)
	inventory.take(0)
	inventory.clear()

	assert_int(changes[0]).is_equal(4)


func test_a_refused_addition_reports_no_change() -> void:
	var inventory: Inventory = Inventory.new(1, 1, 50.0)
	inventory.try_add(_item(1.0, Vector2i.ONE, &"a"))

	var changes: Array[int] = [0]
	inventory.changed.connect(func() -> void: changes[0] += 1)
	inventory.try_add(_item(1.0, Vector2i.ONE, &"b"))

	assert_int(changes[0]).is_equal(0)
