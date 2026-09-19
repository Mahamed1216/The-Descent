extends GdUnitTestSuite
## Room templates fit the walls a floor gives them.
##
## Every shipped template has to pass, and every rule has to be able to fail:
## a check that never finds anything would pass the first test and let a key be
## placed inside a pillar, which is exactly what the ossuary used to do.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"


func _config() -> FloorConfig:
	return load(CONFIG_PATH) as FloorConfig


## A plain template with one clear point of each kind, to break one rule at a time.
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


func test_every_shipped_template_fits_its_walls() -> void:
	for template in _config().room_templates:
		(
			assert_array(TemplateGeometry.describe_problems(template, _config()))
			. override_failure_message("%s does not fit its walls" % template.id)
			. is_empty()
		)


func test_the_probe_template_is_sound() -> void:
	# The control for every failure below.
	assert_str(_problems(_template())).is_empty()


func test_an_interior_wall_off_the_grid_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(128, 128, 192, 48)]
	assert_str(_problems(template)).contains("off the 32 pixel grid")


func test_a_one_tile_slot_behind_an_interior_wall_is_caught() -> void:
	# Sixteen pixels between the block and the north wall's face: narrower than a
	# body, so it can be neither walked nor drawn as anything but a crack.
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(128, 96, 128, 64)]
	assert_str(_problems(template)).contains("leaves a 32 pixel slot")


func test_a_block_set_into_a_corner_leaves_no_slot() -> void:
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(64, 64, 96, 64)]
	assert_str(_problems(template)).not_contains("slot")


func test_loot_against_the_wall_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.loot_points = [Vector2(80, 288)]
	assert_str(_problems(template)).contains("loot point")


func test_a_focal_point_inside_a_pillar_is_caught() -> void:
	# The ossuary's old focal point, inside its own central pillar.
	var template: RoomDefinition = _template()
	template.interior_walls = [Rect2(352, 224, 64, 128)]
	template.enemy_spawns = []
	template.focal_point = Vector2(384, 288)
	assert_str(_problems(template)).contains("focal point")


func test_a_light_inside_a_wall_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.light_points = [Vector2(384, 32)]
	assert_str(_problems(template)).contains("light")


func test_a_sconce_inside_a_wall_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.sconce_points = [Vector2(384, 48)]
	assert_str(_problems(template)).contains("sconce (384.0, 48.0) is inside a wall")


func test_a_sconce_floating_in_the_room_is_caught() -> void:
	var template: RoomDefinition = _template()
	template.sconce_points = [Vector2(384, 288)]
	assert_str(_problems(template)).contains("not mounted on any wall")


func test_the_config_refuses_a_template_that_does_not_fit() -> void:
	# Wired into the config, so a bad template stops a floor generating.
	var config: FloorConfig = _config().duplicate() as FloorConfig
	var broken: RoomDefinition = _template()
	broken.interior_walls = [Rect2(128, 128, 192, 48)]
	var templates: Array[RoomDefinition] = config.room_templates.duplicate()
	templates.append(broken)
	config.room_templates = templates
	assert_str("\n".join(config.describe_problems())).contains("off the 32 pixel grid")


func test_gaps_are_measured_only_where_rectangles_face_each_other() -> void:
	assert_float(TemplateGeometry.gap_between(Rect2(0, 0, 64, 64), Rect2(96, 0, 64, 64))).is_equal(
		32.0
	)
	assert_float(TemplateGeometry.gap_between(Rect2(0, 0, 64, 64), Rect2(64, 16, 64, 64))).is_equal(
		0.0
	)
	assert_float(TemplateGeometry.gap_between(Rect2(0, 0, 64, 64), Rect2(96, 96, 64, 64))).is_equal(
		-1.0
	)
