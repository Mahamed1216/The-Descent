extends GdUnitTestSuite
## The deeper biomes generate floors: the Plague Warrens from floor 4, the Black Fortress
## from floor 7, the Spider Abyss from floor 10, the Dragon Crypt from floor 13, the Void
## from floor 16 and the Ancient City from floor 19.
##
## A template that is never generated is a template nobody checks, so both configs are
## held to what the catacombs are held to: they generate, they connect, extraction is
## reachable, and their own rooms turn up.

const CATACOMBS: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const WARRENS: String = "res://src/resources/dungeon/plague_warrens.tres"
const ABYSS: String = "res://src/resources/dungeon/spider_abyss.tres"
const FORTRESS: String = "res://src/resources/dungeon/black_fortress.tres"
const CRYPT: String = "res://src/resources/dungeon/dragon_crypt.tres"
const VOID: String = "res://src/resources/dungeon/the_void.tres"
const CITY: String = "res://src/resources/dungeon/ancient_city.tres"

## Fewer seeds than the catacombs' hundred, because these floors are not played
## yet. Enough to place every template many times over.
const SEED_COUNT: int = 50


func _config(path: String) -> FloorConfig:
	return load(path) as FloorConfig


func _biomes() -> Array[String]:
	return [WARRENS, FORTRESS, ABYSS, CRYPT, VOID, CITY]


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
	# Each room and the fewest times it must turn up across the seeds: a chamber more than
	# once a floor, and a passage, which only a straight run takes, as often as the catacombs'
	# own passage does, which is most floors.
	var expected: Array[Array] = [
		[WARRENS, &"plague_alchemy_lab", SEED_COUNT],
		[WARRENS, &"warren_rat_nest", SEED_COUNT],
		[WARRENS, &"warren_sewer", int(SEED_COUNT * 0.5)],
		[FORTRESS, &"fortress_barracks", SEED_COUNT],
		[FORTRESS, &"fortress_gatehouse", int(SEED_COUNT * 0.5)],
		[VOID, &"void_rift_hall", SEED_COUNT],
		[VOID, &"void_gloom_cloister", SEED_COUNT],
		[VOID, &"void_passage", int(SEED_COUNT * 0.5)],
		[CITY, &"city_archive", SEED_COUNT],
		[CITY, &"city_plaza", SEED_COUNT],
		[CITY, &"city_colonnade", int(SEED_COUNT * 0.5)],
		[CRYPT, &"crypt_hoard", SEED_COUNT],
		[CRYPT, &"crypt_nave", int(SEED_COUNT * 0.5)],
		[ABYSS, &"abyss_spider_nest", SEED_COUNT],
		[ABYSS, &"abyss_cocoon_hall", SEED_COUNT],
		[ABYSS, &"abyss_web_chasm", int(SEED_COUNT * 0.5)],
	]
	for pair in expected:
		var path: String = pair[0]
		var config: FloorConfig = _config(path)
		var placed: int = 0
		for seed_value in range(1, SEED_COUNT + 1):
			var plan: FloorPlan = (
				FloorGenerator
				. generate(config, DeterministicRng.new(seed_value), 1, seed_value)
				. plan
			)
			for room in plan.rooms:
				if room.definition.id == pair[1]:
					placed += 1
		(
			assert_int(placed)
			. override_failure_message("%s placed %s %d times" % [path, pair[1], placed])
			. is_greater(pair[2])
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
		(
			assert_int(own)
			. override_failure_message("%s has no room of its own" % path)
			. is_greater_equal(1)
		)


func test_the_game_descends_the_ladder_and_the_catacombs_are_its_first_rung() -> void:
	var ladder: BiomeLadder = BiomeLadder.load_default()
	assert_array(ladder.describe_problems()).is_empty()
	assert_str(ladder.config_for(1).resource_path).is_equal(CATACOMBS)
	assert_str(ladder.config_for(3).resource_path).is_equal(CATACOMBS)
	assert_str(ladder.config_for(4).resource_path).is_equal(WARRENS)
	assert_str(ladder.config_for(6).resource_path).is_equal(WARRENS)
	assert_str(ladder.config_for(7).resource_path).is_equal(FORTRESS)
	assert_str(ladder.config_for(9).resource_path).is_equal(FORTRESS)
	assert_str(ladder.config_for(10).resource_path).is_equal(ABYSS)
	assert_str(ladder.config_for(12).resource_path).is_equal(ABYSS)
	assert_str(ladder.config_for(13).resource_path).is_equal(CRYPT)
	assert_str(ladder.config_for(15).resource_path).is_equal(CRYPT)
	assert_str(ladder.config_for(16).resource_path).is_equal(VOID)
	assert_str(ladder.config_for(18).resource_path).is_equal(VOID)
	assert_str(ladder.config_for(19).resource_path).is_equal(CITY)
	# The deepest biome goes on below its last floor until a deeper one is added.
	assert_str(ladder.config_for(30).resource_path).is_equal(CITY)
