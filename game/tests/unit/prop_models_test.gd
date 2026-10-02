extends GdUnitTestSuite
## The furniture's models: solid, facing out, standing where their pictures stood, as wide
## as what the game says they block, with a model for every state the 2D world can show,
## and their fires burning where the game's light burns.

const PROPS: String = "res://src/resources/props"

## Props whose footprint is their whole body, so the model should be about as wide.
const BODIED: Array[StringName] = [
	&"crate",
	&"barrel",
	&"sarcophagus",
	&"tomb",
	&"statue",
	&"weapon_rack",
	&"armour_stand",
	&"weapon_table",
	&"bone_shelf",
	&"potion_shelf",
	&"barricade",
	&"alchemy_table",
	&"still",
]

## What hangs on walls.
const HUNG: Array[StringName] = [&"banner", &"chain", &"shield", &"cage", &"sconce"]


func _definition(id: StringName) -> PropDefinition:
	return load("%s/%s.tres" % [PROPS, id]) as PropDefinition


## Every corner of [param model], across every surface.
func _corners(model: PropModels.PropModel) -> PackedVector3Array:
	var corners: PackedVector3Array = PackedVector3Array()
	for surface in model.mesh.get_surface_count():
		var arrays: Array = model.mesh.surface_get_arrays(surface)
		corners.append_array(arrays[Mesh.ARRAY_VERTEX])
	return corners


func _bounds(model: PropModels.PropModel) -> AABB:
	var corners: PackedVector3Array = _corners(model)
	var bounds: AABB = AABB(corners[0], Vector3.ZERO)
	for corner in corners:
		bounds = bounds.expand(corner)
	return bounds


func test_every_kind_builds_a_solid_model_with_a_finish_for_each_surface() -> void:
	for kind in PropModels.all_kinds():
		var model: PropModels.PropModel = PropModels.model_of(kind)
		assert_object(model).is_not_null()
		var surfaces: int = model.mesh.get_surface_count()
		assert_int(surfaces).override_failure_message("%s has no mesh" % kind).is_greater(0)
		assert_int(model.finishes.size()).is_equal(surfaces)
		assert_int(model.tints.size()).is_equal(surfaces)
		for surface in surfaces:
			var vertices: PackedVector3Array = model.mesh.surface_get_arrays(surface)[
				Mesh.ARRAY_VERTEX
			]
			assert_int(vertices.size() % 3).is_equal(0)
			assert_int(vertices.size()).is_greater(0)


func test_every_face_of_every_model_faces_out() -> void:
	# Godot draws the clockwise side as the front, which is the side a triangle's cross
	# product points away from. A face turned in is a hole in the model from outside.
	var inward: PackedStringArray = PackedStringArray()
	for kind in PropModels.all_kinds():
		var model: PropModels.PropModel = PropModels.model_of(kind)
		for surface in model.mesh.get_surface_count():
			var arrays: Array = model.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for first in range(0, vertices.size(), 3):
				var face: Vector3 = (vertices[first + 1] - vertices[first]).cross(
					vertices[first + 2] - vertices[first]
				)
				var outward: Vector3 = normals[first] + normals[first + 1] + normals[first + 2]
				if face.dot(outward) > 0.0:
					inward.append("%s surface %d triangle %d" % [kind, surface, first / 3])
	assert_array(inward).override_failure_message(", ".join(inward.slice(0, 5))).is_empty()


func test_every_finish_is_one_the_world_paints() -> void:
	for kind in PropModels.all_kinds():
		for finish in PropModels.model_of(kind).finishes:
			assert_bool(MaterialPainter.METRES.has(finish)).is_true()
			assert_bool(WorldMaterials.FINISH.has(finish)).is_true()
			var albedo: String = "%s/%s_albedo.png" % [WorldMaterials.TEXTURE_DIR, finish]
			(
				assert_bool(FileAccess.file_exists(albedo))
				. override_failure_message("%s is not painted; run paint_materials.gd" % finish)
				. is_true()
			)


func test_a_prop_stands_on_the_floor_behind_its_anchor_as_wide_as_it_blocks() -> void:
	for id in BODIED:
		var bounds: AABB = _bounds(PropModels.model_of(id))
		# On the floor, not sunk into it or floating over it.
		(
			assert_float(bounds.position.y)
			. override_failure_message("%s is not on the floor: %.3f" % [id, bounds.position.y])
			. is_between(-0.001, 0.02)
		)
		# The anchor is the front of what it blocks; the model reaches back from it.
		assert_float(bounds.end.z).override_failure_message("%s stands forward" % id).is_less(0.06)
		assert_float(bounds.position.z).is_less(-0.3)
		var blocks: float = WorldSpace.metres(_definition(id).footprint.size.x)
		(
			assert_float(bounds.size.x / blocks)
			. override_failure_message(
				"%s is %.2f m across for %.2f m" % [id, bounds.size.x, blocks]
			)
			. is_between(0.75, 1.1)
		)


func test_every_state_a_modelled_prop_can_be_left_in_has_a_model() -> void:
	# The model swaps when the picture does. A crate broken open with no broken model would
	# go back to being a picture of a broken crate in a room of solid furniture.
	var folder: DirAccess = DirAccess.open(PROPS)
	for file in folder.get_files():
		if not file.ends_with(".tres"):
			continue
		var definition: PropDefinition = load("%s/%s" % [PROPS, file]) as PropDefinition
		if PropModels.has_model(definition.id) and definition.spent_art != &"":
			assert_bool(PropModels.has_model(definition.spent_art)).is_true()
	assert_bool(PropModels.has_model(&"urn_spent")).is_true()


func test_candle_flames_burn_where_their_definitions_and_their_lights_say() -> void:
	var pairs: Array = [
		[&"candelabra", PropModels.CANDELABRA_FLAMES, PropModels.CANDELABRA_DEPTH],
		[&"candles", PropModels.CANDLE_FLAMES, PropModels.CANDLES_DEPTH],
	]
	for pair: Array in pairs:
		var definition: PropDefinition = _definition(pair[0])
		var flames: Array[Vector2] = []
		flames.assign(pair[1])
		assert_array(definition.flames).is_equal(flames)
		var model: PropModels.PropModel = PropModels.model_of(pair[0])
		assert_int(model.flames.size()).is_equal(flames.size())
		var lowest: float = INF
		var highest: float = -INF
		for index in flames.size():
			var burns: Vector3 = PropModels.flame_point(flames[index], pair[2])
			assert_vector(model.flames[index]).is_equal_approx(burns, Vector3.ONE * 0.001)
			lowest = minf(lowest, burns.y)
			highest = maxf(highest, burns.y)
		# The light the 3D view burns for them stands among the flames.
		var light: float = WorldSpace.metres(definition.flame_height())
		assert_float(light).is_between(lowest, highest)


func test_a_brazier_s_fire_burns_in_its_bowl_just_under_its_light() -> void:
	var model: PropModels.PropModel = PropModels.model_of(&"brazier")
	assert_int(model.flames.size()).is_equal(1)
	# Its coals glow while it burns; nothing else on a floor glows.
	assert_int(model.embers.size()).is_equal(1)
	assert_array(PropModels.model_of(&"candelabra").embers).is_empty()
	var fire: Vector3 = model.flames[0]
	assert_float(fire.y).is_between(1.0, LightView.BRAZIER_HEIGHT)
	assert_float(Vector2(fire.x, fire.z).length()).is_less(0.05)
	var bounds: AABB = _bounds(model)
	# The bowl's rim is round the fire, below the light.
	assert_float(bounds.end.y).is_between(fire.y, LightView.BRAZIER_HEIGHT)


func test_a_model_is_built_once_and_shared_and_only_for_its_kinds() -> void:
	assert_object(PropModels.model_of(&"crate")).is_same(PropModels.model_of(&"crate"))
	assert_object(PropModels.model_of(&"web_corner")).is_null()
	assert_bool(PropModels.has_model(&"statue")).is_true()
	assert_bool(PropModels.has_model(&"banner")).is_true()
	# Remains lie on the floor as models; webs, thin and seen through, as they were painted.
	assert_bool(PropModels.has_model(&"bones")).is_true()
	assert_bool(PropModels.has_model(&"web_strand")).is_false()


func test_what_hangs_on_a_wall_hangs_in_front_of_it_off_the_floor() -> void:
	for id in HUNG:
		var model: PropModels.PropModel = PropModels.model_of(id)
		assert_bool(model.hung).override_failure_message("%s does not hang" % id).is_true()
		var bounds: AABB = _bounds(model)
		# Its back against the face of the wall, nothing of it inside the stone.
		(
			assert_float(bounds.position.z)
			. override_failure_message("%s is in the wall" % id)
			. is_greater(-0.001)
		)
		(
			assert_float(bounds.position.y)
			. override_failure_message("%s stands on the floor" % id)
			. is_greater(0.8)
		)
		assert_float(bounds.end.y).is_less(Architecture.WALL_HEIGHT)
	for id in BODIED:
		assert_bool(PropModels.model_of(id).hung).is_false()


func test_what_is_held_stands_on_its_foot_as_tall_as_it_says() -> void:
	# A held model is scaled to the hand from its height, so the height has to be true.
	for id in HeldModels.KINDS:
		var model: PropModels.PropModel = PropModels.model_of(id)
		assert_bool(model.held).is_true()
		var bounds: AABB = _bounds(model)
		assert_float(bounds.position.y).is_between(-0.001, 0.01)
		(
			assert_float(bounds.end.y)
			. override_failure_message(
				"%s is %.2f tall, not %.2f" % [id, bounds.end.y, model.height]
			)
			. is_equal_approx(model.height, 0.03)
		)
		assert_float(model.depth).is_greater(0.0)
	var torch: PropModels.PropModel = PropModels.model_of(&"pitch_torch")
	assert_int(torch.flames.size()).is_equal(1)
	assert_float(torch.flames[0].y).is_between(torch.height * 0.85, torch.height)
	# A lantern's fire is behind its glass, which glows while it burns.
	var lantern: PropModels.PropModel = PropModels.model_of(&"bone_lantern")
	assert_array(lantern.flames).is_empty()
	assert_int(lantern.embers.size()).is_equal(1)


func test_a_sconce_burns_where_the_corridor_s_light_burns() -> void:
	var model: PropModels.PropModel = PropModels.model_of(&"sconce")
	assert_int(model.flames.size()).is_equal(1)
	var fire: Vector3 = model.flames[0]
	# Out from the wall as far as a corridor sconce stands from it, just under its light.
	assert_float(fire.z).is_equal_approx(WorldSpace.metres(16.0), 0.001)
	assert_float(fire.y).is_between(LightView.SCONCE_HEIGHT - 0.3, LightView.SCONCE_HEIGHT)


func test_a_box_is_six_faces_facing_out_with_its_texture_in_metres() -> void:
	var builder: ModelMeshes.Builder = ModelMeshes.Builder.new()
	builder.box(&"planks", Vector3(2.0, 1.0, 0.5), ModelMeshes.at(Vector3(0.0, 0.5, 0.0)))
	var arrays: Array = builder.commit().surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	assert_int(vertices.size()).is_equal(36)
	var widest: float = 0.0
	for uv in uvs:
		widest = maxf(widest, absf(uv.x))
	# Two metres across is two metres of texture, wherever the box stands.
	assert_float(widest).is_equal_approx(1.0, 0.001)


func test_a_profile_faces_the_side_it_is_drawn_on() -> void:
	# Up the outside faces out; back down the inside faces in.
	var builder: ModelMeshes.Builder = ModelMeshes.Builder.new()
	builder.lathe(
		&"clay",
		PackedVector2Array(
			[Vector2(0.5, 0.0), Vector2(0.5, 1.0), Vector2(0.4, 1.0), Vector2(0.4, 0.1)]
		),
		Transform3D.IDENTITY,
		8
	)
	var arrays: Array = builder.commit().surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index in vertices.size():
		var radial: Vector3 = Vector3(vertices[index].x, 0.0, vertices[index].z).normalized()
		var radius: float = Vector2(vertices[index].x, vertices[index].z).length()
		if absf(normals[index].y) > 0.9:
			continue
		if radius > 0.45:
			assert_float(normals[index].dot(radial)).is_greater(0.9)
		else:
			assert_float(normals[index].dot(radial)).is_less(-0.9)


func test_what_lies_on_the_floor_lies_on_it_centred_on_its_anchor() -> void:
	# Its picture lies flat, so the model lies on the middle of the floor the picture covers.
	var lying: Array[StringName] = RemainsModels.KINDS.duplicate()
	lying.append_array(LootModels.kinds())
	for id in lying:
		var model: PropModels.PropModel = PropModels.model_of(id)
		assert_bool(model.lying).override_failure_message("%s does not lie" % id).is_true()
		var bounds: AABB = _bounds(model)
		(
			assert_float(bounds.position.y)
			. override_failure_message("%s sinks %.3f into the floor" % [id, bounds.position.y])
			. is_greater(-0.03)
		)
		var middle: Vector3 = bounds.get_center()
		(
			assert_float(Vector2(middle.x, middle.z).length())
			. override_failure_message("%s lies %s off its anchor" % [id, middle])
			. is_less(maxf(bounds.size.x, bounds.size.z) * 0.25)
		)
		# Low on the floor: the dead and the dust, not furniture.
		assert_float(bounds.end.y).override_failure_message("%s stands up" % id).is_less(0.6)
	for id in [&"crate", &"statue", &"sconce"]:
		assert_bool(PropModels.model_of(id).lying).is_false()


func test_a_trap_reads_by_its_shape_armed_or_sprung() -> void:
	# Armed, its teeth stand up out of the plate; sprung, everything is low and flat.
	var armed: PropModels.PropModel = PropModels.model_of(&"trap_armed")
	var sprung: PropModels.PropModel = PropModels.model_of(&"trap_spent")
	assert_bool(armed.lying).is_true()
	assert_bool(sprung.lying).is_true()
	assert_float(_bounds(armed).end.y).is_greater(FixtureModels.TOOTH_HEIGHT)
	assert_float(_bounds(sprung).end.y).is_less(0.12)
	assert_float(_bounds(armed).position.y).is_greater(-0.001)


func test_the_gate_stands_on_its_step_with_a_veil_that_burns_blue() -> void:
	var gate: PropModels.PropModel = PropModels.model_of(&"portal")
	assert_bool(gate.lying).is_false()
	var bounds: AABB = _bounds(gate)
	assert_float(bounds.position.y).is_equal_approx(0.0, 0.001)
	assert_float(bounds.end.y).is_greater(3.0)
	# Its veil is the one surface that glows, and it glows the blue of the runes.
	assert_int(gate.embers.size()).is_equal(1)
	assert_object(gate.glow).is_equal(FixtureModels.VEIL_GLOW)
	assert_object(gate.tints[gate.embers[0]]).is_equal(FixtureModels.VEIL)
	# The coals of a brazier still glow their own colour.
	assert_object(PropModels.model_of(&"brazier").glow).is_equal(PropModels.EMBER_GLOW)
