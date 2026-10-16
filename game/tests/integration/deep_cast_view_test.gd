extends GdUnitTestSuite
## The deeper floors' creatures drawn by their Blender models: in the 3D view in place of the
## creature built in code, upside down on the ceiling while a lurker hangs there, a drake's close
## blow swept with its tail as a clip of its own, and a sentinel standing stone still asleep.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const LURKER: String = "res://src/resources/enemies/abyss_lurker.tres"
const DRAKE: String = "res://src/resources/enemies/crypt_drake.tres"
const SENTINEL: String = "res://src/resources/enemies/ancient_sentinel.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1010)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	WorldView.forced = -1
	RunState.reset()


func _enemy(path: String, at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(path)
	_root.add_child(enemy)
	enemy.global_position = at
	return enemy


func _view_of(id: StringName) -> CharacterView:
	var view: CharacterView = auto_free(CharacterView.new())
	add_child(view)
	assert_bool(view.show_as(id)).is_true()
	return view


func _settle(frames: int = 6) -> void:
	for i in frames:
		await get_tree().process_frame


func test_a_deep_creature_is_drawn_as_its_model_and_not_built_in_code() -> void:
	WorldView.forced = 1
	RunState.reset()
	RunState.start_run(1234)
	for floor in 3:
		RunState.descend()
	var level: Node2D = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(level)
	await _settle()
	var player: Player = level.get_node("Player")
	var built: FloorBuilder.Built = level.get("_built")
	var creature: Enemy = null
	for enemy in built.enemies:
		if enemy.definition != null and enemy.definition.id == &"plague_rat":
			creature = enemy
			break
	assert_object(creature).is_not_null()
	if not player.get_torch().lit:
		player.toggle_torch()
	player.global_position = creature.global_position + Vector2(0.0, 56.0)
	await _settle(8)
	var card: CardView = WorldView.find(level).card_of(creature)
	var drawn: CharacterView = null
	for child in card.get_children():
		if child is CharacterView:
			drawn = child
		# The creature built in code is not stood up beside its model.
		if child is CreatureView:
			assert_bool((child as CreatureView).visible).is_false()
	assert_object(drawn).is_not_null()
	assert_bool(drawn.is_visible_in_tree()).is_true()
	assert_str(String(drawn.get_id())).is_equal("plague_rat")


func test_a_lurker_s_model_hangs_upside_down_from_the_ceiling() -> void:
	var lurker: Enemy = _enemy(LURKER, Vector2.ZERO)
	var view: CharacterView = _view_of(&"abyss_lurker")
	view.update(0.016, lurker, &"idle", Vector3.ZERO, Color.WHITE, false)
	assert_float(view.global_position.y).is_equal_approx(CreatureView.CEILING, 0.01)
	assert_float(view.global_transform.basis.y.normalized().y).is_less(-0.99)


func test_a_drake_s_close_blow_is_swept_with_its_tail() -> void:
	var drake: Enemy = _enemy(DRAKE, Vector2.ZERO)
	assert_bool(drake._try_attack(90.0)).is_true()
	var view: CharacterView = _view_of(&"crypt_drake")
	view.update(0.016, drake, &"attack", Vector3.ZERO, Color.WHITE, false)
	assert_str(String(view.get_pose())).is_equal("sweep")


func test_a_sleeping_sentinel_does_not_so_much_as_breathe() -> void:
	var sentinel: Enemy = _enemy(SENTINEL, Vector2.ZERO)
	sentinel.dormant = true
	var view: CharacterView = _view_of(&"ancient_sentinel")
	var player: AnimationPlayer = view.find_child("AnimationPlayer", true, false)
	view.update(0.016, sentinel, &"idle", Vector3.ZERO, Color.WHITE, false)
	var asleep: float = player.current_animation_position
	for frame in 10:
		view.update(0.1, sentinel, &"idle", Vector3.ZERO, Color.WHITE, false)
	assert_float(player.current_animation_position).is_equal_approx(asleep, 0.0001)
	sentinel.dormant = false
	view.update(0.1, sentinel, &"idle", Vector3.ZERO, Color.WHITE, false)
	assert_bool(absf(player.current_animation_position - asleep) > 0.0001).is_true()
