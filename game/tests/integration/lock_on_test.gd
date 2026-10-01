extends GdUnitTestSuite
## Locking on: only to what can be seen, turning to face it and aiming straight at it
## while locked, and letting go when it dies, gets away, or the dark hides it.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const RATTLER: String = "res://src/resources/enemies/skeleton_rattler.tres"

var _root: Node2D
var _player: Player


func before_test() -> void:
	RunState.reset()
	RunState.start_run(77)
	_root = auto_free(Node2D.new())
	add_child(_root)
	_player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(_player)
	_player.global_position = Vector2.ZERO
	_player.facing = Facing.Direction.EAST


func after_test() -> void:
	RunState.reset()


func _creature(at: Vector2) -> Enemy:
	var creature: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	creature.definition = load(RATTLER)
	_root.add_child(creature)
	creature.global_position = at
	return creature


func _lock() -> LockOn:
	return _player.get_node("LockOn")


func _settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func test_it_locks_on_to_the_creature_ahead_rather_than_the_one_behind() -> void:
	var ahead: Enemy = _creature(Vector2(200.0, 0.0))
	_creature(Vector2(-150.0, 0.0))
	await get_tree().process_frame
	assert_bool(_lock().toggle()).is_true()
	assert_object(_lock().get_target()).is_same(ahead)


func test_nothing_in_reach_is_nothing_to_lock_on_to() -> void:
	_creature(Vector2(LockOn.REACH + 100.0, 0.0))
	await get_tree().process_frame
	assert_bool(_lock().toggle()).is_false()
	assert_object(_lock().get_target()).is_null()


func test_a_creature_the_dark_hides_cannot_be_locked_and_hiding_lets_go() -> void:
	# What [Concealable] does to a creature nobody can see: it is not drawn. A lock that
	# held on would turn the player's body into a compass pointing at it.
	var creature: Enemy = _creature(Vector2(200.0, 0.0))
	await get_tree().process_frame
	creature.visible = false
	assert_bool(_lock().toggle()).is_false()

	creature.visible = true
	assert_bool(_lock().toggle()).is_true()
	creature.visible = false
	await _settle()
	assert_bool(_lock().is_locked()).is_false()


func test_locked_on_the_player_faces_the_target_and_aims_straight_at_it() -> void:
	var creature: Enemy = _creature(Vector2(120.0, 160.0))
	await get_tree().process_frame
	_lock().toggle()
	await _settle()
	var toward: Vector2 = (creature.global_position - _player.global_position).normalized()
	assert_float(_player.get_facing_vector().angle_to(toward)).is_equal_approx(0.0, 0.01)
	assert_int(_player.facing).is_equal(Facing.from_vector(toward, _player.facing))


func test_the_lock_lets_go_when_the_target_gets_away_or_dies() -> void:
	var creature: Enemy = _creature(Vector2(200.0, 0.0))
	await get_tree().process_frame
	_lock().toggle()
	creature.global_position = Vector2(LockOn.HOLD + 50.0, 0.0)
	await _settle()
	assert_bool(_lock().is_locked()).is_false()

	creature.global_position = Vector2(200.0, 0.0)
	assert_bool(_lock().toggle()).is_true()
	creature.get_combatant().get_health().apply(DamagePacket.new(100000.0, DamageType.Kind.SLASH))
	await _settle()
	assert_bool(_lock().is_locked()).is_false()


func test_pressing_the_key_again_lets_go() -> void:
	_creature(Vector2(200.0, 0.0))
	await get_tree().process_frame
	var key: InputEventAction = InputEventAction.new()
	key.action = &"lock_on"
	key.pressed = true
	_player._unhandled_input(key)
	assert_bool(_lock().is_locked()).is_true()
	_player._unhandled_input(key)
	assert_bool(_lock().is_locked()).is_false()


func test_the_marker_is_round_the_target_and_nowhere_without_one() -> void:
	var creature: Enemy = _creature(Vector2(200.0, 0.0))
	var marker: LockMarker = auto_free(LockMarker.new())
	add_child(marker)
	marker.watch(_lock())
	await get_tree().process_frame
	assert_bool(marker.marker_rect().has_area()).is_false()

	_lock().toggle()
	var box: Rect2 = marker.marker_rect()
	assert_bool(box.has_area()).is_true()
	var feet: Vector2 = marker.get_viewport().get_canvas_transform() * creature.global_position
	assert_bool(box.position.x <= feet.x and feet.x <= box.end.x).is_true()
	assert_float(box.end.y).is_greater_equal(feet.y)
