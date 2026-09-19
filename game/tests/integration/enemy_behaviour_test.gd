extends GdUnitTestSuite
## The Phase 4 acceptance tests, at the scene level.
##
## "The player can fight, disengage through a door, and use darkness without
## enemies receiving impossible information."
##
## The unit tests prove the perception rules. These prove a real creature in a
## real scene obeys them: that it walks to a stale position rather than to the
## player, and that a shut door genuinely ends a pursuit.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const RATTLER: String = "res://src/resources/enemies/skeleton_rattler.tres"
const HEAVY_SWING: String = "res://src/resources/combat/attacks/sword_heavy.tres"

var _controller: VisibilityController
var _bus: NoiseBus
var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1234)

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


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## Places a creature, facing east by default because these tests put the player
## there. A creature sweeps its gaze while idle, but only within its cone, so
## where it is looking to begin with still matters.
func _enemy(at: Vector2, facing: Vector2 = Vector2.RIGHT) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(RATTLER)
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


func _torch(at: Vector2, radius: float = 280.0) -> Torch:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	torch.global_position = at
	torch.radius = radius
	return torch


## Runs the creature for [param seconds] of simulated time.
func _run_for(seconds: float) -> void:
	var frames: int = int(seconds * 60.0)
	for i in frames:
		await get_tree().process_frame


# --- Using darkness --------------------------------------------------------


func test_a_creature_does_not_notice_a_player_standing_in_the_dark() -> void:
	var enemy: Enemy = _enemy(Vector2.ZERO)
	var player: Player = _player(Vector2(180.0, 0.0))
	enemy.set_sense_candidate(player)
	await _run_for(1.0)

	assert_bool(enemy.get_perception().is_target_visible()).is_false()
	assert_bool(enemy.get_perception().has_last_known()).is_false()
	assert_int(enemy.state).is_equal(Enemy.State.IDLE)


func test_lighting_the_player_gets_them_noticed() -> void:
	var enemy: Enemy = _enemy(Vector2.ZERO)
	var player: Player = _player(Vector2(180.0, 0.0))
	enemy.set_sense_candidate(player)
	_torch(Vector2(180.0, 0.0))
	await _run_for(1.0)

	assert_bool(enemy.get_perception().is_target_visible()).is_true()
	assert_bool(enemy.get_perception().has_last_known()).is_true()


func test_a_creature_walks_to_a_stale_position_not_to_the_player() -> void:
	# The acceptance criterion, in a scene. The creature sees the player, the
	# torch dies, the player moves, and the creature commits to where the player
	# used to be.
	var enemy: Enemy = _enemy(Vector2.ZERO)
	var player: Player = _player(Vector2(180.0, 0.0))
	enemy.set_sense_candidate(player)
	var torch: Torch = _torch(Vector2(180.0, 0.0))
	await _run_for(0.5)

	var spotted_at: Vector2 = enemy.get_perception().get_last_known_position()
	assert_bool(enemy.get_perception().is_target_visible()).is_true()

	# Darkness falls and the player slips away at a right angle.
	torch.lit = false
	player.global_position = Vector2(180.0, 320.0)
	await _run_for(1.0)

	assert_bool(enemy.get_perception().is_target_visible()).is_false()
	(
		assert_vector(enemy.get_perception().get_last_known_position())
		. override_failure_message("the creature tracked a player it could not see")
		. is_equal(spotted_at)
	)
	# And it is heading for the stale spot, away from where the player actually is.
	assert_float(enemy.global_position.y).is_less(120.0)


func test_a_creature_gives_up_once_its_memory_expires() -> void:
	var enemy: Enemy = _enemy(Vector2.ZERO)
	enemy.definition = load(RATTLER).duplicate(true)
	enemy.definition.perception_profile = load(RATTLER).perception_profile.duplicate(true)
	enemy.definition.perception_profile.memory_seconds = 0.5

	var player: Player = _player(Vector2(140.0, 0.0))
	enemy.set_sense_candidate(player)
	var torch: Torch = _torch(Vector2(140.0, 0.0))
	await _run_for(0.4)
	assert_bool(enemy.get_perception().has_last_known()).is_true()

	# The player must actually leave. Standing still in the dark while a creature
	# walks to your last known position gets you found by its dark sight, which
	# is correct: darkness hides you, it does not make you untouchable.
	torch.lit = false
	player.global_position = Vector2(1200.0, 0.0)
	await _run_for(1.5)

	assert_bool(enemy.get_perception().has_last_known()).is_false()


# --- Disengaging through a door --------------------------------------------


func test_a_shut_door_breaks_a_pursuit() -> void:
	# A wall with a gap, and a door that fills it. The creature sees the player
	# through the open doorway, the door shuts, and the pursuit ends.
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(80.0, -160.0, 16.0, 128.0))
	wall.append_array(Occlusion.rect_to_segments(Rect2(80.0, 32.0, 16.0, 128.0)))
	_controller.set_blocker(self, wall)

	var door: Door = auto_free(load("res://src/scenes/interactables/door.tscn").instantiate())
	door.panel = Rect2(-8.0, -32.0, 16.0, 64.0)
	_root.add_child(door)
	door.global_position = Vector2(88.0, 0.0)
	door.closed = false

	var enemy: Enemy = _enemy(Vector2.ZERO)
	var player: Player = _player(Vector2(200.0, 0.0))
	enemy.set_sense_candidate(player)
	_torch(Vector2(200.0, 0.0))
	await _run_for(0.6)

	(
		assert_bool(enemy.get_perception().is_target_visible())
		. override_failure_message("the creature should see through an open doorway")
		. is_true()
	)
	var known_before: Vector2 = enemy.get_perception().get_last_known_position()

	# The player shuts the door behind them and keeps going.
	door.closed = true
	player.global_position = Vector2(400.0, 0.0)
	await _run_for(1.0)

	(
		assert_bool(enemy.get_perception().is_target_visible())
		. override_failure_message("a shut door must break line of sight")
		. is_false()
	)
	assert_vector(enemy.get_perception().get_last_known_position()).is_equal(known_before)


# --- Fighting --------------------------------------------------------------


func test_a_creature_closes_on_a_player_it_can_see() -> void:
	var enemy: Enemy = _enemy(Vector2.ZERO)
	var player: Player = _player(Vector2(220.0, 0.0))
	enemy.set_sense_candidate(player)
	_torch(Vector2(220.0, 0.0))

	var start: float = enemy.global_position.x
	await _run_for(1.5)

	assert_float(enemy.global_position.x).is_greater(start + 20.0)
	assert_int(enemy.state).is_not_equal(Enemy.State.IDLE)


func test_a_creature_attacks_a_player_it_reaches() -> void:
	var enemy: Enemy = _enemy(Vector2.ZERO)
	var player: Player = _player(Vector2(28.0, 0.0))
	enemy.set_sense_candidate(player)
	_torch(Vector2(28.0, 0.0))

	await _run_for(2.5)

	(
		assert_float(player.get_combatant().get_health().get_ratio())
		. override_failure_message("a creature standing on the player never landed a blow")
		. is_less(1.0)
	)


func test_a_player_can_kill_a_creature() -> void:
	var enemy: Enemy = _enemy(Vector2(0.0, 32.0))
	var player: Player = _player(Vector2.ZERO)
	enemy.set_sense_candidate(player)
	await _settle()

	var attack: AttackDefinition = load(HEAVY_SWING)
	for i in 6:
		enemy.receive_attack(attack.make_packet(player.global_position))

	assert_bool(enemy.get_combatant().is_dead()).is_true()
	assert_int(enemy.state).is_equal(Enemy.State.DEAD)


func test_a_dead_creature_stops_acting_and_stops_blocking_the_way() -> void:
	var enemy: Enemy = _enemy(Vector2(0.0, 32.0))
	var player: Player = _player(Vector2.ZERO)
	enemy.set_sense_candidate(player)
	await _settle()

	var attack: AttackDefinition = load(HEAVY_SWING)
	for i in 8:
		enemy.receive_attack(attack.make_packet(player.global_position))
	await _settle()

	assert_int(enemy.state).is_equal(Enemy.State.DEAD)
	assert_vector(enemy.velocity).is_equal(Vector2.ZERO)
	assert_int(enemy.collision_layer).is_equal(0)


func test_blunt_damage_kills_a_skeleton_faster_than_piercing() -> void:
	# The design bible rule, end to end through a real creature.
	var player: Player = _player(Vector2.ZERO)
	var blunt_target: Enemy = _enemy(Vector2(0.0, 80.0))
	var pierce_target: Enemy = _enemy(Vector2(0.0, 160.0))
	blunt_target.set_sense_candidate(player)
	pierce_target.set_sense_candidate(player)
	await _settle()

	var blunt: DamagePacket = DamagePacket.new(20.0, DamageType.Kind.BLUNT, 0.0)
	var pierce: DamagePacket = DamagePacket.new(20.0, DamageType.Kind.PIERCE, 0.0)
	blunt_target.receive_attack(blunt)
	pierce_target.receive_attack(pierce)

	assert_float(blunt_target.get_combatant().get_health().get_current()).is_less(
		pierce_target.get_combatant().get_health().get_current()
	)


# --- Hearing ---------------------------------------------------------------


func test_a_loud_noise_sends_a_creature_to_investigate() -> void:
	var enemy: Enemy = _enemy(Vector2.ZERO)
	var player: Player = _player(Vector2(220.0, 0.0))
	enemy.set_sense_candidate(player)
	await _settle()

	assert_bool(enemy.get_perception().has_last_known()).is_false()

	NoiseBus.announce(_root, Vector2(220.0, 0.0), 400.0, &"crash")
	await _run_for(0.8)

	assert_bool(enemy.get_perception().has_last_known()).is_true()
	assert_int(enemy.state).is_equal(Enemy.State.INVESTIGATE)
	# Investigating, not attacking: it heard something, it did not see anyone.
	assert_bool(enemy.get_perception().is_target_visible()).is_false()


func test_a_creature_does_not_hear_its_own_noise() -> void:
	var enemy: Enemy = _enemy(Vector2.ZERO)
	await _settle()

	var event: NoiseEvent = NoiseEvent.new(Vector2(40.0, 0.0), 600.0, &"swing")
	event.source = enemy
	_bus.emit_noise(event)
	await _settle()

	assert_bool(enemy.get_perception().has_last_known()).is_false()


func test_being_struck_reveals_the_direction_of_the_blow() -> void:
	# Whatever it can see, a creature knows it was hit and from where.
	var enemy: Enemy = _enemy(Vector2.ZERO)
	await _settle()

	var packet: DamagePacket = DamagePacket.new(5.0, DamageType.Kind.SLASH, 0.0)
	packet.origin = Vector2(60.0, 0.0)
	enemy.receive_attack(packet)

	assert_bool(enemy.get_perception().has_last_known()).is_true()
	assert_vector(enemy.get_perception().get_last_known_position()).is_equal(Vector2(60.0, 0.0))
