extends GdUnitTestSuite
## Dropping out of the pack: the item in hand, or the one under the pointer, is let go of and
## reported for the floor to lay at the delver's feet; with nothing chosen, nothing goes.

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


# --- Dropping --------------------------------------------------------------------


func test_the_item_in_hand_is_dropped_out_of_the_pack() -> void:
	_grid().place(_item(HELM), Vector2i(0, 0))
	_equipment().refresh()
	_press(Vector2i(0, 0))
	var dropped: Array[ItemInstance] = []
	_screen.item_dropped.connect(func(item: ItemInstance) -> void: dropped.append(item))
	var item: ItemInstance = _screen.drop_item()
	assert_object(item).is_not_null()
	assert_array(dropped).contains_exactly([item])
	assert_int(_grid().get_count()).is_equal(0)


func test_dropping_with_nothing_in_hand_or_under_the_pointer_drops_nothing() -> void:
	_grid().place(_item(HELM), Vector2i(0, 0))
	_equipment().refresh()
	assert_object(_screen.drop_item()).is_null()
	assert_int(_grid().get_count()).is_equal(1)
