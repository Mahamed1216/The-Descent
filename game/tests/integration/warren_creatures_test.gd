extends GdUnitTestSuite
## The creatures of the Plague Warrens: rats whose bite festers and who take no poison
## themselves, a thief that cuts gold from a purse, runs and drops what it took when it
## falls, and a carrier that bursts into a cloud when it dies. Each built in code and drawn
## by its model in the 3D view; and the loot they give up.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const RAT: String = "res://src/resources/enemies/plague_rat.tres"
const THIEF: String = "res://src/resources/enemies/warren_thief.tres"
const CARRIER: String = "res://src/resources/enemies/plague_carrier.tres"
const MASK: String = "res://src/resources/items/armour/plague_mask.tres"
const ANTIDOTE: String = "res://src/resources/items/consumables/antidote.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(4321)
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


## Kills [param enemy] outright and lets what it leaves behind fall.
func _kill(enemy: Enemy) -> void:
	var health: HealthPool = enemy.get_combatant().get_health()
	enemy.receive_attack(DamagePacket.new(health.get_capacity() * 10.0, DamageType.Kind.BLUNT))
	await get_tree().process_frame
	await get_tree().process_frame


# --- Plague rats -----------------------------------------------------------------


func test_a_rat_s_bite_poisons_whoever_it_lands_on() -> void:
	var player: Player = _player(Vector2.ZERO)
	var rat: EnemyDefinition = load(RAT)
	player.receive_attack(rat.attack.make_packet(Vector2(40.0, 0.0)))
	assert_bool(player.get_combatant().get_poison().is_poisoned()).is_true()


func test_rats_take_none_of_the_poison_they_live_in() -> void:
	var rat: Enemy = _enemy(RAT, Vector2.ZERO)
	rat.get_combatant().take_poison(20.0)
	assert_bool(rat.get_combatant().get_poison().is_poisoned()).is_false()


func test_rats_come_in_packs_and_fight_as_small_as_they_are() -> void:
	var rat: Enemy = _enemy(RAT, Vector2.ZERO)
	assert_int(rat.definition.pack_size).is_greater(1)
	var body: CircleShape2D = (rat.get_node("Body") as CollisionShape2D).shape
	assert_float(body.radius).is_equal(rat.definition.body_radius)
	assert_float(rat.get_combatant().get_health().get_capacity()).is_equal(rat.definition.health)


# --- The warren thief ------------------------------------------------------------


func test_a_thief_cuts_gold_from_the_purse_and_runs() -> void:
	var player: Player = _player(Vector2.ZERO)
	var thief: Enemy = _enemy(THIEF, Vector2(60.0, 0.0))
	RunState.carried.gold = 40
	thief._rob(player)
	var cut: int = thief.definition.steals_gold
	assert_int(RunState.carried.gold).is_equal(40 - cut)
	assert_int(thief.get_stolen()).is_equal(cut)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_int(thief.state).is_equal(Enemy.State.FLEE)


func test_a_thief_takes_no_more_than_the_purse_holds() -> void:
	var player: Player = _player(Vector2.ZERO)
	var thief: Enemy = _enemy(THIEF, Vector2(60.0, 0.0))
	RunState.carried.gold = 4
	thief._rob(player)
	assert_int(RunState.carried.gold).is_equal(0)
	assert_int(thief.get_stolen()).is_equal(4)


func test_a_thief_that_falls_drops_what_it_stole() -> void:
	var player: Player = _player(Vector2.ZERO)
	var thief: Enemy = _enemy(THIEF, Vector2(200.0, 0.0))
	RunState.carried.gold = 40
	thief._rob(player)
	await _kill(thief)
	var piles: Array[Node] = _root.find_children("*", "GoldPile", false, false)
	assert_int(piles.size()).is_equal(1)
	assert_int((piles[0] as GoldPile).amount).is_equal(thief.definition.steals_gold)
	assert_int(thief.get_stolen()).is_equal(0)


func test_a_creature_that_steals_nothing_drops_no_purse() -> void:
	var rat: Enemy = _enemy(RAT, Vector2(200.0, 0.0))
	await _kill(rat)
	assert_array(_root.find_children("*", "GoldPile", false, false)).is_empty()


# --- The plague carrier ----------------------------------------------------------


func test_a_carrier_bursts_into_a_cloud_when_it_dies() -> void:
	var carrier: Enemy = _enemy(CARRIER, Vector2(300.0, 0.0))
	await _kill(carrier)
	var clouds: Array[Node] = _root.find_children("*", "PoisonCloud", false, false)
	assert_int(clouds.size()).is_equal(1)
	var cloud: PoisonCloud = clouds[0]
	assert_float(cloud.radius).is_equal(carrier.definition.death_cloud_radius)
	assert_vector(cloud.global_position).is_equal(Vector2(300.0, 0.0))


func test_only_a_carrier_bursts() -> void:
	var thief: Enemy = _enemy(THIEF, Vector2(300.0, 0.0))
	await _kill(thief)
	assert_array(_root.find_children("*", "PoisonCloud", false, false)).is_empty()


# --- Their models ----------------------------------------------------------------


## Each is built in code, and drawn from its model made in Blender where the 3D view can.
func test_every_warren_creature_is_built_in_code_and_modelled() -> void:
	for path in [RAT, THIEF, CARRIER]:
		var id: StringName = (load(path) as EnemyDefinition).id
		assert_bool(CreatureModels.has_model(id)).is_true()
		assert_bool(CharacterModels.has_model(id)).is_true()
		var parts: Array[CreatureModels.Part] = CreatureModels.parts_of(id)
		assert_int(parts.size()).is_greater_equal(4)
		for part in parts:
			assert_object(part.mesh).is_not_null()
			assert_int(part.mesh.get_surface_count()).is_greater(0)


func test_a_creature_built_in_code_names_itself_for_the_3d_view() -> void:
	var rat: Enemy = _enemy(RAT, Vector2.ZERO)
	await get_tree().process_frame
	var visual: Node2D = rat.get_node("Visual")
	assert_str(String(visual.get_meta(CharacterArt.CHARACTER, &""))).is_equal("plague_rat")
	assert_str(String(visual.get_meta(CharacterArt.POSE, &""))).is_equal("idle")


func test_a_creature_view_walks_strikes_and_falls() -> void:
	var rat: Enemy = _enemy(RAT, Vector2.ZERO)
	var view: CreatureView = auto_free(CreatureView.new())
	add_child(view)
	assert_bool(view.show_as(&"plague_rat")).is_true()
	assert_int(view.get_part_nodes().size()).is_equal(CreatureModels.parts_of(&"plague_rat").size())
	rat.velocity = Vector2(120.0, 0.0)
	rat.set_facing(Vector2.RIGHT)
	view.update(0.1, rat, &"walk", Vector3.ZERO, Color.WHITE, false)
	# Facing east, the body has turned a quarter round from facing south.
	assert_float(view.get_yaw()).is_equal_approx(PI * 0.5, 0.001)
	var leg: MeshInstance3D = view.get_part_nodes()[2]
	assert_bool(leg.basis.is_equal_approx(Basis.IDENTITY)).is_false()
	for frame in 20:
		view.update(0.05, rat, &"death", Vector3.ZERO, Color.WHITE, false)
	assert_str(String(view.get_pose())).is_equal("death")
	var rig: Node3D = view.get_child(0)
	assert_float(absf(rig.basis.get_euler().z)).is_equal_approx(PI * 0.5, 0.01)


# --- Their loot ------------------------------------------------------------------


func test_a_plague_mask_keeps_out_most_of_a_dose() -> void:
	var mask: ItemInstance = ItemInstance.new(load(MASK))
	var resists: Resistances = mask.get_stats().to_resistances()
	assert_float(resists.multiplier_for(DamageType.Kind.POISON)).is_less(0.75)
	assert_float(resists.multiplier_for(DamageType.Kind.SLASH)).is_greater(0.9)


func test_an_antidote_clears_the_blood() -> void:
	var antidote: DraughtItem = load(ANTIDOTE)
	assert_float(antidote.heal_ratio).is_greater(0.0)
	assert_array(antidote.describe_problems()).is_empty()
