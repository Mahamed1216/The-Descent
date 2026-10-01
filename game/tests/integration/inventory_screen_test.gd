extends GdUnitTestSuite
## Proves the bag screen is wired to a real set of equipment.
##
## The cursor tests prove the rules. These prove the screen reaches them: that a
## click on a cell lifts the item that is actually there, that the pixel under
## the mouse maps to the cell a player would expect, that equipping through the
## screen changes what the actor is wearing, and that closing the bag while
## holding something puts it back rather than eating it.

const SCREEN_SCENE: String = "res://src/scenes/ui/inventory_screen.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const HELM: String = "res://src/resources/items/armour/knight_helm.tres"
const CUIRASS: String = "res://src/resources/items/armour/knight_cuirass.tres"

var _root: Node2D
var _screen: InventoryScreen
var _player: Player


func before_test() -> void:
	RunState.reset()
	RunState.start_run(31)

	_root = auto_free(Node2D.new())
	add_child(_root)

	_player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(_player)

	_screen = auto_free(load(SCREEN_SCENE).instantiate())
	add_child(_screen)
	_screen.bind(_player.get_node("Equipment"), _player.get_supplies())
	# Every run is issued a draught. These tests are about what the screen does
	# with what a player puts in the bag, so they begin with the bag empty.
	var grid: InventoryGrid = _grid()
	for placement in grid.get_placements():
		if placement.item != null and placement.item.issued:
			grid.take(grid.index_at(placement.origin))
	_equipment().refresh()


func after_test() -> void:
	RunState.reset()
	# The belt is kept in the settings; put it back for the suites after this one.
	Settings.change(GameSettings.new())


func _equipment() -> Equipment:
	return _player.get_node("Equipment")


func _grid() -> InventoryGrid:
	return _equipment().get_inventory().get_grid()


func _view() -> GridView:
	return _screen.get_node("%GridView")


func _item(path: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(path))
	item.set_condition(1.0)
	return item


func _press(cell: Vector2i) -> void:
	_view().cell_pressed.emit(cell)


# --- Opening and closing -------------------------------------------------------


func test_the_screen_starts_shut() -> void:
	assert_bool(_screen.is_open()).is_false()
	assert_bool(_screen.visible).is_false()


func test_opening_and_closing_reports_itself() -> void:
	# What the floor listens to in order to take control away.
	var reported: Array[bool] = []
	_screen.toggled.connect(func(open: bool) -> void: reported.append(open))

	_screen.toggle()
	_screen.toggle()

	assert_array(reported).is_equal([true, false])


func test_a_screen_with_no_equipment_refuses_to_open() -> void:
	var loose: InventoryScreen = auto_free(load(SCREEN_SCENE).instantiate())
	add_child(loose)

	loose.set_open(true)

	assert_bool(loose.is_open()).is_false()


# --- Pixels to cells ----------------------------------------------------------


func test_the_pixel_under_the_mouse_maps_to_the_cell_a_player_expects() -> void:
	# The one piece of arithmetic in the screen. Getting it wrong puts items one
	# cell from where they were clicked, which every assertion below would still
	# pass through.
	var view: GridView = _view()

	assert_vector(view.cell_at(Vector2(0.0, 0.0))).is_equal(Vector2i.ZERO)
	assert_vector(view.cell_at(Vector2(float(GridView.CELL_SIZE) - 1.0, 0.0))).is_equal(
		Vector2i.ZERO
	)
	assert_vector(view.cell_at(Vector2(float(GridView.CELL_SIZE), 0.0))).is_equal(Vector2i(1, 0))
	assert_vector(view.cell_at(Vector2(0.0, float(GridView.CELL_SIZE) * 2.0))).is_equal(
		Vector2i(0, 2)
	)


func test_a_click_outside_the_grid_is_no_cell() -> void:
	var view: GridView = _view()
	assert_vector(view.cell_at(Vector2(-4.0, 2.0))).is_equal(GridView.NO_CELL)
	assert_vector(view.cell_at(Vector2(9999.0, 2.0))).is_equal(GridView.NO_CELL)


func test_the_grid_is_drawn_the_size_of_the_bag() -> void:
	var span: Vector2i = GridView.cell_span(_grid())
	assert_int(span.x).is_equal(_grid().get_size().x * GridView.CELL_SIZE + 1)
	assert_int(span.y).is_equal(_grid().get_size().y * GridView.CELL_SIZE + 1)


# --- Clicks move real items ----------------------------------------------------


func test_clicking_a_cell_lifts_the_item_that_is_there() -> void:
	_grid().place(_item(CUIRASS), Vector2i.ZERO)

	_press(Vector2i(1, 1))

	assert_int(_grid().get_count()).is_equal(0)


func test_clicking_twice_moves_an_item_across_the_bag() -> void:
	_grid().place(_item(CUIRASS), Vector2i.ZERO)

	_press(Vector2i.ZERO)
	_press(Vector2i(5, 2))

	assert_object(_grid().item_at(Vector2i(5, 2))).is_not_null()
	assert_object(_grid().item_at(Vector2i.ZERO)).is_null()


func test_a_click_on_an_empty_cell_with_an_empty_hand_does_nothing() -> void:
	_press(Vector2i(4, 4))
	assert_int(_grid().get_count()).is_equal(0)


# --- Through to the actor ------------------------------------------------------


func test_wearing_a_helm_through_the_screen_changes_what_the_actor_resists() -> void:
	# The end of the chain: a click becomes a resistance the damage code reads.
	var combat: Combatant = _player.get_combatant()
	var bare: float = combat.resistances.multiplier_for(DamageType.Kind.SLASH)
	_grid().place(_item(HELM), Vector2i.ZERO)

	_press(Vector2i.ZERO)
	_doll()._gui_input(_click_on_slot(ItemSlot.Slot.HEAD))

	(
		assert_object(_equipment().get_loadout().get_item(ItemSlot.Slot.HEAD))
		. override_failure_message("clicking the head slot did not put the helm on")
		. is_not_null()
	)
	assert_float(combat.resistances.multiplier_for(DamageType.Kind.SLASH)).is_less(bare)


func test_moving_weight_into_the_bag_slows_the_player() -> void:
	assert_float(_player.carried_load_ratio).is_equal_approx(0.0, 0.001)

	_grid().place(_item(CUIRASS), Vector2i.ZERO)
	_press(Vector2i.ZERO)
	_press(Vector2i(4, 0))

	(
		assert_float(_player.carried_load_ratio)
		. override_failure_message("a click moved weight into the bag without the player noticing")
		. is_greater(0.0)
	)


# --- Nothing is ever lost ------------------------------------------------------


func test_closing_while_holding_something_puts_it_back() -> void:
	_grid().place(_item(CUIRASS), Vector2i(2, 0))
	_screen.set_open(true)
	_press(Vector2i(2, 0))
	assert_int(_grid().get_count()).is_equal(0)

	_screen.set_open(false)

	(
		assert_int(_grid().get_count())
		. override_failure_message("closing the bag while holding an item destroyed it")
		. is_equal(1)
	)
	assert_object(_grid().item_at(Vector2i(2, 0))).is_not_null()


func test_a_refused_drop_leaves_the_bag_alone() -> void:
	_grid().place(_item(CUIRASS), Vector2i.ZERO)
	_grid().place(_item(CUIRASS), Vector2i(4, 0))

	_press(Vector2i.ZERO)
	# Straight onto the other one, which cannot take it.
	_press(Vector2i(4, 0))

	assert_int(_grid().get_count()).is_equal(1)
	_screen.set_open(true)
	_screen.set_open(false)
	(
		assert_int(_grid().get_count())
		. override_failure_message("the held item never came back after a refused drop")
		. is_equal(2)
	)


func _click_on_slot(slot: int) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = _doll().slot_rect(slot).get_center()
	return event


func _doll() -> PaperDoll:
	return _screen.get_node("%Doll")


# --- Reading an item ------------------------------------------------------------


func _tooltip() -> ItemTooltip:
	return _screen.get_node("%Tooltip")


func test_picking_an_item_up_shows_where_it_goes_and_what_it_does() -> void:
	# The moment a player clicks an item is the moment they want to know what it
	# is for, and clicking is what picks it up.
	var helm: ItemInstance = _item(HELM)
	_grid().place(helm, Vector2i.ZERO)
	_screen.set_open(true)
	_press(Vector2i.ZERO)
	_screen._update_tooltip()

	assert_object(_tooltip().get_item()).is_same(helm)
	assert_array(_tooltip().get_lines()).contains(["Worn on the head"])
	assert_bool(_tooltip().get_box().has_area()).is_true()


func test_pointing_at_an_item_in_the_bag_describes_it() -> void:
	var cuirass: ItemInstance = _item(CUIRASS)
	_grid().place(cuirass, Vector2i(2, 1))
	_screen.set_open(true)

	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(2.5, 1.5) * float(GridView.CELL_SIZE)
	_view()._gui_input(motion)
	_screen._update_tooltip()

	assert_object(_tooltip().get_item()).is_same(cuirass)
	assert_array(_tooltip().get_lines()).contains(["Worn on the chest"])


func test_the_description_stays_on_the_screen() -> void:
	var cuirass: ItemInstance = _item(CUIRASS)
	_grid().place(cuirass, Vector2i(0, 0))
	_screen.set_open(true)
	_tooltip().show_item(cuirass, Rect2(Vector2(940.0, 520.0), Vector2(16.0, 16.0)))

	var screen: Rect2 = Rect2(Vector2.ZERO, _tooltip().size)
	assert_bool(screen.encloses(_tooltip().get_box())).is_true()


func test_nothing_under_the_pointer_describes_nothing() -> void:
	_screen.set_open(true)
	_screen._update_tooltip()
	assert_object(_tooltip().get_item()).is_null()
