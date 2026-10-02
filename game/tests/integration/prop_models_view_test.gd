extends GdUnitTestSuite
## Furniture in the 3D view drawn as models: in place of its picture, swapping model when
## its picture changes, with its flames burning on it, and kept to the darkness like stone.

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


func _settle(frames: int = 4) -> void:
	for i in frames:
		await get_tree().process_frame


func _view() -> WorldView:
	return WorldView.find(_level)


func _built() -> FloorBuilder.Built:
	return _level.get("_built")


func _player() -> Player:
	return _level.get_node("Player")


## Stands the player [param offset] from [param thing], so it is near, lit and in view.
func _stand_by(thing: Node2D, offset: Vector2 = Vector2(0.0, 56.0)) -> void:
	_player().global_position = thing.global_position + offset
	await _settle(6)


## The models [param thing]'s cards are showing, by the kind of each.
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


func _first_container(id: StringName) -> LootCrate:
	for container in _built().containers:
		if container.definition != null and container.definition.id == id:
			return container
	return null


func test_a_statue_is_drawn_as_its_model_and_not_as_a_picture() -> void:
	await _settle()
	var statue: Sprite2D = null
	for prop in _built().props:
		if prop.region_rect == Rect2(PropPainter.region_of(&"statue")):
			statue = prop
			break
	assert_object(statue).is_not_null()
	await _stand_by(statue)
	var shown: Dictionary = _models_of(statue)
	assert_bool(shown.has(PropModels.model_of(&"statue").mesh)).is_true()
	var card: CardView = _view().card_of(statue)
	for child in card.get_children():
		if child.name.begins_with("Layer"):
			assert_bool((child as MeshInstance3D).visible).is_false()
	# Upright where the statue stands, whatever the cards lean.
	var model: MeshInstance3D = shown[PropModels.model_of(&"statue").mesh]
	assert_vector(model.global_basis.get_euler()).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.001)
	var feet: Vector3 = WorldSpace.to_view(statue.global_position)
	assert_vector(model.global_position).is_equal_approx(feet, Vector3.ONE * 0.01)


func test_a_banner_hangs_on_its_wall_facing_the_room() -> void:
	await _settle()
	var banner: Sprite2D = null
	for prop in _built().props:
		if prop.region_rect == Rect2(PropPainter.region_of(&"banner")):
			banner = prop
			break
	assert_object(banner).is_not_null()
	await _stand_by(banner, Vector2(0.0, 96.0))
	var model: MeshInstance3D = _models_of(banner)[PropModels.model_of(&"banner").mesh]
	var card: CardView = _view().card_of(banner)
	var face: Array = WallFaces.nearest(card.walls, banner.global_position)
	assert_array(face).is_not_empty()
	# Against the face, its front looking out of it into the room.
	var looks: Vector3 = Vector3(face[1].x, 0.0, face[1].y)
	assert_vector(model.global_basis.z.normalized()).is_equal_approx(looks, Vector3.ONE * 0.01)
	var against: Vector3 = WorldSpace.to_view(face[0])
	assert_vector(model.global_position).is_equal_approx(against, Vector3.ONE * 0.01)


func test_every_corridor_sconce_hangs_on_a_wall_as_far_off_it_as_its_model_holds_a_torch() -> void:
	await _settle()
	var walls: Array[Rect2] = _view().card_of(_player()).walls
	assert_array(walls).is_not_empty()
	var hung: int = 0
	for torch in _built().torches:
		if not torch is WallSconce:
			continue
		var face: Array = WallFaces.nearest(walls, torch.global_position)
		assert_array(face).is_not_empty()
		var off: float = torch.global_position.distance_to(face[0])
		assert_float(WorldSpace.metres(off)).is_equal_approx(HungModels.SCONCE_REACH, 0.05)
		hung += 1
	assert_int(hung).is_greater(0)


func test_a_card_s_torch_in_hand_is_a_model_burning_at_its_tip_in_front_of_the_body() -> void:
	await _settle()
	var player: Player = _player()
	# Drawn as a card, as a character without a model is: the delver's model holds its own
	# torch (`character_models_view_test.gd`).
	player.find_child("Sheet", true, false).remove_meta(CharacterArt.CHARACTER)
	player.facing = Facing.Direction.SOUTH
	await _settle()
	var torch: PropModels.PropModel = PropModels.model_of(&"pitch_torch")
	var shown: Dictionary = _models_of(player)
	assert_bool(shown.has(torch.mesh)).is_true()
	var model: MeshInstance3D = shown[torch.mesh]
	# Upright, scaled to the card the delver is drawn on, and nearer the camera than the
	# body's picture is drawn.
	var size: Vector3 = model.global_basis.get_scale()
	assert_float(size.y).is_greater(1.0)
	var feet: Vector3 = WorldSpace.to_view(player.global_position)
	assert_float(model.global_position.z).is_greater(feet.z)
	# Its flame burns at its tip.
	var tip: Vector3 = model.global_transform * torch.flames[0]
	var burning: bool = false
	for child in _view().card_of(player).get_children():
		var quad: MeshInstance3D = child as MeshInstance3D
		if quad == null or not quad.visible or quad.material_override != WorldMaterials.flame():
			continue
		var anchor: Vector4 = quad.get_instance_shader_parameter(&"anchor")
		if tip.distance_to(Vector3(anchor.x, anchor.y, anchor.z)) < 0.01:
			burning = true
	assert_bool(burning).is_true()


func test_a_crate_s_model_breaks_open_when_its_picture_does() -> void:
	await _settle()
	var crate: LootCrate = _first_container(&"crate")
	assert_object(crate).is_not_null()
	await _stand_by(crate)
	assert_bool(crate.is_visible_in_tree()).is_true()
	assert_bool(_models_of(crate).has(PropModels.model_of(&"crate").mesh)).is_true()

	crate.interact(_player())
	await _settle()
	var shown: Dictionary = _models_of(crate)
	assert_bool(shown.has(PropModels.model_of(&"crate_broken").mesh)).is_true()
	assert_bool(shown.has(PropModels.model_of(&"crate").mesh)).is_false()


func test_lit_candles_burn_on_their_model() -> void:
	await _settle()
	var candles: LightableProp = null
	for lightable in _built().lightables:
		if lightable.definition.id == &"candelabra":
			candles = lightable
			break
	assert_object(candles).is_not_null()
	await _stand_by(candles)
	assert_bool(candles.interact(_player())).is_true()
	assert_bool(candles.is_lit()).is_true()
	await _settle()

	var card: CardView = _view().card_of(candles)
	var model: MeshInstance3D = _models_of(candles)[PropModels.model_of(&"candelabra").mesh]
	var seats: Array[Vector3] = []
	for flame in PropModels.model_of(&"candelabra").flames:
		seats.append(model.global_transform * flame)
	var burning: int = 0
	for child in card.get_children():
		var quad: MeshInstance3D = child as MeshInstance3D
		if quad == null or not quad.visible or quad.material_override != WorldMaterials.flame():
			continue
		burning += 1
		var anchor: Vector4 = quad.get_instance_shader_parameter(&"anchor")
		var nearest: float = INF
		for seat in seats:
			nearest = minf(nearest, seat.distance_to(Vector3(anchor.x, anchor.y, anchor.z)))
		assert_float(nearest).is_less(0.01)
	assert_int(burning).is_equal(seats.size())


func test_a_brazier_s_coals_glow_while_it_burns_and_go_dark_when_it_is_put_out() -> void:
	await _settle()
	var brazier: Torch = null
	for torch in _built().torches:
		if torch.fixture == &"brazier" and torch.lit:
			brazier = torch
			break
	assert_object(brazier).is_not_null()
	await _stand_by(brazier, Vector2(0.0, 72.0))
	var model: PropModels.PropModel = PropModels.model_of(&"brazier")
	var node: MeshInstance3D = _models_of(brazier)[model.mesh]
	var coals: int = model.embers[0]
	var glowing: ShaderMaterial = node.get_surface_override_material(coals)
	assert_float(glowing.get_shader_parameter("glow_energy")).is_greater(0.0)

	brazier.lit = false
	await _settle()
	var cold: ShaderMaterial = node.get_surface_override_material(coals)
	assert_float(cold.get_shader_parameter("glow_energy")).is_equal(0.0)


func test_models_are_dark_where_the_player_cannot_see_never_cut_away_and_cast_no_shadow() -> void:
	await _settle()
	var crate: LootCrate = _first_container(&"crate")
	await _stand_by(crate)
	var models: Dictionary = _models_of(crate)
	assert_int(models.size()).is_greater(0)
	for model: MeshInstance3D in models.values():
		for surface in model.mesh.get_surface_count():
			var material: ShaderMaterial = model.get_surface_override_material(surface)
			assert_object(material).is_not_null()
			# The prop shader is the stone's surface, lit more softly: the same mask.
			assert_str(material.shader.resource_path).is_equal(WorldMaterials.PROP_SHADER)
			assert_str(material.shader.code).contains(WorldMaterials.SURFACE_BODY)
			var body: ShaderInclude = load(WorldMaterials.SURFACE_BODY) as ShaderInclude
			assert_str(body.code).contains("vision_of_surface")
			assert_bool(material.get_shader_parameter("cut_away")).is_false()
		# A prop blocks no light in the game, so it darkens none of the floor in the picture.
		assert_int(model.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
