extends GdUnitTestSuite
## What lies on the floor in the 3D view, drawn as models: loot and gold in place of their
## pictures, and the remains of the dead, each blacked out where the player cannot see.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const GROUND_ITEM_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const GOLD_SCENE: String = "res://src/scenes/items/gold_pile.tscn"

var _level: Node2D = null


func before_test() -> void:
	WorldView.forced = 1
	RunState.reset()
	RunState.start_run(1234)
	_level = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(_level)


func after_test() -> void:
	WorldView.forced = -1
	RunState.reset()


func _settle(frames: int = 6) -> void:
	for i in frames:
		await get_tree().process_frame


func _view() -> WorldView:
	return WorldView.find(_level)


func _player() -> Player:
	return _level.get_node("Player")


## Drops [param id] on the floor beside the player, where their torch lights it.
func _drop(id: StringName) -> GroundItem:
	var ground: GroundItem = load(GROUND_ITEM_SCENE).instantiate()
	ground.setup(ItemInstance.new(Profile.get_catalogue().find_definition(id)))
	_player().get_parent().add_child(ground)
	ground.global_position = _player().global_position + Vector2(40.0, 24.0)
	return ground


## The models [param thing]'s card is showing, by mesh.
func _models_of(thing: Node2D) -> Dictionary:
	var shown: Dictionary = {}
	var card: CardView = _view().card_of(thing)
	if card == null:
		return shown
	for child in card.get_children():
		var model: MeshInstance3D = child as MeshInstance3D
		if model != null and model.name.begins_with("Model") and model.is_visible_in_tree():
			shown[model.mesh] = model
	return shown


## Whether [param thing]'s card holds any picture up as a card.
func _shows_a_card(thing: Node2D) -> bool:
	for child in _view().card_of(thing).get_children():
		var quad: MeshInstance3D = child as MeshInstance3D
		if quad != null and quad.name.begins_with("Layer") and quad.visible:
			return true
	return false


func _lit_torch() -> void:
	if not _player().get_torch().lit:
		_player().toggle_torch()


func test_a_dropped_sword_lies_on_the_floor_as_the_sword_it_is() -> void:
	await _settle()
	_lit_torch()
	var ground: GroundItem = _drop(&"iron_sword")
	await _settle(8)
	assert_bool(ground.is_visible_in_tree()).is_true()
	var sword: PropModels.PropModel = PropModels.model_of(&"iron_sword")
	var shown: Dictionary = _models_of(ground)
	assert_bool(shown.has(sword.mesh)).is_true()
	assert_bool(_shows_a_card(ground)).is_false()
	var model: MeshInstance3D = shown[sword.mesh]
	# On its back: its length runs along the floor and its flat faces the ceiling.
	assert_float(absf(model.global_basis.y.normalized().y)).is_less(0.01)
	assert_float(model.global_basis.z.normalized().y).is_greater(0.99)
	var feet: Vector3 = WorldSpace.to_view(ground.global_position)
	(
		assert_float(
			Vector2(model.global_position.x - feet.x, model.global_position.z - feet.z).length()
		)
		. is_less(1.0)
	)
	var lowest: float = (model.global_transform * model.mesh.get_aabb()).position.y
	assert_float(lowest).is_equal_approx(0.0, 0.01)


func test_armour_and_trophies_lie_as_models_of_their_own() -> void:
	await _settle()
	_lit_torch()
	for id: StringName in [&"knight_helm", &"archer_boots", &"rattler_skull", &"healing_draught"]:
		var ground: GroundItem = _drop(id)
		await _settle(6)
		var shown: Dictionary = _models_of(ground)
		(
			assert_bool(shown.has(PropModels.model_of(id).mesh))
			. override_failure_message("%s is not lying as its model" % id)
			. is_true()
		)
		ground.queue_free()
		await _settle(2)


func test_gold_lies_as_a_heap_of_coins() -> void:
	await _settle()
	_lit_torch()
	var pile: GoldPile = load(GOLD_SCENE).instantiate()
	pile.setup(12)
	_player().get_parent().add_child(pile)
	pile.global_position = _player().global_position + Vector2(-40.0, 24.0)
	await _settle(8)
	assert_bool(_models_of(pile).has(PropModels.model_of(&"gold").mesh)).is_true()
	assert_bool(_shows_a_card(pile)).is_false()


func test_loot_in_the_dark_is_not_drawn_at_all() -> void:
	await _settle()
	var ground: GroundItem = _drop(&"iron_sword")
	# Carried far off into the dark, out of the player's sight.
	ground.global_position = _player().global_position + Vector2(4000.0, 4000.0)
	await _settle(8)
	assert_bool(ground.is_visible_in_tree()).is_false()
	var card: CardView = _view().card_of(ground)
	assert_bool(card == null or not card.is_visible_in_tree()).is_true()


func test_the_dead_of_a_floor_lie_as_models() -> void:
	await _settle()
	var dressing: DressingView = _view().get_node("Architecture/Dressing")
	assert_int(dressing.remains_count()).is_greater(0)
	var modelled: int = 0
	for child in dressing.get_children():
		var lying: MeshInstance3D = child as MeshInstance3D
		if lying == null or not lying.name.begins_with("Remains"):
			continue
		assert_int(lying.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		for kind: StringName in RemainsModels.KINDS:
			if lying.mesh == PropModels.model_of(kind).mesh:
				modelled += 1
	assert_int(modelled).is_equal(dressing.remains_count())


func test_a_trap_lies_as_its_plate_and_snaps_shut_when_it_does() -> void:
	await _settle()
	_lit_torch()
	var built: FloorBuilder.Built = _level.get("_built")
	assert_array(built.traps).is_not_empty()
	var trap: Trap = built.traps[0]
	# Back from it, clear of its plate, so standing there does not set it off.
	_player().global_position = trap.global_position + Vector2(0.0, 140.0)
	await _settle(8)
	assert_bool(trap.is_visible_in_tree()).is_true()
	assert_bool(trap.is_armed()).is_true()
	assert_bool(_models_of(trap).has(PropModels.model_of(&"trap_armed").mesh)).is_true()
	assert_bool(_shows_a_card(trap)).is_false()
	trap.spring(null)
	await _settle(4)
	var shown: Dictionary = _models_of(trap)
	assert_bool(shown.has(PropModels.model_of(&"trap_spent").mesh)).is_true()
	assert_bool(shown.has(PropModels.model_of(&"trap_armed").mesh)).is_false()


func test_the_gate_s_veil_burns_only_while_the_gate_stands_open() -> void:
	await _settle()
	var built: FloorBuilder.Built = _level.get("_built")
	var gate: ExtractionPoint = built.extraction
	_player().global_position = gate.global_position + Vector2(0.0, 120.0)
	await _settle(8)
	var model: MeshInstance3D = _models_of(gate).get(PropModels.model_of(&"portal").mesh)
	assert_object(model).is_not_null()
	assert_bool(_shows_a_card(gate)).is_false()
	var veil: int = PropModels.model_of(&"portal").embers[0]
	var burning: ShaderMaterial = model.get_surface_override_material(veil)
	assert_object(burning.get_shader_parameter("glow")).is_equal(FixtureModels.VEIL_GLOW)

	gate.open = false
	gate.get_node("Visual").queue_redraw()
	await _settle(4)
	var dark: ShaderMaterial = model.get_surface_override_material(veil)
	assert_object(dark.get_shader_parameter("glow")).is_equal(Color.BLACK)
