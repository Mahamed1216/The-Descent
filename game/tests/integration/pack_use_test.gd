extends GdUnitTestSuite
## Using what is in the pack from the pack itself: E on a draught drinks it, the right
## button asks first and puts gear on and takes it off, a number key puts a kind on the
## belt, and a rope is climbed with the pack shut. And room on the screen for all of it.

const SCREEN_SCENE: String = "res://src/scenes/ui/inventory_screen.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const HELM: String = "res://src/resources/items/armour/knight_helm.tres"
const DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"
const ROPE: String = "res://src/resources/items/supplies/climbing_rope.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"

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
	# Begin with the bag empty: the draught lent for the run would be one more thing in it.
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


func _doll() -> PaperDoll:
	return _screen.get_node("%Doll")


func _item(path: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(path))
	item.set_condition(1.0)
	return item


## Points at [param cell] of the bag, as the mouse would.
func _hover(cell: Vector2i) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = (Vector2(cell) + Vector2(0.5, 0.5)) * float(GridView.CELL_SIZE)
	_view()._gui_input(motion)


func _hover_off_the_bag() -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(-10.0, -10.0)
	_view()._gui_input(motion)


func _hurt() -> float:
	var health: HealthPool = _player.get_combatant().get_health()
	health.apply(DamagePacket.new(60.0, DamageType.Kind.BLUNT, 0.0))
	return health.get_current()


func test_e_on_a_draught_in_the_pack_drinks_it() -> void:
	# Playtesting found a draught in the pack could not be used at all.
	var hurt: float = _hurt()
	_grid().place(_item(DRAUGHT), Vector2i(3, 2))
	_screen.set_open(true)
	_hover(Vector2i(3, 2))
	_screen.act_on_hovered(false)
	assert_int(_grid().get_count()).is_equal(0)
	assert_float(_player.get_combatant().get_health().get_current()).is_greater(hurt)


func test_the_right_button_asks_before_a_draught_is_drunk() -> void:
	_hurt()
	_grid().place(_item(DRAUGHT), Vector2i(3, 2))
	_screen.set_open(true)
	_hover(Vector2i(3, 2))
	_screen.act_on_hovered(true)
	assert_bool(_screen.is_asking()).is_true()
	_screen.answer(false)
	assert_int(_grid().get_count()).is_equal(1)

	_screen.act_on_hovered(true)
	_screen.answer(true)
	assert_bool(_screen.is_asking()).is_false()
	assert_int(_grid().get_count()).is_equal(0)


func test_the_right_button_puts_gear_on_and_takes_it_off() -> void:
	_grid().place(_item(HELM), Vector2i.ZERO)
	_screen.set_open(true)
	_hover(Vector2i.ZERO)
	_screen.act_on_hovered(true)
	assert_object(_equipment().get_loadout().get_item(ItemSlot.Slot.HEAD)).is_not_null()
	assert_int(_grid().get_count()).is_equal(0)

	_hover_off_the_bag()
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = _doll().slot_rect(ItemSlot.Slot.HEAD).get_center()
	_doll()._gui_input(motion)
	_screen.act_on_hovered(true)
	assert_object(_equipment().get_loadout().get_item(ItemSlot.Slot.HEAD)).is_null()
	assert_int(_grid().get_count()).is_equal(1)


func test_a_number_key_on_a_draught_puts_that_kind_on_the_belt() -> void:
	_grid().place(_item(DRAUGHT), Vector2i(3, 2))
	_screen.set_open(true)
	_hover(Vector2i(3, 2))
	assert_bool(_screen.assign_hovered_to_belt(2)).is_true()
	assert_str(String(Settings.data.belt[2])).is_equal("healing_draught")
	# Moved there rather than on two slots at once.
	assert_str(String(Settings.data.belt[0])).is_empty()

	# A sword is not something a belt holds.
	_grid().place(_item(SWORD), Vector2i.ZERO)
	_hover(Vector2i.ZERO)
	assert_bool(_screen.assign_hovered_to_belt(1)).is_false()


func test_using_a_rope_from_the_pack_shuts_it_and_starts_the_climb() -> void:
	_grid().place(_item(ROPE), Vector2i.ZERO)
	_screen.set_open(true)
	_hover(Vector2i.ZERO)
	_screen.act_on_hovered(false)
	assert_bool(_player.get_supplies().is_climbing()).is_true()
	assert_bool(_screen.is_open()).is_false()


func test_every_slot_has_a_box_on_the_doll_that_holds_whatever_goes_in_it() -> void:
	for slot in ItemSlot.all():
		assert_bool(PaperDoll.BOXES.has(slot)).override_failure_message(str(slot)).is_true()
		assert_str(PaperDoll.title_of(slot)).is_not_empty()
	for base in Profile.get_catalogue().definitions:
		if base == null or not base.is_wearable():
			continue
		var box: Rect2 = PaperDoll.BOXES[base.slot]
		var icon: Vector2 = Vector2(ItemPainter.region_of(base.id).size)
		(
			assert_bool(icon.x <= box.size.x and icon.y <= box.size.y)
			. override_failure_message("%s does not fit its box on the doll" % base.id)
			. is_true()
		)


func test_every_part_of_the_pack_has_its_own_room_on_the_screen() -> void:
	_screen.set_open(true)
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(960.0, 540.0))
	var parts: Array[Control] = [
		_doll(),
		_view(),
		_screen.get_node("%Belt"),
		_screen.get_node("%Stats"),
		_screen.get_node("%SlotName"),
		_screen.get_node("%Held"),
		_screen.get_node("%Message"),
		_screen.get_node("%Hint"),
	]
	for part in parts:
		assert_bool(screen.encloses(part.get_rect())).override_failure_message(part.name).is_true()
	for first in parts.size():
		for second in range(first + 1, parts.size()):
			(
				assert_bool(parts[first].get_rect().intersects(parts[second].get_rect()))
				. override_failure_message(
					"%s overlaps %s" % [parts[first].name, parts[second].name]
				)
				. is_false()
			)
	var hint: PixelLabel = _screen.get_node("%Hint")
	assert_int(PixelText.width_of(hint.text)).is_less_equal(int(960.0 - hint.position.x - 16.0))
