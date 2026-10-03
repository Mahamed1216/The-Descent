extends GdUnitTestSuite
## Hazards that reach creatures as well as delvers: clouds, jets and bolts strike whatever is
## in them; a shooter waits for a clear line; fire is left burning where a breath washed over
## the stone or an ember burst; and a drake meets what comes close with its tail.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const JET_SCENE: String = "res://src/scenes/interactables/flame_jet.tscn"
const THIEF: String = "res://src/resources/enemies/warren_thief.tres"
const FOOTMAN: String = "res://src/resources/enemies/royal_footman.tres"
const CROSSBOWMAN: String = "res://src/resources/enemies/fortress_crossbowman.tres"
const DRAKE: String = "res://src/resources/enemies/crypt_drake.tres"
const SALAMANDER: String = "res://src/resources/enemies/crypt_salamander.tres"

var _controller: VisibilityController
var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(2024)
	_controller = auto_free(VisibilityController.new())
	_controller.vision_profile = VisionProfile.new()
	_controller.track_explored = false
	add_child(_controller)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _enemy(path: String, at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(path)
	_root.add_child(enemy)
	enemy.global_position = at
	enemy.set_physics_process(false)
	return enemy


func _run_for(seconds: float) -> void:
	for frame in int(seconds * 60.0):
		await get_tree().physics_frame


func _patches() -> Array[Node]:
	return _root.find_children("*", "FirePatch", false, false)


# --- Hazards strike creatures too ------------------------------------------------


func test_a_cloud_poisons_a_creature_standing_in_it() -> void:
	var thief: Enemy = _enemy(THIEF, Vector2(400.0, 400.0))
	await get_tree().physics_frame
	PoisonCloud.release(_root, Vector2(400.0, 400.0), 80.0, 3.0, 8.0)
	await _run_for(0.7)
	assert_bool(thief.get_combatant().get_poison().is_poisoned()).is_true()


func test_a_jet_burns_a_creature_standing_on_it() -> void:
	var footman: Enemy = _enemy(FOOTMAN, Vector2(600.0, 600.0))
	var jet: FlameJet = auto_free(load(JET_SCENE).instantiate())
	_root.add_child(jet)
	jet.global_position = Vector2(600.0, 600.0)
	await get_tree().physics_frame
	jet.spring(null)
	await _run_for(0.6)
	assert_bool(footman.get_combatant().get_burning().is_poisoned()).is_true()


func test_a_bolt_strikes_a_creature_in_its_path_but_never_its_shooter() -> void:
	var shooter: Enemy = _enemy(CROSSBOWMAN, Vector2.ZERO)
	var footman: Enemy = _enemy(FOOTMAN, Vector2(200.0, 0.0))
	await get_tree().physics_frame
	var before: float = footman.get_combatant().get_health().get_current()
	var packet: DamagePacket = DamagePacket.new(10.0, DamageType.Kind.PIERCE, 5.0)
	packet.blockable = false
	Bolt.loose(_root, Vector2(0.0, -20.0), Vector2.RIGHT, 700.0, 500.0, packet, &"bolt", shooter)
	await _run_for(0.5)
	assert_float(footman.get_combatant().get_health().get_current()).is_less(before)
	assert_float(shooter.get_combatant().get_health().get_ratio()).is_equal(1.0)


func test_a_shooter_waits_for_a_clear_line() -> void:
	var shooter: Enemy = _enemy(CROSSBOWMAN, Vector2.ZERO)
	assert_bool(shooter.has_clear_shot(Vector2(300.0, 0.0))).is_true()
	_enemy(FOOTMAN, Vector2(150.0, 10.0))
	assert_bool(shooter.has_clear_shot(Vector2(300.0, 0.0))).is_false()
	assert_bool(shooter.has_clear_shot(Vector2(0.0, 300.0))).is_true()


# --- Fire left burning -----------------------------------------------------------


func test_fire_left_on_the_floor_burns_lights_and_dies_down() -> void:
	var footman: Enemy = _enemy(FOOTMAN, Vector2(300.0, 300.0))
	await get_tree().physics_frame
	FirePatch.kindle(_root, Vector2(300.0, 300.0), 56.0, 1.5, 6.0)
	await get_tree().process_frame
	var patch: FirePatch = _patches()[0]
	assert_bool(patch.get_light().lit).is_true()
	await _run_for(0.7)
	assert_bool(footman.get_combatant().get_burning().is_poisoned()).is_true()
	await _run_for(1.2)
	assert_bool(is_instance_valid(patch)).is_false()


func test_a_drake_s_breath_leaves_the_stone_burning() -> void:
	var drake: Enemy = _enemy(DRAKE, Vector2.ZERO)
	drake.set_facing(Vector2.RIGHT)
	assert_bool(drake._try_attack(140.0)).is_true()
	assert_object(drake.current_attack).is_equal(drake.definition.attack)
	drake._land_swing()
	await get_tree().process_frame
	var patches: Array[Node] = _patches()
	assert_int(patches.size()).is_equal(1)
	assert_float((patches[0] as FirePatch).global_position.x).is_greater(0.0)


func test_an_ember_bursts_into_fire_where_it_stops() -> void:
	var spit: AttackDefinition = (load(SALAMANDER) as EnemyDefinition).attack
	assert_float(spit.leaves_fire).is_greater(0.0)
	Bolt.loose(
		_root, Vector2.ZERO, Vector2.DOWN, 520.0, 60.0, spit.make_packet(Vector2.ZERO), &"ember"
	)
	await _run_for(0.4)
	assert_int(_patches().size()).is_equal(1)


# --- The drake's tail ------------------------------------------------------------


func test_a_drake_meets_what_comes_close_with_its_tail() -> void:
	var drake: Enemy = _enemy(DRAKE, Vector2.ZERO)
	assert_bool(drake._try_attack(90.0)).is_true()
	assert_object(drake.current_attack).is_equal(drake.definition.close_attack)
	assert_bool(CreatureView._is_sweeping(drake)).is_true()
	# Its sensor reaches as far as the further of its two blows.
	var shape: CircleShape2D = (
		(drake.get_node("AttackSensor/AttackShape") as CollisionShape2D).shape
	)
	assert_float(shape.radius).is_greater_equal(Enemy.sensor_reach(drake.definition))


func test_the_tail_sweeps_all_the_way_round() -> void:
	var tail: AttackDefinition = (load(DRAKE) as EnemyDefinition).close_attack
	assert_float(tail.arc_degrees).is_equal(360.0)
	assert_float(tail.reach).is_less((load(DRAKE) as EnemyDefinition).attack.reach)
