extends GdUnitTestSuite
## The Void: curses that make every blow land harder until blessed water lifts them, blows that
## land harder at a back, assassins that are shadows until close and blink away, rifts that
## lead across the floor, gloom that swallows light, sigils, and the Oracle Brain.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const RIFT_SCENE: String = "res://src/scenes/interactables/rift.tscn"
const SIGIL_SCENE: String = "res://src/scenes/interactables/curse_sigil.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const ASSASSIN: String = "res://src/resources/enemies/void_assassin.tres"
const WITCH: String = "res://src/resources/enemies/hollow_witch.tres"
const HORROR: String = "res://src/resources/enemies/rift_horror.tres"
const ITEMS: String = "res://src/resources/items/"

var _controller: VisibilityController
var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1616)
	_controller = auto_free(VisibilityController.new())
	_controller.vision_profile = VisionProfile.new()
	_controller.track_explored = false
	add_child(_controller)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _player(at: Vector2) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	player.input_enabled = false
	return player


func _enemy(path: String, at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(path)
	_root.add_child(enemy)
	enemy.global_position = at
	return enemy


func _run_for(seconds: float) -> void:
	for frame in int(seconds * 60.0):
		await get_tree().physics_frame


# --- Curses ----------------------------------------------------------------------


func test_a_curse_makes_every_blow_land_harder_and_wears_off() -> void:
	var curse: Curse = Curse.new()
	assert_float(curse.damage_multiplier()).is_equal(1.0)
	curse.lay(10.0)
	assert_float(curse.damage_multiplier()).is_greater(1.2)
	curse.lay(80.0)
	assert_float(curse.get_left()).is_equal(Curse.LONGEST)
	curse.tick(Curse.LONGEST + 1.0)
	assert_bool(curse.is_cursed()).is_false()


func test_a_cursed_body_takes_more_from_the_same_blow() -> void:
	var clean: Player = _player(Vector2.ZERO)
	var cursed: Player = _player(Vector2(600.0, 0.0))
	await get_tree().physics_frame
	cursed.get_combatant().curse.lay(20.0)
	for player in [clean, cursed]:
		var packet: DamagePacket = DamagePacket.new(20.0, DamageType.Kind.BLUNT, 0.0)
		packet.origin = player.global_position + player.get_facing_vector() * 50.0
		player.receive_attack(packet)
	var clean_lost: float = 130.0 - clean.get_combatant().get_health().get_current()
	var cursed_lost: float = 130.0 - cursed.get_combatant().get_health().get_current()
	assert_float(cursed_lost).is_greater(clean_lost * 1.2)


func test_a_witch_s_hex_curses_what_it_lands_on() -> void:
	var player: Player = _player(Vector2.ZERO)
	var hex: AttackDefinition = (load(WITCH) as EnemyDefinition).attack
	assert_bool(hex.is_loosed()).is_true()
	var packet: DamagePacket = hex.make_packet(
		player.global_position + player.get_facing_vector() * 80.0
	)
	player.receive_attack(packet)
	assert_bool(player.get_combatant().curse.is_cursed()).is_true()


func test_blessed_water_lifts_a_curse_and_a_healing_draught_does_not() -> void:
	var water: DraughtItem = load(ITEMS + "consumables/blessed_water.tres")
	var draught: DraughtItem = load(ITEMS + "consumables/healing_draught.tres")
	assert_bool(water.lifts_curse).is_true()
	assert_bool(draught.lifts_curse).is_false()
	assert_array(water.describe_problems()).is_empty()


func test_a_sigil_curses_whoever_steps_on_it_and_is_spent() -> void:
	var player: Player = _player(Vector2(500.0, 500.0))
	var sigil: CurseSigil = auto_free(load(SIGIL_SCENE).instantiate())
	_root.add_child(sigil)
	assert_array(sigil.drawn_fixtures()).contains_exactly([&"sigil_armed"])
	sigil.spring(player)
	assert_bool(player.get_combatant().curse.is_cursed()).is_true()
	assert_bool(sigil.is_armed()).is_false()
	assert_array(sigil.drawn_fixtures()).contains_exactly([&"sigil_spent"])


# --- Backs and assassins ---------------------------------------------------------


func test_a_backstab_lands_harder_from_behind() -> void:
	var facing_it: Player = _player(Vector2.ZERO)
	var turned_away: Player = _player(Vector2(600.0, 0.0))
	await get_tree().physics_frame
	var knives: AttackDefinition = (load(ASSASSIN) as EnemyDefinition).attack
	assert_float(knives.backstab).is_greater(1.5)
	var ahead: Vector2 = facing_it.global_position + facing_it.get_facing_vector() * 60.0
	facing_it.receive_attack(knives.make_packet(ahead))
	var behind: Vector2 = turned_away.global_position - turned_away.get_facing_vector() * 60.0
	turned_away.receive_attack(knives.make_packet(behind))
	var front_lost: float = 130.0 - facing_it.get_combatant().get_health().get_current()
	var back_lost: float = 130.0 - turned_away.get_combatant().get_health().get_current()
	assert_float(back_lost).is_greater(front_lost * 2.0)


func test_an_assassin_is_a_shadow_until_it_is_close() -> void:
	var assassin: Enemy = _enemy(ASSASSIN, Vector2.ZERO)
	var player: Player = _player(Vector2(400.0, 0.0))
	_controller.set_viewer(player)
	await _run_for(0.1)
	var visual: CanvasItem = assassin.get_node("Visual")
	assert_bool(visual.visible).is_false()
	player.global_position = Vector2(100.0, 0.0)
	await _run_for(0.1)
	assert_bool(visual.visible).is_true()


func test_a_blink_goes_only_to_open_floor_and_never_through_stone() -> void:
	WallGeometry.build(_root, [Rect2(200.0, -200.0, 64.0, 400.0)], _controller)
	var horror: Enemy = _enemy(HORROR, Vector2.ZERO)
	assert_float(horror.definition.blink_reach).is_greater(0.0)
	await get_tree().physics_frame
	assert_bool(horror.blink_to(Vector2(400.0, 0.0))).is_false()
	assert_bool(horror.blink_to(Vector2(232.0, 0.0))).is_false()
	assert_vector(horror.global_position).is_equal(Vector2.ZERO)
	assert_bool(horror.blink_to(Vector2(0.0, 300.0))).is_true()
	assert_vector(horror.global_position).is_equal(Vector2(0.0, 300.0))


# --- Rifts and gloom -------------------------------------------------------------


func test_a_rift_carries_a_delver_to_its_twin_and_then_rests() -> void:
	var player: Player = _player(Vector2(800.0, 800.0))
	var here: Rift = auto_free(load(RIFT_SCENE).instantiate())
	var there: Rift = auto_free(load(RIFT_SCENE).instantiate())
	_root.add_child(here)
	_root.add_child(there)
	here.global_position = Vector2(100.0, 100.0)
	there.global_position = Vector2(900.0, 100.0)
	Rift.join(here, there)
	assert_bool(here.carry(player)).is_true()
	assert_vector(player.global_position).is_equal(Vector2(900.0, 100.0))
	assert_bool(there.is_open()).is_false()
	assert_bool(here.is_open()).is_false()


func test_gloom_swallows_a_carried_light() -> void:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	torch.radius = 300.0
	torch.gloom = Gloom.KEEPS
	# What the game reveals by shrinks with it, not only what is drawn.
	assert_float(torch.get_light_source().radius).is_equal_approx(300.0 * Gloom.KEEPS, 0.01)
	torch.gloom = 1.0
	assert_float(torch.get_light_source().radius).is_equal_approx(300.0, 0.01)


func test_every_void_piece_is_modelled() -> void:
	for kind in [&"rift", &"gloom", &"sigil_armed", &"sigil_spent", &"curse_orb"]:
		assert_bool(PropModels.has_model(kind)).is_true()
	assert_float(PropModels.model_of(&"gloom").opacity).is_less(1.0)


# --- The Oracle Brain and the voidglass dagger -----------------------------------


func test_the_oracle_brain_senses_eyes_and_opens_the_body_to_harm() -> void:
	var brain: OrganItem = load(ITEMS + "organs/oracle_brain.tres")
	assert_array(brain.describe_problems()).is_empty()
	var seeing: VisionProfile = OrganEffects.compose(VisionProfile.new(), brain)
	assert_float(seeing.creature_sense_radius).is_equal(brain.senses_creatures)
	var player: Player = _player(Vector2.ZERO)
	OrganEffects.apply_to_body(player, brain)
	assert_float(player.get_combatant().damage_taken).is_greater(1.0)
	OrganEffects.apply_to_body(player, null)
	assert_float(player.get_combatant().damage_taken).is_equal(1.0)


func test_a_sensed_creature_glints_through_a_wall_unnoticing() -> void:
	WallGeometry.build(_root, [Rect2(100.0, -200.0, 64.0, 400.0)], _controller)
	var player: Player = _player(Vector2.ZERO)
	var witch: Enemy = _enemy(WITCH, Vector2(250.0, 0.0))
	witch.set_physics_process(false)
	_controller.set_viewer(player)
	await _run_for(0.2)
	var visual: Node = witch.get_node("Visual")
	assert_bool(visual.call("_should_glint")).is_false()
	_controller.vision_profile.creature_sense_radius = 320.0
	assert_bool(visual.call("_should_glint")).is_true()


func test_the_voidglass_dagger_is_made_for_backs() -> void:
	var dagger: WeaponItem = load(ITEMS + "weapons/voidglass_dagger.tres")
	assert_array(dagger.describe_problems()).is_empty()
	assert_float(dagger.heavy.backstab).is_greater(2.0)
	assert_bool(HeldModels.builds(dagger.id)).is_true()
	assert_bool(LootModels.builds(&"void_shard")).is_true()
	assert_bool(LootModels.builds(&"oracle_brain")).is_true()


func test_the_void_s_creatures_are_built_in_code() -> void:
	for path in [ASSASSIN, WITCH, HORROR]:
		var id: StringName = (load(path) as EnemyDefinition).id
		assert_bool(CreatureModels.has_model(id)).is_true()
	assert_float(CreatureModels.height_of(&"rift_horror")).is_greater(2.0)
