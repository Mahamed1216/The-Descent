extends GdUnitTestSuite
## The Plague Warrens and the Spider Abyss generate floors, even though no floor in
## the game loads them yet.
##
## Their chambers are built now and wired to play later, when those biomes have
## creatures of their own. A template that is never generated is a template nobody
## checks, so both configs are held to what the catacombs are held to: they
## generate, they connect, extraction is reachable, and their own room turns up.

const CATACOMBS: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const WARRENS: String = "res://src/resources/dungeon/plague_warrens.tres"
const ABYSS: String = "res://src/resources/dungeon/spider_abyss.tres"

## Fewer seeds than the catacombs' hundred, because these floors are not played
## yet. Enough to place every template many times over.
const SEED_COUNT: int = 50


func _config(path: String) -> FloorConfig:
	return load(path) as FloorConfig


func _biomes() -> Array[String]:
	return [WARRENS, ABYSS]


func test_both_biome_configs_are_sound() -> void:
	for path in _biomes():
		(
			assert_array(_config(path).describe_problems())
			. override_failure_message("%s: %s" % [path, _config(path).describe_problems()])
			. is_empty()
		)


func test_every_seed_generates_a_valid_floor() -> void:
	for path in _biomes():
		var config: FloorConfig = _config(path)
		var failures: PackedStringArray = PackedStringArray()
		for seed_value in range(1, SEED_COUNT + 1):
			var result: FloorGenerator.Result = FloorGenerator.generate(
				config, DeterministicRng.new(seed_value), 1, seed_value
			)
			if not result.is_ok():
				failures.append("%d: %s" % [seed_value, ", ".join(result.problems)])
		(
			assert_array(failures)
			. override_failure_message("%s\n%s" % [path, "\n".join(failures.slice(0, 5))])
			. is_empty()
		)


func test_every_floor_can_be_walked_from_its_entrance_to_extraction() -> void:
	for path in _biomes():
		var config: FloorConfig = _config(path)
		for seed_value in range(1, SEED_COUNT + 1):
			var plan: FloorPlan = (
				FloorGenerator
				. generate(config, DeterministicRng.new(seed_value), 1, seed_value)
				. plan
			)
			(
				assert_int(plan.route_length(plan.entrance_index, plan.extraction_index))
				. override_failure_message("%s seed %d cannot extract" % [path, seed_value])
				. is_greater_equal(config.min_route_length)
			)


func test_each_biome_places_its_own_chamber() -> void:
	var expected: Dictionary = {WARRENS: &"plague_alchemy_lab", ABYSS: &"abyss_spider_nest"}
	for path: String in expected.keys():
		var config: FloorConfig = _config(path)
		var placed: int = 0
		for seed_value in range(1, SEED_COUNT + 1):
			var plan: FloorPlan = (
				FloorGenerator
				. generate(config, DeterministicRng.new(seed_value), 1, seed_value)
				. plan
			)
			for room in plan.rooms:
				if room.definition.id == expected[path]:
					placed += 1
		(
			assert_int(placed)
			. override_failure_message("%s never placed %s" % [path, expected[path]])
			. is_greater(SEED_COUNT)
		)


func test_the_biomes_carry_their_own_chamber_and_share_the_rest() -> void:
	var catacomb_ids: Dictionary = {}
	for template in _config(CATACOMBS).room_templates:
		catacomb_ids[template.id] = true

	for path in _biomes():
		var own: int = 0
		for template in _config(path).room_templates:
			if not catacomb_ids.has(template.id):
				own += 1
		assert_int(own).override_failure_message("%s has no room of its own" % path).is_equal(1)


func test_the_game_still_descends_into_the_catacombs_only() -> void:
	# These biomes are registered, not played. Wiring them to floors 4 to 6 and 10
	# to 12 waits for their creatures.
	var floor_scene: GDScript = load("res://src/scenes/dungeon/dungeon_floor.gd") as GDScript
	assert_str(floor_scene.CONFIG_PATH).is_equal(CATACOMBS)
