extends GdUnitTestSuite
## The moments the first lessons are told (decision 0060), and above all the darkness rule: a hint
## follows only from what the player is shown, so a creature, a gate or the stairs the dark hides
## is never a moment, however near.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const RATTLER: String = "res://src/resources/enemies/skeleton_rattler.tres"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const ITEM_SCENE: String = "res://src/scenes/items/ground_item.tscn"

var _controller: VisibilityController = null
var _viewer: Node2D = null
var _watch: HintWatch = null


func before_test() -> void:
	RunState.reset()
	RunState.start_run(2468)
	_controller = auto_free(VisibilityController.new())
	var profile: VisionProfile = VisionProfile.new()
	profile.view_distance = 480.0
	profile.dark_vision_radius = 0.0
	profile.personal_glow_radius = 0.0
	_controller.vision_profile = profile
	add_child(_controller)
	_viewer = auto_free(Node2D.new())
	add_child(_viewer)
	_controller.set_viewer(_viewer)
	_watch = auto_free(HintWatch.new())
	_watch.book = HintBook.new()
	_watch.visibility = _controller
	_watch.set_process(false)
	add_child(_watch)


func after_test() -> void:
	RunState.reset()
	# The hints told in a test are the test's: every setting goes back to its default.
	Settings.change(GameSettings.new())


## Lets the controller run its pass, so what is concealed is up to date.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _creature(at: Vector2) -> Enemy:
	var creature: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	creature.definition = load(RATTLER)
	add_child(creature)
	creature.global_position = at
	return creature


func _torch(at: Vector2) -> Torch:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	add_child(torch)
	torch.global_position = at
	torch.radius = 90.0
	torch.lit = true
	return torch


func _offered(id: StringName) -> bool:
	return _watch.book.waiting().has(id) or _watch.book.showing() == id


func _hud() -> RunHud:
	var hud: RunHud = auto_free(RunHud.new())
	add_child(hud)
	_watch.hud = hud
	return hud


func test_a_creature_in_the_dark_is_never_a_moment() -> void:
	var creature: Enemy = _creature(Vector2(120.0, 0.0))
	await _settle()
	_watch.look()
	assert_bool(creature.get_node("Concealable").is_concealed()).is_true()
	(
		assert_bool(_offered(HintBook.CREATURE))
		. override_failure_message("a hint told of a creature the dark hides")
		. is_false()
	)


func test_a_creature_lit_and_in_sight_is_the_moment_for_its_hint() -> void:
	_creature(Vector2(120.0, 0.0))
	_torch(Vector2(120.0, 0.0))
	await _settle()
	_watch.look()
	assert_bool(_offered(HintBook.CREATURE)).is_true()


func test_a_lit_creature_behind_a_wall_is_never_a_moment() -> void:
	_controller.set_blocker(self, Occlusion.rect_to_segments(Rect2(60.0, -120.0, 16.0, 240.0)))
	_creature(Vector2(160.0, 0.0))
	_torch(Vector2(160.0, 0.0))
	await _settle()
	_watch.look()
	assert_bool(_offered(HintBook.CREATURE)).is_false()


func test_a_dead_creature_is_not_the_moment_for_the_creature_hint() -> void:
	var creature: Enemy = _creature(Vector2(120.0, 0.0))
	_torch(Vector2(120.0, 0.0))
	creature.get_combatant().get_health().apply(DamagePacket.new(100000.0, DamageType.Kind.SLASH))
	await _settle()
	_watch.look()
	assert_bool(_offered(HintBook.CREATURE)).is_false()


func test_the_gate_unlit_or_behind_a_wall_is_never_a_moment_and_seen_it_is() -> void:
	var gate: Node2D = auto_free(Node2D.new())
	add_child(gate)
	gate.global_position = Vector2(200.0, 0.0)
	_watch.watch_landmark(gate, HintBook.GATE, Vector2(40.0, 40.0))
	await _settle()
	_watch.look()
	assert_bool(_offered(HintBook.GATE)).is_false()

	# Lit, but a wall between.
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(80.0, -200.0, 16.0, 400.0))
	_controller.set_blocker(self, wall)
	var torch: Torch = _torch(Vector2(200.0, 0.0))
	await _settle()
	_watch.look()
	assert_bool(_offered(HintBook.GATE)).is_false()

	# The wall gone: lit and in sight.
	_controller.set_blocker(self, PackedVector2Array())
	await _settle()
	_watch.look()
	assert_bool(_offered(HintBook.GATE)).is_true()
	torch.lit = false


func test_online_only_what_the_server_shows_is_a_moment() -> void:
	_watch.visibility = null
	(
		_watch
		. notice_shown(
			[
				"junk",
				{"id": 4, "kind": "creature", "state": {"dead": true}},
				{"id": 5, "kind": "door", "state": {}},
			]
		)
	)
	assert_bool(_offered(HintBook.CREATURE)).is_false()
	_watch.notice_shown([{"id": 6, "kind": "creature", "state": {"x": 10.0}}])
	assert_bool(_offered(HintBook.CREATURE)).is_true()
	_watch.notice_shown([{"id": 7, "kind": "exit"}, {"id": 8, "kind": "stairs", "state": 3}])
	assert_bool(_offered(HintBook.GATE)).is_true()
	assert_bool(_offered(HintBook.STAIRS)).is_true()


func test_the_use_prompt_on_a_door_or_something_to_search_is_the_moment() -> void:
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	var item: GroundItem = auto_free(load(ITEM_SCENE).instantiate())
	var target: Array = [door]
	_watch.target_of = func() -> Node: return target[0]
	_watch.look()
	assert_bool(_offered(HintBook.DOORS)).is_true()
	target[0] = item
	_watch.look()
	assert_bool(_offered(HintBook.SEARCH)).is_true()
	target[0] = null
	_watch.look()
	assert_bool(_offered(HintBook.PACK)).is_false()


func test_searching_brings_the_pack_and_pressing_does_what_a_hint_says() -> void:
	var item: GroundItem = auto_free(load(ITEM_SCENE).instantiate())
	_watch.target_of = func() -> Node: return item
	_watch.book.offer(HintBook.TORCH)
	_watch.book.tick(0.016)
	_watch.notice_pressed(&"torch_toggle")
	_watch.book.tick(HintBook.AT_LEAST + 0.05)
	assert_str(String(_watch.book.showing())).is_empty()
	_watch.notice_pressed(&"interact")
	assert_bool(_offered(HintBook.PACK)).is_true()


func test_hurt_and_winded_are_moments_and_whole_is_not() -> void:
	var combatant: Combatant = auto_free(Combatant.new())
	add_child(combatant)
	var stamina: StaminaPool = StaminaPool.new(StaminaProfile.new())
	_watch.combatant = combatant
	_watch.stamina = stamina
	_watch.look()
	assert_bool(_offered(HintBook.DRAUGHT)).is_false()
	assert_bool(_offered(HintBook.STAMINA)).is_false()
	var health: HealthPool = combatant.get_health()
	health.apply(DamagePacket.new(health.get_capacity() * 0.6, DamageType.Kind.SLASH))
	stamina.drain(stamina.get_capacity() * 0.6)
	_watch.look()
	assert_bool(_offered(HintBook.DRAUGHT)).is_true()
	assert_bool(_offered(HintBook.STAMINA)).is_true()


func test_a_hint_waits_while_the_floor_is_named_or_covered_then_shows_and_is_kept() -> void:
	var hud: RunHud = _hud()
	var covered: Array = [false]
	_watch.covered = func() -> bool: return covered[0]
	hud.announce("THE CATACOMBS", "floor 1")
	_watch.begin()
	_watch._process(0.1)
	assert_array(hud.get_hint()).is_empty()
	assert_bool(Settings.data.hints_seen.has(HintBook.TORCH)).is_false()

	hud.set("_banner_left", 0.0)
	covered[0] = true
	_watch._process(0.1)
	assert_array(hud.get_hint()).is_empty()

	covered[0] = false
	_watch._process(0.1)
	_watch._process(HintBook.FADE_IN)
	var shown: PackedStringArray = hud.get_hint()
	assert_int(shown.size()).is_equal(2)
	assert_str(shown[0]).contains("[%s]" % RunHud.input_label(&"torch_toggle"))
	# Told once it reached the screen, and kept for every later run.
	assert_bool(Settings.data.hints_seen.has(HintBook.TORCH)).is_true()
	var later: HintBook = HintBook.new(Settings.data.hints_seen, true)
	assert_bool(later.offer(HintBook.TORCH)).is_false()


func test_a_death_is_told_over_the_banner_and_anything_covering_the_floor() -> void:
	var hud: RunHud = _hud()
	_watch.covered = func() -> bool: return true
	hud.announce("You died in the dark.", "")
	assert_bool(_watch.notice_death()).is_true()
	_watch._process(0.1)
	_watch._process(HintBook.FADE_IN)
	assert_str(hud.get_hint()[0]).starts_with("Dead.")
	# Told once: the next death waits on nothing.
	var watch: HintWatch = auto_free(HintWatch.new())
	add_child(watch)
	assert_bool(watch.notice_death()).is_false()


func test_with_hints_off_nothing_is_told() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.hints_enabled = false
	Settings.change(settings)
	var watch: HintWatch = auto_free(HintWatch.new())
	add_child(watch)
	watch.begin()
	assert_bool(watch.notice_death()).is_false()
	assert_array(watch.book.waiting()).is_empty()
