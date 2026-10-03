extends GdUnitTestSuite
## Which biome each floor is, and how much harder its creatures are the deeper it is.


func _biome(name: String, first: int) -> FloorConfig:
	var config: FloorConfig = auto_free(
		load("res://src/resources/dungeon/forgotten_catacombs.tres").duplicate()
	)
	config.biome_name = name
	config.first_floor = first
	return config


func _ladder(biomes: Array[FloorConfig]) -> BiomeLadder:
	var ladder: BiomeLadder = BiomeLadder.new()
	ladder.biomes = biomes
	return ladder


func test_each_floor_is_the_deepest_biome_that_has_begun_by_it() -> void:
	var catacombs: FloorConfig = _biome("Catacombs", 1)
	var warrens: FloorConfig = _biome("Warrens", 4)
	var abyss: FloorConfig = _biome("Abyss", 10)
	var ladder: BiomeLadder = _ladder([catacombs, warrens, abyss])
	assert_object(ladder.config_for(1)).is_same(catacombs)
	assert_object(ladder.config_for(3)).is_same(catacombs)
	assert_object(ladder.config_for(4)).is_same(warrens)
	assert_object(ladder.config_for(9)).is_same(warrens)
	assert_object(ladder.config_for(10)).is_same(abyss)
	# Below the deepest rung, the deepest goes on; above the first, the first.
	assert_object(ladder.config_for(40)).is_same(abyss)
	assert_object(ladder.config_for(0)).is_same(catacombs)
	assert_array(ladder.describe_problems()).is_empty()


func test_a_ladder_out_of_order_or_with_an_empty_rung_is_reported() -> void:
	var empty: FloorConfig = _biome("Empty", 4)
	empty.creatures.clear()
	empty.creature_weights.clear()
	var problems: String = "\n".join(_ladder([_biome("Late", 2), empty]).describe_problems())
	assert_str(problems).contains("first biome does not start on floor 1")
	assert_str(problems).contains("Empty has nobody living in it")
	assert_str("\n".join(_ladder([_biome("A", 1), _biome("B", 1)]).describe_problems())).contains(
		"not below the biome before it"
	)
	var lopsided: FloorConfig = _biome("Lopsided", 1)
	lopsided.creature_weights.append(1.0)
	assert_str("\n".join(lopsided.describe_problems())).contains("creature weights")


func test_creatures_grow_harder_each_floor_below_their_biome_s_first() -> void:
	var catacombs: FloorConfig = _biome("Catacombs", 1)
	catacombs.hardening_per_floor = 0.1
	assert_vector(catacombs.creature_scale(1)).is_equal_approx(Vector2.ONE, Vector2.ONE * 0.001)
	assert_vector(catacombs.creature_scale(3)).is_equal_approx(
		Vector2(1.2, 1.2), Vector2.ONE * 0.001
	)
	var warrens: FloorConfig = _biome("Warrens", 4)
	warrens.creature_health_scale = 1.5
	warrens.creature_damage_scale = 1.3
	assert_vector(warrens.creature_scale(4)).is_equal_approx(Vector2(1.5, 1.3), Vector2.ONE * 0.001)
	assert_vector(warrens.creature_scale(6)).is_equal_approx(
		Vector2(1.8, 1.56), Vector2.ONE * 0.001
	)


func test_the_game_s_ladder_starts_in_the_catacombs_with_its_skeletons() -> void:
	var ladder: BiomeLadder = BiomeLadder.load_default()
	assert_array(ladder.describe_problems()).is_empty()
	var first: FloorConfig = ladder.config_for(1)
	assert_str(first.biome_name).is_equal("Forgotten Catacombs")
	var ids: Array[StringName] = []
	for creature in first.creatures:
		ids.append(creature.id)
	assert_array(ids).contains_exactly([&"skeleton_rattler", &"skeleton_warrior", &"bone_hulk"])
	# The hulk is rare: a decision about whether to fight at all.
	assert_float(first.creature_weights[2]).is_less(first.creature_weights[0])
