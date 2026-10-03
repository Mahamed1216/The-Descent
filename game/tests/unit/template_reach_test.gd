extends GdUnitTestSuite
## Pits in room templates, and whether a body can walk everywhere a room expects
## it to once walls, pits and props are all in place.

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


func _prop(kind: String, at: Vector2, flip: bool = false) -> PropPlacement:
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = load("res://src/resources/props/%s.tres" % kind) as PropDefinition
	placement.position = at
	placement.flip = flip
	return placement


func test_a_bridge_off_the_grid_or_off_the_floor_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.bridge_rects = [Rect2(200, 360, 96, 96), Rect2(32, 192, 96, 96)]
	var problems: String = _problems(template)
	assert_str(problems).contains("is off the 32 pixel grid")
	assert_str(problems).contains("is not wholly on the floor")


func test_a_bridge_over_its_own_chasm_is_caught() -> void:
	# The chasm is authored around a crossing, never under it: a bridge drawn over
	# a pit would be planks a body falls through.
	var template: RoomDefinition = _template()
	template.pit_rects = [Rect2(192, 192, 192, 128)]
	template.bridge_rects = [Rect2(256, 192, 96, 128)]
	assert_str(_problems(template)).contains("runs over the pit")


func test_a_bridge_too_narrow_to_walk_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.bridge_rects = [Rect2(320, 192, 32, 128)]
	assert_str(_problems(template)).contains("is too narrow to walk")


func test_a_sound_crossing_over_a_chasm_passes() -> void:
	var template: RoomDefinition = _template()
	template.pit_rects = [Rect2(192, 320, 128, 128), Rect2(416, 320, 128, 128)]
	template.bridge_rects = [Rect2(320, 320, 96, 128)]
	assert_str(_problems(template)).is_empty()


func test_the_nest_is_crossed_only_where_it_is_planked() -> void:
	# Every crossing in the shipped nest has chasm against it, and swallowing one
	# with that chasm takes a door with it. The planks are the room's only floor
	# over the hole, not decoration laid on ground that was there anyway.
	var config: FloorConfig = load("res://src/resources/dungeon/spider_abyss.tres") as FloorConfig
	var nest: RoomDefinition = _nest(config)
	assert_array(TemplateGeometry.describe_problems(nest, config)).is_empty()
	assert_int(nest.bridge_rects.size()).is_greater(0)

	for bridge in nest.bridge_rects:
		var against_the_chasm: bool = false
		for pit in nest.pit_rects:
			if pit.grow(1.0).intersects(bridge):
				against_the_chasm = true
		(
			assert_bool(against_the_chasm)
			. override_failure_message("bridge %s crosses nothing" % bridge)
			. is_true()
		)

	var broken: RoomDefinition = nest.duplicate() as RoomDefinition
	var swallowed: Array[Rect2] = nest.pit_rects.duplicate()
	swallowed.append(nest.bridge_rects[0])
	broken.pit_rects = swallowed
	broken.bridge_rects = nest.bridge_rects.slice(1)
	# Whatever stood on that crossing goes with it, so what is left to complain
	# about is the walking.
	broken.prop_points = []
	broken.enemy_spawns = []
	broken.climbs = []
	assert_str("\n".join(TemplateGeometry.describe_problems(broken, config))).contains(
		"doorway (384.0, 100.0)"
	)


func _nest(config: FloorConfig) -> RoomDefinition:
	for template in config.room_templates:
		if template.id == &"abyss_spider_nest":
			return template
	return null


func test_a_pit_off_the_grid_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.pit_rects = [Rect2(200, 360, 64, 64)]
	assert_str(_problems(template)).contains("is off the 32 pixel grid")


func test_a_pit_under_a_wall_or_off_the_floor_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(128, 352, 128, 64)]
	template.pit_rects = [Rect2(192, 352, 128, 64), Rect2(32, 448, 64, 64)]
	var problems: String = _problems(template)
	assert_str(problems).contains("runs under a wall")
	assert_str(problems).contains("not wholly on the floor")


func test_a_spawn_over_a_pit_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.pit_rects = [Rect2(352, 256, 64, 64)]
	assert_str(_problems(template)).contains("enemy spawn (384.0, 288.0) is blocked")


func test_a_chasm_that_cuts_off_a_doorway_is_caught() -> void:
	# Every piece is sound on its own; only walking the room finds that the east
	# door leads nowhere.
	var template: RoomDefinition = _template()
	template.pit_rects = [Rect2(512, 64, 64, 448)]
	var problems: String = _problems(template)
	assert_str(problems).contains("cannot be walked to")
	assert_str(problems).contains("doorway (668.0, 288.0)")


func test_props_that_wall_in_a_doorway_are_caught() -> void:
	var template: RoomDefinition = _template()
	template.prop_points = [
		_prop("sarcophagus", Vector2(112, 240)),
		_prop("sarcophagus", Vector2(112, 376)),
		_prop("sarcophagus", Vector2(204, 308)),
	]
	var problems: String = _problems(template)
	assert_str(problems).contains("cannot be walked to")
	assert_str(problems).contains("doorway (100.0, 288.0)")


func test_the_reach_body_is_the_players_body() -> void:
	var player: Node = load("res://src/scenes/player/player.tscn").instantiate()
	var shape: CircleShape2D = player.get_node("Body").shape as CircleShape2D
	assert_float(shape.radius).is_equal(TemplateReach.BODY_RADIUS)
	player.free()
