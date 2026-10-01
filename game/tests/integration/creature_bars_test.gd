extends GdUnitTestSuite
## Health bars over creatures: shown for a creature that is hurt or fighting, and never
## for one the darkness hides or one that is dead.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const RATTLER: String = "res://src/resources/enemies/skeleton_rattler.tres"
const HULK: String = "res://src/resources/enemies/bone_hulk.tres"

var _root: Node2D = null
var _bars: CreatureBars = null


func before_test() -> void:
	RunState.reset()
	RunState.start_run(4321)
	_root = auto_free(Node2D.new())
	add_child(_root)
	_bars = auto_free(CreatureBars.new())
	add_child(_bars)


func after_test() -> void:
	RunState.reset()


func _creature(path: String = RATTLER) -> Enemy:
	var creature: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	creature.definition = load(path)
	_root.add_child(creature)
	return creature


func _hurt(creature: Enemy, amount: float) -> void:
	creature.get_combatant().get_health().apply(DamagePacket.new(amount, DamageType.Kind.SLASH))


func test_a_creature_that_has_not_been_touched_shows_no_bar() -> void:
	var creature: Enemy = _creature()
	await get_tree().process_frame
	assert_bool(creature.is_visible_in_tree()).is_true()
	assert_array(_bars.shown_creatures()).not_contains([creature])


func test_a_hurt_creature_shows_a_bar() -> void:
	var creature: Enemy = _creature()
	await get_tree().process_frame
	_hurt(creature, 3.0)
	assert_float(creature.get_combatant().get_health().get_ratio()).is_less(1.0)
	assert_array(_bars.shown_creatures()).contains([creature])


func test_a_creature_fighting_the_player_shows_its_bar_unhurt() -> void:
	var creature: Enemy = _creature()
	await get_tree().process_frame
	creature.state = Enemy.State.CHASE
	assert_array(_bars.shown_creatures()).contains([creature])


func test_a_creature_the_dark_hides_shows_no_bar() -> void:
	var creature: Enemy = _creature()
	await get_tree().process_frame
	_hurt(creature, 3.0)
	# What [Concealable] does to a creature nobody can see.
	creature.visible = false
	assert_array(_bars.shown_creatures()).not_contains([creature])


func test_the_dead_show_no_bar() -> void:
	var creature: Enemy = _creature()
	await get_tree().process_frame
	_hurt(creature, 100000.0)
	assert_bool(creature.get_combatant().is_dead()).is_true()
	assert_array(_bars.shown_creatures()).not_contains([creature])


func test_a_creature_freed_with_its_bar_draining_is_let_go_of() -> void:
	var creature: Enemy = _creature()
	await get_tree().process_frame
	_hurt(creature, 3.0)
	# Drawn once, so its bar has a trail to drain.
	_bars.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var trail: Dictionary = _bars.get("_trail")
	assert_bool(trail.has(creature)).is_true()
	creature.free()
	await get_tree().process_frame
	assert_int(trail.size()).is_equal(0)


func test_a_bigger_creature_has_a_longer_bar() -> void:
	var rattler: Enemy = _creature(RATTLER)
	var hulk: Enemy = _creature(HULK)
	await get_tree().process_frame
	assert_float(CreatureBars.bar_width(hulk)).is_greater(CreatureBars.bar_width(rattler))
