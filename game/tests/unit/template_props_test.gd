extends GdUnitTestSuite
## Props in room templates: standing on open floor, hung on a face a player can
## see, drawn inside their own cell and never across a doorway.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"


func _config() -> FloorConfig:
	return load(CONFIG_PATH) as FloorConfig


## The same plain probe room as `template_geometry_test.gd`, sound until a test
## breaks one rule in it.
func _template() -> RoomDefinition:
	var template: RoomDefinition = RoomDefinition.new()
	template.id = &"probe"
	template.enemy_spawns = [Vector2(384, 288)]
	template.loot_points = [Vector2(192, 192)]
	template.light_points = [Vector2(384, 192)]
	template.sconce_points = [Vector2(384, 80)]
	template.focal_point = Vector2(384, 288)
	return template


func _problems(template: RoomDefinition) -> String:
	return "\n".join(TemplateGeometry.describe_problems(template, _config()))


## Every room in the game, biome by biome, each one once.
func _every_template() -> Array[RoomDefinition]:
	var templates: Array[RoomDefinition] = []
	var seen: Dictionary = {}
	for path in [
		CONFIG_PATH,
		"res://src/resources/dungeon/plague_warrens.tres",
		"res://src/resources/dungeon/spider_abyss.tres",
	]:
		for template in (load(path) as FloorConfig).room_templates:
			if not seen.has(template.id):
				seen[template.id] = true
				templates.append(template)
	return templates


func _prop(kind: String, at: Vector2, flip: bool = false) -> PropPlacement:
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = load("res://src/resources/props/%s.tres" % kind) as PropDefinition
	placement.position = at
	placement.flip = flip
	return placement


func test_every_shipped_room_of_every_biome_is_dressed() -> void:
	# Every shipped template fitting its walls means little if the dressing never
	# loaded. The later biomes are held to it too: their rooms are captured and
	# tested now and played later, so nobody would notice an empty one.
	var blocking: int = 0
	var templates: Array[RoomDefinition] = _every_template()
	assert_int(templates.size()).is_greater_equal(8)

	for template in templates:
		(
			assert_array(template.prop_points)
			. override_failure_message("%s has no props" % template.id)
			. is_not_empty()
		)
		assert_float(template.decal_density).is_greater(0.0)
		for placement in template.prop_points:
			assert_object(placement.definition).is_not_null()
			if placement.definition.blocks_movement():
				blocking += 1
	assert_int(blocking).is_greater(0)


func test_a_prop_standing_inside_a_pillar_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(128, 128, 128, 64)]
	template.prop_points = [_prop("statue", Vector2(192, 180))]
	assert_str(_problems(template)).contains("does not stand on the floor")


func test_a_footprint_reaching_into_the_wall_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.prop_points = [_prop("sarcophagus", Vector2(100, 400))]
	assert_str(_problems(template)).contains("reaches into the walls")


func test_a_footprint_over_a_pit_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.pit_rects = [Rect2(192, 352, 128, 64)]
	template.prop_points = [_prop("sarcophagus", Vector2(256, 400))]
	assert_str(_problems(template)).contains("overlaps")


func test_a_standing_prop_drawn_into_the_next_cell_is_caught() -> void:
	# Its head would stand over the wall band, lit by the next room's torch.
	var template: RoomDefinition = _template()
	template.prop_points = [_prop("statue", Vector2(200, 80))]
	assert_str(_problems(template)).contains("drawn outside its cell")


func test_a_prop_drawn_across_a_doorway_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.prop_points = [_prop("banner", Vector2(384, 64))]
	assert_str(_problems(template)).contains("drawn across a doorway")


func test_a_prop_across_a_doorway_the_template_never_opens_is_allowed() -> void:
	var template: RoomDefinition = _template()
	template.allowed_doors = RoomSide.ALL & ~RoomSide.Side.NORTH
	template.prop_points = [_prop("banner", Vector2(384, 64))]
	assert_str(_problems(template)).is_empty()


func test_a_spawn_beside_a_blocking_prop_is_caught_and_beside_bones_is_not() -> void:
	var template: RoomDefinition = _template()
	template.prop_points = [_prop("statue", Vector2(384, 304))]
	assert_str(_problems(template)).contains("enemy spawn (384.0, 288.0) is blocked")

	template.prop_points = [_prop("bones", Vector2(384, 304))]
	assert_str(_problems(template)).is_empty()


func test_a_light_on_a_prop_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.prop_points = [_prop("sarcophagus", Vector2(384, 220))]
	assert_str(_problems(template)).contains("light (384.0, 192.0) stands in a pit or on a prop")


func test_an_unknown_prop_is_caught() -> void:
	var template: RoomDefinition = _template()
	var placement: PropPlacement = _prop("bones", Vector2(192, 400))
	placement.definition = placement.definition.duplicate() as PropDefinition
	placement.definition.id = &"no_such_prop"
	template.prop_points = [placement]
	assert_str(_problems(template)).contains("has no painted art")


# --- Hung props ----------------------------------------------------------------------


func test_a_banner_hung_on_a_pillar_face_is_sound() -> void:
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(512, 352, 64, 64)]
	template.prop_points = [_prop("banner", Vector2(544, 416))]
	assert_str(_problems(template)).is_empty()


func test_a_banner_hung_in_the_air_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.prop_points = [_prop("banner", Vector2(192, 400))]
	assert_str(_problems(template)).contains("hangs on no wall")


func test_a_banner_on_a_wall_seen_only_from_above_is_caught() -> void:
	# Side and south walls are drawn as their tops. There is no face to hang on.
	var template: RoomDefinition = _template()
	template.prop_points = [_prop("banner", Vector2(40, 400))]
	assert_str(_problems(template)).contains("hangs above the face of its wall")

	template.prop_points = [_prop("banner", Vector2(200, 576))]
	assert_str(_problems(template)).contains("no floor in front of it")


func test_a_banner_wider_than_its_pillar_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(512, 352, 64, 64)]
	template.prop_points = [_prop("banner", Vector2(520, 416))]
	assert_str(_problems(template)).contains("hangs past the end of its wall")


func test_a_hung_prop_that_claims_floor_is_caught() -> void:
	var definition: PropDefinition = PropDefinition.new()
	definition.id = &"banner"
	definition.mounted = true
	definition.footprint = Rect2(-16, -8, 32, 8)
	assert_str("\n".join(definition.describe_problems())).contains("claims floor")
