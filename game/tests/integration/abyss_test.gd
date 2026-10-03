extends GdUnitTestSuite
## The Spider Abyss: webs that hold a delver and are torn, a weaver whose bite webs, a lurker
## that hangs from the ceiling out of reach until something it sees passes beneath, the
## Spider Spine and what it does to a body, and the spiders built in code.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const WEB_SCENE: String = "res://src/scenes/interactables/web_snare.tscn"
const SPIDER: String = "res://src/resources/enemies/cave_spider.tres"
const WEAVER: String = "res://src/resources/enemies/web_weaver.tres"
const LURKER: String = "res://src/resources/enemies/abyss_lurker.tres"
const SPINE: String = "res://src/resources/items/organs/spider_spine.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1010)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _enemy(path: String, at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(path)
	_root.add_child(enemy)
	enemy.global_position = at
	return enemy


func _player(at: Vector2) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	player.input_enabled = false
	return player


func _web() -> WebSnare:
	var web: WebSnare = auto_free(load(WEB_SCENE).instantiate())
	_root.add_child(web)
	web.global_position = Vector2(600.0, 600.0)
	return web


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


# --- Webs ------------------------------------------------------------------------


func test_a_web_holds_a_delver_and_is_torn() -> void:
	var player: Player = _player(Vector2.ZERO)
	var web: WebSnare = _web()
	assert_array(web.drawn_fixtures()).contains_exactly([&"web_armed"])
	web.spring(player)
	assert_bool(player.snare.is_held()).is_true()
	assert_float(player.snare.speed_multiplier()).is_equal(web.keeps)
	assert_bool(web.is_armed()).is_false()
	assert_array(web.drawn_fixtures()).contains_exactly([&"web_torn"])


func test_a_web_costs_no_health() -> void:
	var player: Player = _player(Vector2.ZERO)
	var before: float = player.get_combatant().get_health().get_current()
	_web().spring(player)
	assert_float(player.get_combatant().get_health().get_current()).is_equal(before)


func test_both_looks_of_a_web_are_modelled() -> void:
	assert_bool(PropModels.has_model(&"web_armed")).is_true()
	assert_bool(PropModels.has_model(&"web_torn")).is_true()
	assert_bool(PropModels.model_of(&"web_armed").lying).is_true()


func test_a_weaver_s_bite_webs_whoever_it_lands_on() -> void:
	var player: Player = _player(Vector2.ZERO)
	var weaver: EnemyDefinition = load(WEAVER)
	player.receive_attack(weaver.attack.make_packet(Vector2(50.0, 0.0)))
	assert_bool(player.snare.is_held()).is_true()
	assert_float(player.snare.speed_multiplier()).is_equal(weaver.attack.snare_keeps)


func test_a_cave_spider_s_bite_poisons_and_does_not_web() -> void:
	var player: Player = _player(Vector2.ZERO)
	var spider: EnemyDefinition = load(SPIDER)
	player.receive_attack(spider.attack.make_packet(Vector2(40.0, 0.0)))
	assert_bool(player.get_combatant().get_poison().is_poisoned()).is_true()
	assert_bool(player.snare.is_held()).is_false()


# --- The lurker ------------------------------------------------------------------


func test_a_lurker_hangs_from_the_ceiling_out_of_reach() -> void:
	var lurker: Enemy = _enemy(LURKER, Vector2.ZERO)
	assert_bool(lurker.is_hanging()).is_true()
	assert_float(lurker.lift).is_equal(1.0)
	assert_int(lurker.collision_layer).is_equal(0)
	assert_bool(lurker.is_in_group(Enemy.GROUP)).is_false()


func test_a_lurker_drops_on_what_it_sees_beneath_it() -> void:
	var lurker: Enemy = _enemy(LURKER, Vector2.ZERO)
	var player: Player = _player(Vector2(50.0, 0.0))
	lurker.set_sense_candidate(player)
	await _wait(1.5)
	assert_bool(lurker.is_hanging()).is_false()
	assert_bool(lurker.is_in_group(Enemy.GROUP)).is_true()
	assert_int(lurker.collision_layer).is_not_equal(0)
	# Landed by now: the drop takes under half a second.
	assert_float(lurker.lift).is_equal(0.0)


func test_a_lurker_lets_what_passes_out_of_reach_go_by() -> void:
	var lurker: Enemy = _enemy(LURKER, Vector2.ZERO)
	var player: Player = _player(Vector2(200.0, 0.0))
	lurker.set_sense_candidate(player)
	await _wait(1.0)
	assert_bool(lurker.is_hanging()).is_true()


func test_a_lurker_is_drawn_up_on_the_ceiling_upside_down() -> void:
	var lurker: Enemy = _enemy(LURKER, Vector2.ZERO)
	var view: CreatureView = auto_free(CreatureView.new())
	add_child(view)
	view.show_as(&"abyss_lurker")
	view.update(0.016, lurker, &"idle", Vector3.ZERO, Color.WHITE, false)
	var rig: Node3D = view.get_child(0)
	assert_float(rig.position.y * view.global_transform.basis.get_scale().y).is_greater(2.0)
	assert_float(absf(rig.basis.get_euler().z)).is_equal_approx(PI, 0.01)


# --- The Spider Spine ------------------------------------------------------------


func test_the_spine_is_a_tradeoff() -> void:
	var spine: OrganItem = load(SPINE)
	assert_array(spine.describe_problems()).is_empty()
	assert_float(spine.healing_taken).is_less(1.0)


func test_with_the_spine_webs_cannot_hold_and_poison_mostly_passes() -> void:
	var player: Player = _player(Vector2.ZERO)
	OrganEffects.apply_to_body(player, load(SPINE))
	_web().spring(player)
	assert_bool(player.snare.is_held()).is_false()
	player.get_combatant().take_poison(8.0)
	assert_float(player.get_combatant().get_poison().get_left()).is_equal_approx(2.0, 0.001)
	var supplies: Supplies = player.get_node("%Supplies")
	assert_float(supplies.healing_taken).is_equal(0.5)


func test_taking_the_spine_out_puts_the_body_back() -> void:
	var player: Player = _player(Vector2.ZERO)
	OrganEffects.apply_to_body(player, load(SPINE))
	OrganEffects.apply_to_body(player, null)
	assert_float(player.snare.hold).is_equal(1.0)
	assert_float(player.get_combatant().poison_taken).is_equal(1.0)
	assert_float((player.get_node("%Supplies") as Supplies).healing_taken).is_equal(1.0)


func test_the_spine_says_what_it_does() -> void:
	var spine: OrganItem = load(SPINE)
	var lines: PackedStringArray = PackedStringArray()
	for line in ItemDescription.describe(ItemInstance.new(spine)):
		lines.append(line.text)
	assert_str(" ".join(lines)).contains("Webs cannot hold you")
	assert_str(" ".join(lines)).contains("Draughts heal")


# --- The spiders -----------------------------------------------------------------


func test_every_spider_is_built_in_code_with_eight_legs() -> void:
	for path in [SPIDER, WEAVER, LURKER]:
		var id: StringName = (load(path) as EnemyDefinition).id
		assert_bool(CreatureModels.has_model(id)).is_true()
		var legs: int = 0
		for part in CreatureModels.parts_of(id):
			if part.role == CreatureModels.Role.SWEEP:
				legs += 1
		assert_int(legs).is_equal(8)


func test_spiders_come_in_their_sizes() -> void:
	assert_float(CreatureModels.height_of(&"abyss_lurker")).is_greater(
		CreatureModels.height_of(&"web_weaver")
	)
	assert_float(CreatureModels.height_of(&"web_weaver")).is_greater(
		CreatureModels.height_of(&"cave_spider")
	)
	assert_int((load(SPIDER) as EnemyDefinition).pack_size).is_greater(1)
