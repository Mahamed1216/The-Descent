extends GdUnitTestSuite
## A floor as its biome makes it: peopled from the biome's own creatures, harder the deeper
## it is, its stone tinted, and named to the player on arriving.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

var _level: Node2D = null


func after_test() -> void:
	RunState.reset()


## Enters floor [param depth] of a run on seed 1234.
func _enter(depth: int) -> Node2D:
	RunState.reset()
	RunState.start_run(1234)
	for floor in depth - 1:
		RunState.descend()
	_level = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(_level)
	await get_tree().process_frame
	return _level


func _built() -> FloorBuilder.Built:
	return _level.get("_built")


func test_a_floor_is_peopled_only_by_its_biome_s_creatures() -> void:
	await _enter(1)
	var config: FloorConfig = _level.get("config")
	var allowed: Array[EnemyDefinition] = config.creatures
	assert_array(_built().enemies).is_not_empty()
	for enemy in _built().enemies:
		(
			assert_bool(allowed.has(enemy.definition))
			. override_failure_message(
				"%s does not live in %s" % [enemy.definition.id, config.biome_name]
			)
			. is_true()
		)


func test_creatures_on_the_first_floor_are_as_their_definitions_say() -> void:
	await _enter(1)
	for enemy in _built().enemies:
		assert_float(enemy.health_scale).is_equal(1.0)
		assert_float(enemy.get_combatant().get_health().get_capacity()).is_equal(
			enemy.definition.health
		)


func test_creatures_deeper_down_have_more_health_and_hit_harder() -> void:
	await _enter(3)
	var config: FloorConfig = _level.get("config")
	var might: Vector2 = config.creature_scale(3)
	assert_float(might.x).is_greater(1.0)
	for enemy in _built().enemies:
		assert_float(enemy.health_scale).is_equal_approx(might.x, 0.0001)
		assert_float(enemy.damage_scale).is_equal_approx(might.y, 0.0001)
		assert_float(enemy.get_combatant().get_health().get_capacity()).is_equal_approx(
			enemy.definition.health * might.x, 0.001
		)


func test_the_player_is_told_where_they_are() -> void:
	await _enter(2)
	var hud: RunHud = _level.get_node("%RunHud")
	assert_str(hud.biome_name).is_equal("Forgotten Catacombs")


func test_the_same_seed_peoples_the_same_floor_the_same_way() -> void:
	await _enter(2)
	var first: Array[StringName] = []
	for enemy in _built().enemies:
		first.append(enemy.definition.id)
	_level.queue_free()
	await get_tree().process_frame
	await _enter(2)
	var second: Array[StringName] = []
	for enemy in _built().enemies:
		second.append(enemy.definition.id)
	assert_array(second).is_equal(first)


func test_every_creature_fights_as_it_was_written() -> void:
	# Regression: the combatant used to make its health and guard before the creature told
	# it what they were, so every creature fought with a hundred health and no guard.
	var scene: PackedScene = load("res://src/scenes/enemies/enemy.tscn")
	for path in [
		"res://src/resources/enemies/skeleton_rattler.tres",
		"res://src/resources/enemies/skeleton_warrior.tres",
		"res://src/resources/enemies/bone_hulk.tres",
	]:
		var definition: EnemyDefinition = load(path)
		var enemy: Enemy = scene.instantiate()
		enemy.definition = definition
		add_child(enemy)
		var combat: Combatant = enemy.get_combatant()
		(
			assert_float(combat.get_health().get_capacity())
			. override_failure_message("%s has the wrong health" % definition.id)
			. is_equal(definition.health)
		)
		assert_float(combat.stagger_threshold).is_equal(definition.stagger_threshold)
		assert_bool(combat.get_guard() != null).is_equal(definition.block_profile != null)
		enemy.free()


func test_the_fourth_floor_is_the_plague_warrens() -> void:
	await _enter(4)
	var config: FloorConfig = _level.get("config")
	assert_str(config.biome_name).is_equal("Plague Warrens")
	assert_bool(config.stone_tint.is_equal_approx(Color.WHITE)).is_false()
	var hud: RunHud = _level.get_node("%RunHud")
	assert_str(hud.biome_name).is_equal("Plague Warrens")
	for enemy in _built().enemies:
		assert_bool(config.creatures.has(enemy.definition)).is_true()
	var vents: int = 0
	for trap in _built().traps:
		if trap is GasVent:
			vents += 1
	assert_int(vents).is_greater(0)


func test_the_tenth_floor_is_the_spider_abyss() -> void:
	await _enter(10)
	var config: FloorConfig = _level.get("config")
	assert_str(config.biome_name).is_equal("Spider Abyss")
	for enemy in _built().enemies:
		assert_bool(config.creatures.has(enemy.definition)).is_true()
	var webs: int = 0
	for trap in _built().traps:
		if trap is WebSnare:
			webs += 1
	assert_int(webs).is_greater(0)


func test_the_seventh_floor_is_the_black_fortress() -> void:
	await _enter(7)
	var config: FloorConfig = _level.get("config")
	assert_str(config.biome_name).is_equal("Black Fortress")
	for enemy in _built().enemies:
		assert_bool(config.creatures.has(enemy.definition)).is_true()
	var caltrops: int = 0
	for trap in _built().traps:
		if trap is Caltrops:
			caltrops += 1
	assert_int(caltrops).is_greater(0)


func test_the_thirteenth_floor_is_the_dragon_crypt() -> void:
	await _enter(13)
	var config: FloorConfig = _level.get("config")
	assert_str(config.biome_name).is_equal("Dragon Crypt")
	for enemy in _built().enemies:
		assert_bool(config.creatures.has(enemy.definition)).is_true()
	var jets: int = 0
	for trap in _built().traps:
		if trap is FlameJet:
			jets += 1
	assert_int(jets).is_greater(0)


func test_the_sixteenth_floor_is_the_void_and_its_rifts_are_paired() -> void:
	await _enter(16)
	var config: FloorConfig = _level.get("config")
	assert_str(config.biome_name).is_equal("The Void")
	for enemy in _built().enemies:
		assert_bool(config.creatures.has(enemy.definition)).is_true()
	var rifts: Array[Rift] = _built().rifts
	assert_int(rifts.size()).is_greater(1)
	assert_int(rifts.size() % 2).is_equal(0)
	for rift in rifts:
		assert_object(rift.twin.twin).is_same(rift)
	assert_array(_built().glooms).is_not_empty()


func test_the_nineteenth_floor_is_the_ancient_city_with_its_history_and_wards() -> void:
	await _enter(19)
	var config: FloorConfig = _level.get("config")
	assert_str(config.biome_name).is_equal("The Ancient City")
	for enemy in _built().enemies:
		assert_bool(config.creatures.has(enemy.definition)).is_true()
	var inscriptions: Array[Inscription] = _built().inscriptions
	assert_array(inscriptions).is_not_empty()
	for inscription in inscriptions:
		assert_object(inscription.entry).is_not_null()
	var glyphs: int = 0
	for trap in _built().traps:
		if trap is AlarmGlyph:
			glyphs += 1
	assert_int(glyphs).is_greater(0)


func test_a_floor_carries_its_noise_and_its_sound() -> void:
	await _enter(1)
	# Without a bus nothing on the floor is ever heard, by creatures or by the player.
	assert_object(_level.get_node_or_null("NoiseBus")).is_not_null()
	assert_object(_level.get_node_or_null("FloorAudio")).is_not_null()
	assert_str(String(AudioService.get_ambience())).is_equal("ambience_dungeon")
