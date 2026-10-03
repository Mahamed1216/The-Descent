extends GdUnitTestSuite
## The Dragon Crypt: fire that burns on after the blow, put out by rolling; jets of flame
## that keep their own time and light the dark while they roar; embers that light what they
## cross; a drake that reaches as far as its breath; and dragonscale.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const JET_SCENE: String = "res://src/scenes/interactables/flame_jet.tscn"
const DRAKELING: String = "res://src/resources/enemies/crypt_drakeling.tres"
const SALAMANDER: String = "res://src/resources/enemies/crypt_salamander.tres"
const DRAKE: String = "res://src/resources/enemies/crypt_drake.tres"
const ITEMS: String = "res://src/resources/items/"

var _controller: VisibilityController
var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1313)
	_controller = auto_free(VisibilityController.new())
	_controller.vision_profile = VisionProfile.new()
	_controller.track_explored = false
	add_child(_controller)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	Input.action_release("dodge")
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


func _run_for(seconds: float) -> void:
	for frame in int(seconds * 60.0):
		await get_tree().physics_frame


# --- Fire ------------------------------------------------------------------------


func test_a_burning_bite_sets_a_delver_alight_and_it_burns_fast() -> void:
	var player: Player = _player(Vector2.ZERO)
	var bite: AttackDefinition = (load(DRAKELING) as EnemyDefinition).attack
	player.receive_attack(bite.make_packet(Vector2(40.0, 0.0)))
	var burning: PoisonMeter = player.get_combatant().get_burning()
	assert_bool(burning.is_poisoned()).is_true()
	assert_float(burning.rate).is_greater(PoisonMeter.RATE)


func test_burning_goes_on_burning_and_costs_health_as_it_does() -> void:
	var player: Player = _player(Vector2.ZERO)
	await get_tree().physics_frame
	var combat: Combatant = player.get_combatant()
	var before: float = combat.get_health().get_current()
	combat.take_fire(16.0)
	await _run_for(1.0)
	assert_bool(combat.get_burning().is_poisoned()).is_true()
	assert_float(before - combat.get_health().get_current()).is_between(5.0, 11.0)
	await _run_for(1.5)
	assert_bool(combat.get_burning().is_poisoned()).is_false()


func test_rolling_puts_the_flames_out() -> void:
	var player: Player = _player(Vector2.ZERO)
	await get_tree().physics_frame
	player.get_combatant().take_fire(30.0)
	player.input_enabled = true
	Input.action_press("dodge")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("dodge")
	assert_bool(player.get_combatant().get_burning().is_poisoned()).is_false()


func test_a_draught_does_not_put_out_fire() -> void:
	var player: Player = _player(Vector2.ZERO)
	await get_tree().physics_frame
	var combat: Combatant = player.get_combatant()
	combat.get_health().apply(DamagePacket.new(40.0, DamageType.Kind.BLUNT))
	combat.take_fire(30.0)
	var supplies: Supplies = player.get_node("%Supplies")
	supplies.drink()
	assert_bool(combat.get_burning().is_poisoned()).is_true()


func test_a_salamander_takes_no_fire() -> void:
	var salamander: Enemy = _enemy(SALAMANDER, Vector2.ZERO)
	salamander.get_combatant().take_fire(30.0)
	assert_bool(salamander.get_combatant().get_burning().is_poisoned()).is_false()


# --- Flame jets ------------------------------------------------------------------


func test_a_jet_keeps_its_time_cold_then_glowing_then_roaring() -> void:
	var jet: FlameJet = auto_free(load(JET_SCENE).instantiate())
	_root.add_child(jet)
	assert_int(jet.phase_at(0.0)).is_equal(FlameJet.Phase.COLD)
	assert_int(jet.phase_at(jet.period - jet.burning - 0.1)).is_equal(FlameJet.Phase.GLOWING)
	assert_int(jet.phase_at(jet.period - 0.1)).is_equal(FlameJet.Phase.ROARING)
	assert_bool(jet.is_armed()).is_true()


func test_a_roaring_jet_lights_the_dark_and_burns_who_stands_in_it() -> void:
	var player: Player = _player(Vector2(600.0, 600.0))
	var jet: FlameJet = auto_free(load(JET_SCENE).instantiate())
	_root.add_child(jet)
	jet.global_position = Vector2(600.0, 600.0)
	await get_tree().physics_frame
	jet.spring(null)
	await _run_for(0.6)
	assert_int(jet.get_phase()).is_equal(FlameJet.Phase.ROARING)
	var light: Torch = jet.get_node("FireLight")
	assert_bool(light.lit).is_true()
	assert_bool(player.get_combatant().get_burning().is_poisoned()).is_true()
	assert_array(jet.drawn_fixtures()).contains_exactly([&"jet_roaring", &"jet_flame"])


func test_a_cold_jet_gives_no_light() -> void:
	var jet: FlameJet = auto_free(load(JET_SCENE).instantiate())
	_root.add_child(jet)
	var light: Torch = jet.get_node("FireLight")
	assert_bool(light.lit).is_false()


func test_every_look_of_a_jet_and_an_ember_is_modelled() -> void:
	for kind in [&"jet_cold", &"jet_glowing", &"jet_roaring", &"ember"]:
		assert_bool(PropModels.has_model(kind)).is_true()


# --- Embers and the drake --------------------------------------------------------


func test_an_ember_lights_what_it_crosses() -> void:
	var spit: AttackDefinition = (load(SALAMANDER) as EnemyDefinition).attack
	assert_bool(spit.is_loosed()).is_true()
	var ember: Bolt = Bolt.loose(
		_root, Vector2.ZERO, Vector2.RIGHT, 520.0, 400.0, spit.make_packet(Vector2.ZERO), &"ember"
	)
	assert_array(ember.drawn_fixtures()).contains_exactly([&"ember"])
	var light: Torch = ember.get_node("FireLight")
	assert_bool(light.lit).is_true()


func test_a_drake_reaches_as_far_as_its_breath() -> void:
	var drake: Enemy = _enemy(DRAKE, Vector2.ZERO)
	var shape: CircleShape2D = (
		(drake.get_node("AttackSensor/AttackShape") as CollisionShape2D).shape
	)
	assert_float(shape.radius).is_greater_equal(
		drake.definition.attack.reach + HitResolver.BODY_RADIUS
	)
	assert_int(drake.definition.attack.kind).is_equal(DamageType.Kind.FIRE)


func test_the_crypt_s_creatures_are_built_in_code() -> void:
	for path in [DRAKELING, SALAMANDER, DRAKE]:
		var id: StringName = (load(path) as EnemyDefinition).id
		assert_bool(CreatureModels.has_model(id)).is_true()
	assert_float(CreatureModels.height_of(&"crypt_drake")).is_greater(2.0)
	var legs: int = 0
	for part in CreatureModels.parts_of(&"crypt_drakeling"):
		if part.role == CreatureModels.Role.LEG:
			legs += 1
	assert_int(legs).is_equal(4)


# --- Dragonscale and the drakefang -----------------------------------------------


func test_dragonscale_keeps_out_fire() -> void:
	var cuirass: ItemInstance = ItemInstance.new(load(ITEMS + "armour/dragonscale_cuirass.tres"))
	var resists: Resistances = cuirass.get_stats().to_resistances()
	assert_float(resists.multiplier_for(DamageType.Kind.FIRE)).is_less(0.6)


func test_the_dragonscale_set_is_sound_and_rewards_wearing_it_all() -> void:
	var dragonscale: ArmourSet = load(ITEMS + "sets/dragonscale_set.tres")
	assert_array(dragonscale.describe_problems()).is_empty()
	assert_int(dragonscale.tiers_for(4).size()).is_equal(2)
	assert_float(dragonscale.tiers_for(4)[1].reduction_fire).is_greater(0.0)


func test_the_drakefang_burns_what_it_cuts_and_is_held() -> void:
	var blade: WeaponItem = load(ITEMS + "weapons/drakefang_blade.tres")
	assert_array(blade.describe_problems()).is_empty()
	assert_float(blade.light.make_packet(Vector2.ZERO).burn).is_greater(0.0)
	assert_bool(HeldModels.builds(blade.id)).is_true()
	for id in [
		"dragonscale_helm", "dragonscale_cuirass", "dragonscale_gauntlets", "dragonscale_greaves"
	]:
		assert_bool(LootModels.builds(StringName(id))).is_true()
