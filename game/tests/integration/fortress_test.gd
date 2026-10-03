extends GdUnitTestSuite
## The Black Fortress: bolts that fly until they strike a body, a wall or their reach, a
## crossbowman that shoots only what it can see and keeps its distance, caltrops that are
## never spent, a maul that breaks guards, the soldiers built in code, and blacksteel.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const CALTROPS_SCENE: String = "res://src/scenes/interactables/caltrops.tscn"
const FOOTMAN: String = "res://src/resources/enemies/royal_footman.tres"
const CROSSBOWMAN: String = "res://src/resources/enemies/fortress_crossbowman.tres"
const KNIGHT: String = "res://src/resources/enemies/blacksteel_knight.tres"
const ITEMS: String = "res://src/resources/items/"

var _controller: VisibilityController
var _bus: NoiseBus
var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(707)
	_controller = auto_free(VisibilityController.new())
	_controller.vision_profile = VisionProfile.new()
	_controller.track_explored = false
	add_child(_controller)
	_bus = auto_free(NoiseBus.new())
	add_child(_bus)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _enemy(path: String, at: Vector2, facing: Vector2 = Vector2.RIGHT) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(path)
	_root.add_child(enemy)
	enemy.global_position = at
	enemy.set_facing(facing)
	return enemy


func _player(at: Vector2) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	player.input_enabled = false
	return player


func _torch(at: Vector2) -> void:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	torch.global_position = at
	torch.radius = 280.0


func _run_for(seconds: float) -> void:
	for frame in int(seconds * 60.0):
		await get_tree().physics_frame


func _bolts() -> Array[Node]:
	return _root.find_children("*", "Bolt", false, false)


func _bolt_at(from: Vector2, towards: Vector2, reach: float = 600.0) -> Bolt:
	var packet: DamagePacket = DamagePacket.new(13.0, DamageType.Kind.PIERCE, 10.0)
	packet.origin = from
	packet.parryable = false
	return Bolt.loose(_root, from, towards, 700.0, reach, packet)


# --- Bolts -----------------------------------------------------------------------


func test_a_bolt_strikes_the_body_in_its_path() -> void:
	var player: Player = _player(Vector2(300.0, 0.0))
	var health: HealthPool = player.get_combatant().get_health()
	var before: float = health.get_current()
	_bolt_at(Vector2(0.0, -20.0), Vector2.RIGHT)
	await _run_for(0.8)
	assert_float(health.get_current()).is_less(before)
	assert_array(_bolts()).is_empty()


func test_a_bolt_stops_at_a_wall() -> void:
	WallGeometry.build(_root, [Rect2(140.0, -200.0, 32.0, 400.0)], _controller)
	var player: Player = _player(Vector2(300.0, 0.0))
	var health: HealthPool = player.get_combatant().get_health()
	var before: float = health.get_current()
	_bolt_at(Vector2(0.0, -20.0), Vector2.RIGHT)
	await _run_for(0.8)
	assert_float(health.get_current()).is_equal(before)
	assert_array(_bolts()).is_empty()


func test_a_bolt_falls_when_it_has_flown_its_reach() -> void:
	var bolt: Bolt = _bolt_at(Vector2.ZERO, Vector2.DOWN, 100.0)
	await _run_for(0.4)
	assert_bool(is_instance_valid(bolt)).is_false()


func test_a_bolt_points_the_way_it_flies_and_is_modelled_each_way() -> void:
	assert_int(Bolt.heading_of(Vector2.RIGHT)).is_equal(0)
	assert_int(Bolt.heading_of(Vector2.DOWN)).is_equal(2)
	assert_int(Bolt.heading_of(Vector2.LEFT)).is_equal(4)
	assert_int(Bolt.heading_of(Vector2(1.0, -1.0))).is_equal(7)
	for heading in 8:
		assert_bool(PropModels.has_model(StringName("bolt_%d" % heading))).is_true()


func test_a_crossbow_bolt_can_be_blocked_but_not_parried() -> void:
	var bolt: AttackDefinition = (load(CROSSBOWMAN) as EnemyDefinition).attack
	assert_bool(bolt.is_loosed()).is_true()
	assert_bool(bolt.blockable).is_true()
	assert_bool(bolt.parryable).is_false()


# --- The crossbowman -------------------------------------------------------------


func test_a_crossbowman_does_not_shoot_what_it_cannot_see() -> void:
	var shooter: Enemy = _enemy(CROSSBOWMAN, Vector2.ZERO)
	var player: Player = _player(Vector2(320.0, 0.0))
	shooter.set_sense_candidate(player)
	await _run_for(2.5)
	assert_array(_bolts()).is_empty()


func test_a_crossbowman_shoots_what_it_can_see() -> void:
	var shooter: Enemy = _enemy(CROSSBOWMAN, Vector2.ZERO)
	var player: Player = _player(Vector2(320.0, 0.0))
	_torch(Vector2(320.0, 0.0))
	shooter.set_sense_candidate(player)
	var health: HealthPool = player.get_combatant().get_health()
	var before: float = health.get_current()
	await _run_for(3.0)
	assert_float(health.get_current()).is_less(before)


func test_a_crossbowman_backs_away_from_what_comes_close() -> void:
	var shooter: Enemy = _enemy(CROSSBOWMAN, Vector2.ZERO)
	var player: Player = _player(Vector2(130.0, 0.0))
	_torch(Vector2(130.0, 0.0))
	shooter.set_sense_candidate(player)
	# Out of reach of a blade first, then a shot, then back to its distance while it reloads.
	await _run_for(1.0)
	var keep: float = shooter.definition.keep_distance
	assert_float(shooter.global_position.distance_to(player.global_position)).is_greater(
		keep * Enemy.CROWDED - 2.0
	)
	await _run_for(3.0)
	assert_float(shooter.global_position.distance_to(player.global_position)).is_greater(keep * 0.8)


# --- Caltrops and the maul -------------------------------------------------------


func test_caltrops_pierce_and_lame_and_are_never_spent() -> void:
	var player: Player = _player(Vector2(500.0, 500.0))
	var caltrops: Caltrops = auto_free(load(CALTROPS_SCENE).instantiate())
	_root.add_child(caltrops)
	var health: HealthPool = player.get_combatant().get_health()
	var before: float = health.get_current()
	caltrops.spring(player)
	assert_float(health.get_current()).is_less(before)
	assert_bool(player.snare.is_held()).is_true()
	assert_bool(caltrops.is_armed()).is_true()
	assert_array(caltrops.drawn_fixtures()).contains_exactly([&"caltrops"])
	assert_bool(PropModels.has_model(&"caltrops")).is_true()


func test_a_knight_s_maul_breaks_guards() -> void:
	var maul: AttackDefinition = (load(KNIGHT) as EnemyDefinition).attack
	assert_float(maul.make_packet(Vector2.ZERO).guard_break).is_greater(1.5)
	assert_int(maul.kind).is_equal(DamageType.Kind.BLUNT)


# --- The soldiers ----------------------------------------------------------------


func test_every_soldier_is_built_in_code() -> void:
	for path in [FOOTMAN, CROSSBOWMAN, KNIGHT]:
		var id: StringName = (load(path) as EnemyDefinition).id
		assert_bool(CreatureModels.has_model(id)).is_true()
		assert_int(CreatureModels.parts_of(id).size()).is_equal(5)


func test_a_footman_holds_its_shield_out_and_a_crossbowman_its_crossbow() -> void:
	for id in [&"royal_footman", &"fortress_crossbowman"]:
		var aimed: int = 0
		for part in CreatureModels.parts_of(id):
			if part.role == CreatureModels.Role.AIM:
				aimed += 1
		assert_int(aimed).is_greater(0)


func test_a_footman_guards_and_comes_in_pairs() -> void:
	var footman: Enemy = _enemy(FOOTMAN, Vector2.ZERO)
	assert_object(footman.definition.block_profile).is_not_null()
	assert_int(footman.definition.pack_size).is_equal(2)


# --- Blacksteel ------------------------------------------------------------------


func test_blacksteel_is_sound_and_better_than_a_knight_s_plate() -> void:
	for id in [
		"armour/blacksteel_helm", "armour/blacksteel_cuirass", "armour/blacksteel_gauntlets"
	]:
		var piece: ArmourItem = load(ITEMS + id + ".tres")
		assert_array(piece.describe_problems()).is_empty()
		assert_bool(LootModels.builds(piece.id)).is_true()
	var blacksteel: ArmourItem = load(ITEMS + "armour/blacksteel_cuirass.tres")
	var knight: ArmourItem = load(ITEMS + "armour/knight_cuirass.tres")
	assert_float(blacksteel.reduction_slash).is_greater(knight.reduction_slash)
	assert_float(blacksteel.weight).is_greater(knight.weight)


func test_the_blacksteel_longsword_hits_harder_and_is_held() -> void:
	var longsword: WeaponItem = load(ITEMS + "weapons/blacksteel_longsword.tres")
	var sword: WeaponItem = load(ITEMS + "weapons/iron_sword.tres")
	assert_array(longsword.describe_problems()).is_empty()
	assert_float(longsword.heavy.damage).is_greater(sword.heavy.damage)
	assert_bool(HeldModels.builds(longsword.id)).is_true()
