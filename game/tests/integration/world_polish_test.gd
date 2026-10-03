extends GdUnitTestSuite
## The world's finishing: climbing across chasms and over walls, a lurker that is only made
## out from close beneath, footmen that hold a line, a cloud seen through and fire that moves,
## each deep biome's own entrance, floors peopled as densely as the catacombs, and a debug
## build that can start a run deep.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const CLIMB_SCENE: String = "res://src/scenes/interactables/climb_end.tscn"
const LURKER: String = "res://src/resources/enemies/abyss_lurker.tres"
const FOOTMAN: String = "res://src/resources/enemies/royal_footman.tres"
const CATACOMBS: String = "res://src/resources/dungeon/forgotten_catacombs.tres"

var _controller: VisibilityController
var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(4096)
	_controller = auto_free(VisibilityController.new())
	_controller.vision_profile = VisionProfile.new()
	_controller.track_explored = false
	add_child(_controller)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _player(at: Vector2) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	player.input_enabled = false
	return player


func _enemy(path: String, at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(path)
	_root.add_child(enemy)
	enemy.global_position = at
	return enemy


func _run_for(seconds: float) -> void:
	for frame in int(seconds * 60.0):
		await get_tree().physics_frame


# --- Climbing --------------------------------------------------------------------


func test_a_climb_carries_a_delver_to_the_other_end() -> void:
	var player: Player = _player(Vector2(100.0, 100.0))
	var ends: Array[ClimbEnd] = ClimbEnd.pair(
		_root, load(CLIMB_SCENE), Vector2(100.0, 100.0), Vector2(100.0, 260.0), &"web"
	)
	await get_tree().physics_frame
	assert_bool(ends[0].interact(player)).is_true()
	assert_bool(player.crossing.is_active()).is_true()
	# Committed: neither end can be used again on the way.
	assert_bool(ends[1].can_interact(player)).is_false()
	await _run_for(Crossing.seconds_for(Vector2(100.0, 100.0), Vector2(100.0, 260.0)) + 0.3)
	assert_bool(player.crossing.is_active()).is_false()
	assert_float(player.global_position.distance_to(Vector2(100.0, 260.0))).is_less(2.0)


func test_a_delver_climbing_over_a_wall_sees_from_the_side_they_left() -> void:
	WallGeometry.build(_root, [Rect2(200.0, -200.0, 64.0, 400.0)], _controller)
	var player: Player = _player(Vector2(150.0, 0.0))
	_controller.set_viewer(player)
	await get_tree().process_frame
	await get_tree().process_frame
	# Inside the stone, the eyes stay where they last were outside it.
	assert_vector(_controller.sight_origin(Vector2(232.0, 0.0))).is_equal(Vector2(150.0, 0.0))
	assert_vector(_controller.sight_origin(Vector2(300.0, 0.0))).is_equal(Vector2(300.0, 0.0))


func test_a_climb_goes_at_a_climber_s_pace() -> void:
	var crossing: Crossing = Crossing.new()
	crossing.begin(Vector2.ZERO, Vector2(160.0, 0.0))
	assert_float(crossing.advance(1.0).x).is_equal_approx(Crossing.PACE, 0.01)
	assert_bool(crossing.is_active()).is_true()
	crossing.advance(5.0)
	assert_bool(crossing.is_active()).is_false()
	assert_vector(crossing.where()).is_equal(Vector2(160.0, 0.0))


func test_only_the_first_end_draws_the_line_and_both_are_modelled() -> void:
	var ends: Array[ClimbEnd] = ClimbEnd.pair(
		_root, load(CLIMB_SCENE), Vector2.ZERO, Vector2(0.0, 240.0), &"ladder"
	)
	assert_int(ends[0].line_points().size()).is_greater(3)
	assert_int(ends[1].line_points().size()).is_equal(0)
	assert_str(ends[0].get_prompt(null)).contains("ladder")
	for kind in [&"web_knot", &"web_anchor", &"ladder_rung", &"ladder_foot"]:
		assert_bool(PropModels.has_model(kind)).is_true()


func test_every_climb_starts_and_ends_where_a_body_can_stand() -> void:
	for biome in BiomeLadder.load_default().biomes:
		for template in biome.room_templates:
			for climb in template.climbs:
				for point in [Vector2(climb.x, climb.y), Vector2(climb.z, climb.w)]:
					(
						assert_bool(TemplateGeometry.is_blocked(template, biome, point))
						. override_failure_message(
							"%s climb at %s is blocked" % [template.id, point]
						)
						. is_false()
					)
				# A ladder is laid north to south, the way its rungs are built.
				if template.climb_kind == &"ladder":
					assert_float(climb.x).is_equal(climb.z)


func test_the_abyss_and_the_fortress_have_ways_to_climb() -> void:
	var kinds: Dictionary = {}
	for biome in BiomeLadder.load_default().biomes:
		for template in biome.room_templates:
			if not template.climbs.is_empty():
				kinds[template.climb_kind] = true
	assert_bool(kinds.has(&"web")).is_true()
	assert_bool(kinds.has(&"ladder")).is_true()


# --- The lurker and the footmen --------------------------------------------------


func test_a_hanging_lurker_is_made_out_only_from_close_beneath() -> void:
	var lurker: Enemy = _enemy(LURKER, Vector2.ZERO)
	var player: Player = _player(Vector2(400.0, 0.0))
	_controller.set_viewer(player)
	await _run_for(0.1)
	var visual: CanvasItem = lurker.get_node("Visual")
	assert_bool(visual.visible).is_false()
	player.global_position = Vector2(150.0, 0.0)
	await _run_for(0.1)
	assert_bool(visual.visible).is_true()


func test_a_pair_of_footmen_hold_a_line() -> void:
	var leader: Enemy = _enemy(FOOTMAN, Vector2.ZERO)
	var second: Enemy = _enemy(FOOTMAN, Vector2(0.0, 30.0))
	second.pack_leader = leader
	second.pack_slot = 1
	var mark: Vector2 = Vector2(300.0, 0.0)
	assert_vector(leader.formation_place(mark)).is_equal(mark)
	var place: Vector2 = second.formation_place(mark)
	assert_float(place.distance_to(mark)).is_equal_approx(Enemy.FORMATION_GAP, 0.01)
	# Beside the mark across the leader's line to it, not in front of or behind it.
	assert_float(absf((place - mark).dot(Vector2.RIGHT))).is_less(0.01)


# --- Fire that moves, and a cloud seen through -----------------------------------


func test_a_cloud_is_seen_through_and_spreads_as_wide_as_it_reaches() -> void:
	var cloud: PropModels.PropModel = PropModels.model_of(&"gas_cloud")
	assert_float(cloud.opacity).is_less(1.0)
	assert_float(cloud.fits).is_greater(0.0)
	assert_float(PropModels.model_of(&"fire_patch").fits).is_greater(0.0)


func test_a_roaring_jet_burns_with_drawn_fire() -> void:
	var roaring: PropModels.PropModel = PropModels.model_of(&"jet_roaring")
	assert_int(roaring.flames.size()).is_equal(1)
	assert_float(roaring.flame_width).is_greater(0.5)
	assert_bool(PropModels.model_of(&"jet_cold").flames.is_empty()).is_true()


# --- Entrances, density and the debug start --------------------------------------


func test_every_deep_biome_has_its_own_entrance() -> void:
	var seen: Dictionary = {}
	for biome in BiomeLadder.load_default().biomes:
		var entrances: Array[RoomDefinition] = biome.templates_for(RoomDefinition.Purpose.ENTRANCE)
		assert_int(entrances.size()).is_equal(1)
		assert_bool(seen.has(entrances[0].id)).is_false()
		seen[entrances[0].id] = true


func test_every_biome_is_peopled_about_as_densely_as_the_catacombs() -> void:
	var catacombs: float = _bodies(load(CATACOMBS))
	for biome in BiomeLadder.load_default().biomes:
		(
			assert_float(_bodies(biome))
			. override_failure_message(
				"%s: %.1f bodies a floor" % [biome.biome_name, _bodies(biome)]
			)
			. is_between(catacombs * 0.85, catacombs * 1.15)
		)


func test_a_debug_build_can_start_a_run_deep_and_a_release_build_cannot() -> void:
	var asked: PackedStringArray = PackedStringArray(["--start-floor=13"])
	assert_int(RunState.debug_start_floor(asked, true)).is_equal(13)
	assert_int(RunState.debug_start_floor(asked, false)).is_equal(1)
	assert_int(RunState.debug_start_floor(PackedStringArray(), true)).is_equal(1)


## How many bodies a floor of [param biome] holds on average: its spawn points, each filled
## by a creature chosen by weight and the pack it comes in.
func _bodies(biome: FloorConfig) -> float:
	if biome.creatures.is_empty():
		return float(biome.enemy_count)
	var total: float = 0.0
	var weights: float = 0.0
	for index in biome.creatures.size():
		total += biome.creature_weights[index] * float(biome.creatures[index].pack_size)
		weights += biome.creature_weights[index]
	return float(biome.enemy_count) * total / weights
