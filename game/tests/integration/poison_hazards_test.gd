extends GdUnitTestSuite
## The warrens' hazards: a cloud of foul air that poisons what stands in it and thins away,
## the vent that breathes one out and fills again, a biome that fills its hazard points
## with its own traps, and creatures that come in packs.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const VENT_SCENE: String = "res://src/scenes/interactables/gas_vent.tscn"
const RATTLER: String = "res://src/resources/enemies/skeleton_rattler.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(707)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _player_at(at: Vector2) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	return player


func _wait_physics(frames: int) -> void:
	for frame in frames:
		await get_tree().physics_frame


# --- The cloud -------------------------------------------------------------------


func test_a_cloud_poisons_who_stands_in_it_and_not_who_stands_clear() -> void:
	var inside: Player = _player_at(Vector2(10.0, 0.0))
	var outside: Player = _player_at(Vector2(400.0, 0.0))
	PoisonCloud.release(_root, Vector2.ZERO, 80.0, 5.0, 6.0)
	await _wait_physics(45)
	assert_bool(inside.get_combatant().get_poison().is_poisoned()).is_true()
	assert_bool(outside.get_combatant().get_poison().is_poisoned()).is_false()


func test_a_cloud_thins_away_when_its_time_is_up() -> void:
	var cloud: PoisonCloud = PoisonCloud.release(_root, Vector2.ZERO, 80.0, 0.5, 6.0)
	assert_bool(cloud.reaches(Vector2(70.0, 0.0))).is_true()
	assert_bool(cloud.reaches(Vector2(90.0, 0.0))).is_false()
	await _wait_physics(60)
	assert_bool(is_instance_valid(cloud)).is_false()


# --- The vent --------------------------------------------------------------------


func test_a_vent_breathes_out_a_cloud_and_reads_as_spent() -> void:
	var vent: GasVent = auto_free(load(VENT_SCENE).instantiate())
	vent.refill_seconds = 0.5
	_root.add_child(vent)
	assert_array(vent.drawn_fixtures()).contains_exactly([&"vent_armed"])
	vent.spring(null)
	assert_bool(vent.is_armed()).is_false()
	assert_array(vent.drawn_fixtures()).contains_exactly([&"vent_spent"])
	var clouds: Array[Node] = _root.find_children("*", "PoisonCloud", false, false)
	assert_int(clouds.size()).is_equal(1)


func test_a_vent_fills_again_and_is_ready_once_more() -> void:
	var vent: GasVent = auto_free(load(VENT_SCENE).instantiate())
	vent.refill_seconds = 0.5
	_root.add_child(vent)
	vent.spring(null)
	await get_tree().create_timer(0.7).timeout
	assert_bool(vent.is_armed()).is_true()


func test_a_vent_costs_no_health_when_it_fires() -> void:
	var player: Player = _player_at(Vector2(400.0, 400.0))
	var vent: GasVent = auto_free(load(VENT_SCENE).instantiate())
	_root.add_child(vent)
	var before: float = player.get_combatant().get_health().get_current()
	vent.spring(player)
	assert_float(player.get_combatant().get_health().get_current()).is_equal(before)


func test_both_looks_of_a_vent_are_modelled() -> void:
	assert_bool(PropModels.has_model(&"vent_armed")).is_true()
	assert_bool(PropModels.has_model(&"vent_spent")).is_true()
	assert_bool(PropModels.model_of(&"vent_armed").lying).is_true()


# --- Packs -----------------------------------------------------------------------


## Peoples two spawn points from a config whose only creature comes [param pack] at a time.
func _peopled(pack: int) -> FloorBuilder.Built:
	var definition: EnemyDefinition = (load(RATTLER) as EnemyDefinition).duplicate()
	definition.pack_size = pack
	var config: FloorConfig = FloorConfig.new()
	config.creatures = [definition]
	config.creature_weights = [1.0]
	var plan: FloorPlan = FloorPlan.new()
	plan.plan_seed = 99
	var built: FloorBuilder.Built = FloorBuilder.Built.new()
	built.enemy_spawns = PackedVector2Array([Vector2(0.0, 0.0), Vector2(600.0, 0.0)])
	FloorBuilder._build_enemies(plan, config, _root, built)
	return built


func test_a_pack_creature_comes_as_many_as_its_pack() -> void:
	var built: FloorBuilder.Built = _peopled(3)
	assert_int(built.enemies.size()).is_equal(6)


func test_a_pack_stands_together_round_its_spawn_point() -> void:
	var built: FloorBuilder.Built = _peopled(3)
	for enemy in built.enemies.slice(0, 3):
		assert_float(enemy.position.distance_to(Vector2.ZERO)).is_less_equal(
			FloorBuilder.PACK_SPREAD + 0.01
		)
	assert_vector(built.enemies[1].position).is_not_equal(built.enemies[2].position)


func test_every_member_of_a_pack_holds_its_own_loot() -> void:
	var built: FloorBuilder.Built = _peopled(3)
	var sources: Array[int] = []
	for enemy in built.enemies:
		assert_bool(sources.has(enemy.loot_source_id)).is_false()
		sources.append(enemy.loot_source_id)
	# The first of each pack keeps the source a lone creature on that spawn would have had.
	assert_int(built.enemies[0].loot_source_id).is_equal(0)
	assert_int(built.enemies[3].loot_source_id).is_equal(1)


func test_a_lone_creature_stands_on_its_spawn_point() -> void:
	var built: FloorBuilder.Built = _peopled(1)
	assert_int(built.enemies.size()).is_equal(2)
	assert_vector(built.enemies[0].position).is_equal(Vector2.ZERO)


# --- Biome traps -----------------------------------------------------------------


func test_a_biome_s_hazard_points_are_filled_with_its_own_traps() -> void:
	var config: FloorConfig = (
		load("res://src/resources/dungeon/forgotten_catacombs.tres").duplicate()
	)
	config.traps = [load(VENT_SCENE)]
	config.trap_weights = [1.0]
	var result: FloorGenerator.Result = FloorGenerator.generate(
		config, RunState.rng_for("dungeon"), 1, RunState.run_seed
	)
	assert_bool(result.is_ok()).is_true()
	var controller: VisibilityController = auto_free(VisibilityController.new())
	controller.vision_profile = VisionProfile.new()
	controller.track_explored = false
	add_child(controller)
	var built: FloorBuilder.Built = FloorBuilder.build(result.plan, config, _root, controller)
	assert_array(built.traps).is_not_empty()
	for trap in built.traps:
		assert_bool(trap is GasVent).is_true()
