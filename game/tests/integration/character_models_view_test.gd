extends GdUnitTestSuite
## The cast in the 3D view drawn as their models: in place of their sheets, holding what they
## hold rather than standing its picture beside them, with a carried torch's flame burning on
## the model's torch, and hidden whenever the thing hides itself.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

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


func _character_of(card: CardView) -> CharacterView:
	for child in card.get_children():
		if child is CharacterView:
			return child
	return null


## The pictures [param card] is holding up as cards, by the texture each is cut from.
func _shown_cards(card: CardView) -> Array[Texture2D]:
	var shown: Array[Texture2D] = []
	for child in card.get_children():
		var quad: MeshInstance3D = child as MeshInstance3D
		if quad == null or not quad.name.begins_with("Layer") or not quad.visible:
			continue
		var material: ShaderMaterial = quad.material_override as ShaderMaterial
		if material != null and material.get_shader_parameter("albedo_map") != null:
			shown.append(material.get_shader_parameter("albedo_map"))
	return shown


func test_the_delver_is_drawn_as_its_model_where_it_stands_and_not_as_its_sheet() -> void:
	await _settle()
	var card: CardView = _view().card_of(_player())
	var character: CharacterView = _character_of(card)
	assert_object(character).is_not_null()
	assert_bool(character.is_visible_in_tree()).is_true()
	assert_str(character.get_id()).is_equal("player")
	var feet: Vector3 = WorldSpace.to_view(_player().global_position)
	assert_vector(character.global_position).is_equal_approx(feet, Vector3.ONE * 0.05)
	# Not one card is cut from the delver's sheet.
	var sheet: AnimatedSprite2D = _player().find_child("Sheet", true, false)
	var frame: Texture2D = sheet.sprite_frames.get_frame_texture(sheet.animation, sheet.frame)
	var albedo: Texture2D = CardView.resolve(frame)[0]
	assert_bool(_shown_cards(card).has(albedo)).is_false()


func test_a_carried_torch_is_held_by_the_model_and_burns_on_its_head() -> void:
	await _settle()
	if not _player().get_torch().lit:
		_player().toggle_torch()
	await _settle()
	var card: CardView = _view().card_of(_player())
	var character: CharacterView = _character_of(card)
	assert_str(character.held_at(CharacterView.LEFT)).is_equal(String(_player().light_item.id))
	# The torch's own picture is not stood up beside it.
	assert_bool(_shown_cards(card).has(ItemArt.texture())).is_false()
	# The 2D world's flame burns where the model's torch head is.
	var fires: Array[Array] = character.fires()
	assert_int(fires.size()).is_equal(1)
	var burning: bool = false
	for child in card.get_children():
		var quad: MeshInstance3D = child as MeshInstance3D
		if quad == null or not quad.visible or quad.material_override != WorldMaterials.flame():
			continue
		var anchor: Vector4 = quad.get_instance_shader_parameter(&"anchor")
		if Vector3(anchor.x, anchor.y, anchor.z).distance_to(fires[0][0]) < 0.01:
			burning = true
	assert_bool(burning).is_true()


func test_the_weapon_in_hand_is_the_one_equipped() -> void:
	await _settle()
	var weapon: WeaponItem = _player().weapon
	var character: CharacterView = _character_of(_view().card_of(_player()))
	if weapon != null and HeldModels.builds(weapon.id):
		assert_str(character.held_at(CharacterView.RIGHT)).is_equal(String(weapon.id))
	else:
		assert_str(character.held_at(CharacterView.RIGHT)).is_equal("")


func test_a_creature_is_drawn_as_its_model_in_sight_and_not_at_all_out_of_it() -> void:
	await _settle()
	var built: FloorBuilder.Built = _level.get("_built")
	var creature: Enemy = null
	for enemy in built.enemies:
		if enemy.definition != null and CharacterModels.has_model(enemy.definition.id):
			creature = enemy
			break
	assert_object(creature).is_not_null()
	var entrance: Vector2 = _player().global_position
	if not _player().get_torch().lit:
		_player().toggle_torch()
	_player().global_position = creature.global_position + Vector2(0.0, 56.0)
	await _settle(8)
	assert_bool(creature.is_visible_in_tree()).is_true()
	var character: CharacterView = _character_of(_view().card_of(creature))
	assert_object(character).is_not_null()
	assert_bool(character.is_visible_in_tree()).is_true()
	assert_str(character.get_id()).is_equal(String(creature.definition.id))
	# Out of sight it hides itself, and its model goes with it.
	_player().global_position = entrance
	await _settle(8)
	assert_bool(creature.is_visible_in_tree()).is_false()
	assert_bool(character.is_visible_in_tree()).is_false()
