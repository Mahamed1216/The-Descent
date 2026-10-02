extends GdUnitTestSuite
## Crates and barrels that open and break, shields that guard, and the draught a
## delver drinks, in the scenes the game runs.

const CRATE_PROP: String = "res://src/resources/props/crate.tres"
const CRATE_SCENE: String = "res://src/scenes/interactables/loot_crate.tscn"
const PROP_ATLAS: String = "res://assets/props/dungeon_props.png"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const BUCKLER: String = "res://src/resources/items/shields/bone_buckler.tres"
const TORCH: String = "res://src/resources/items/lights/pitch_torch.tres"
const DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"
const ROPE: String = "res://src/resources/items/supplies/climbing_rope.tres"
const SKULL: String = "res://src/resources/items/trophies/rattler_skull.tres"

var _root: Node2D
var _bus: NoiseBus
var _heard: Array[StringName] = []


func before_test() -> void:
	RunState.reset()
	RunState.start_run(9191)
	_root = auto_free(Node2D.new())
	add_child(_root)
	_bus = auto_free(NoiseBus.new())
	_root.add_child(_bus)
	_heard.clear()
	_bus.noise_emitted.connect(func(event: NoiseEvent) -> void: _heard.append(event.kind))


func after_test() -> void:
	RunState.reset()


## A crate standing at [param at], holding [param table], or its own table.
func _crate(at: Vector2 = Vector2(200, 200), source_id: int = 0) -> LootCrate:
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = load(CRATE_PROP)
	placement.position = at
	var crate: LootCrate = load(CRATE_SCENE).instantiate()
	crate.source_id = source_id
	crate.position = at
	crate.setup(placement, LitTexture.load_from(PROP_ATLAS))
	_root.add_child(crate)
	return crate


func _drops() -> Array[GroundItem]:
	var found: Array[GroundItem] = []
	for child in _root.get_children():
		if child is GroundItem and not child.is_queued_for_deletion():
			found.append(child)
	return found


func _names(items: Array) -> Array[String]:
	var names: Array[String] = []
	for item in items:
		names.append((item as ItemInstance).get_display_name())
	return names


func _blow(amount: float) -> DamagePacket:
	return DamagePacket.new(amount, DamageType.Kind.BLUNT, 0.0)


# --- Crates ------------------------------------------------------------------------


func test_a_crate_opens_with_the_interact_key_and_stays_open() -> void:
	var crate: LootCrate = _crate()
	assert_str(crate.get_prompt(null)).is_equal("Open crate")
	assert_bool(crate.interact(null)).is_true()

	assert_bool(crate.is_searched()).is_true()
	assert_bool(crate.is_broken()).is_false()
	assert_str(String(crate.drawn_art())).is_equal("crate_broken")
	assert_bool(crate.can_interact(null)).is_false()
	assert_array(_heard).contains([&"search"])


func test_a_crate_breaks_under_enough_blows_and_not_before() -> void:
	var crate: LootCrate = _crate()
	var toughness: float = crate.definition.toughness

	crate.take_blow(_blow(toughness * 0.5))
	assert_bool(crate.is_searched()).is_false()
	assert_float(crate.toughness_left()).is_equal_approx(toughness * 0.5, 0.001)
	assert_array(_heard).contains([&"knock"])

	crate.take_blow(_blow(toughness * 0.5))
	assert_bool(crate.is_broken()).is_true()
	assert_bool(crate.is_searched()).is_true()
	assert_str(String(crate.drawn_art())).is_equal("crate_broken")
	# Loud: heard further than prising it open would be.
	assert_array(_heard).contains([&"break"])
	assert_float(LootCrate.BREAK_LOUDNESS).is_greater(LootCrate.OPEN_LOUDNESS)


func test_breaking_and_opening_give_the_same_roll() -> void:
	# Choosing between them is choosing who hears you, never a better drop.
	var opened: LootCrate = _crate(Vector2(200, 200), 3)
	var expected: Array[String] = _names(opened.roll_loot())
	var broken: LootCrate = _crate(Vector2(600, 200), 3)
	assert_array(_names(broken.roll_loot())).is_equal(expected)


func test_a_broken_crate_stands_in_nobodys_way() -> void:
	var crate: LootCrate = _crate()
	var body: HitBody = crate.get_node("Footprint")
	assert_int(body.collision_layer & WallGeometry.WORLD_LAYER).is_not_equal(0)
	assert_int(body.collision_layer & HitBody.BREAKABLE_LAYER).is_not_equal(0)

	crate.take_blow(_blow(crate.definition.toughness))
	assert_int(body.collision_layer).is_equal(0)


func test_a_blow_on_splinters_does_nothing_more() -> void:
	var crate: LootCrate = _crate()
	crate.take_blow(_blow(crate.definition.toughness))
	var dropped: int = _drops().size()
	_heard.clear()
	var outcome: DefenceOutcome = crate.get_node("Footprint").receive_attack(_blow(50.0))
	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.HIT)
	assert_int(_drops().size()).is_equal(dropped)
	assert_array(_heard).is_empty()


func test_the_players_swing_looks_for_breakable_things() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var sensor: Area2D = player.get_node("AttackSensor")
	assert_int(sensor.collision_mask & HitBody.BREAKABLE_LAYER).is_not_equal(0)


# --- Shields -----------------------------------------------------------------------


func test_a_shield_in_the_off_hand_is_how_the_player_guards() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var equipment: Equipment = player.get_node("Equipment")
	var combat: Combatant = player.get_combatant()
	var own: BlockProfile = combat.block_profile

	var buckler: ItemInstance = ItemInstance.new(load(BUCKLER))
	var displaced: ItemInstance = equipment.get_loadout().equip(ItemSlot.Slot.OFFHAND, buckler)
	equipment.refresh()
	assert_object(combat.block_profile).is_same((load(BUCKLER) as ShieldItem).guard)
	assert_object(combat.get_guard()).is_not_null()

	# Putting it down gives the player their own guard back.
	equipment.get_loadout().equip(ItemSlot.Slot.OFFHAND, displaced)
	equipment.refresh()
	assert_object(combat.block_profile).is_same(own)


func test_a_shield_and_a_torch_want_the_same_hand() -> void:
	var torch: LightItem = load(TORCH)
	var buckler: ShieldItem = load(BUCKLER)
	assert_int(torch.slot).is_equal(buckler.slot)
	assert_bool(torch.occupies_a_hand()).is_true()


func test_a_shield_is_drawn_on_the_player_and_raised_to_guard() -> void:
	# Playtesting read the sheet's guard pose, a sword coming up, as the sword doing the
	# blocking: the shield was never drawn at all.
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var held: HeldShield = player.get_node("HeldShield")
	assert_str(String(held.shield_id())).is_empty()

	var equipment: Equipment = player.get_node("Equipment")
	equipment.get_loadout().equip(ItemSlot.Slot.OFFHAND, ItemInstance.new(load(BUCKLER)))
	equipment.refresh()
	assert_str(String(held.shield_id())).is_equal("bone_buckler")

	player.facing = Facing.Direction.SOUTH
	var carried: Rect2 = held.shield_rect()
	assert_bool(carried.has_area()).is_true()
	player.get_combatant().get_guard().raise_guard(0.0)
	assert_bool(held.is_raised()).is_true()
	var raised: Rect2 = held.shield_rect()
	# Bigger, and brought across in front of the body rather than hanging at the side.
	assert_float(raised.get_area()).is_greater(carried.get_area())
	assert_float(absf(raised.get_center().x)).is_less(absf(carried.get_center().x))


func test_a_shield_is_behind_the_body_when_the_player_faces_away() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var equipment: Equipment = player.get_node("Equipment")
	equipment.get_loadout().equip(ItemSlot.Slot.OFFHAND, ItemInstance.new(load(BUCKLER)))
	equipment.refresh()
	var held: HeldShield = player.get_node("HeldShield")
	var body: Node = player.get_node("Visual")

	player.facing = Facing.Direction.NORTH
	await get_tree().process_frame
	assert_int(held.get_index()).is_less(body.get_index())
	player.facing = Facing.Direction.SOUTH
	await get_tree().process_frame
	assert_int(held.get_index()).is_greater(body.get_index())


func test_guarding_behind_a_shield_goes_at_the_shields_pace_not_the_blades() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var equipment: Equipment = player.get_node("Equipment")
	var blade: float = player.guard_move_multiplier()
	assert_float(blade).is_equal(player.weapon.block_move_multiplier)

	var buckler: ShieldItem = load(BUCKLER)
	equipment.get_loadout().equip(ItemSlot.Slot.OFFHAND, ItemInstance.new(buckler))
	equipment.refresh()
	assert_float(player.guard_move_multiplier()).is_equal(buckler.block_move_multiplier)


# --- Drinking ----------------------------------------------------------------------


func _hurt_player() -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var health: HealthPool = player.get_combatant().get_health()
	health.apply(DamagePacket.new(health.get_capacity() * 0.9, DamageType.Kind.BLUNT, 0.0))
	return player


func test_drinking_heals_three_quarters_and_uses_the_draught_up() -> void:
	var player: Player = _hurt_player()
	var health: HealthPool = player.get_combatant().get_health()
	var equipment: Equipment = player.get_node("Equipment")
	assert_int(equipment.count_draughts()).is_equal(1)
	var told: Array[String] = []
	player.told.connect(func(text: String) -> void: told.append(text))

	assert_bool(player.get_supplies().drink()).is_true()
	assert_float(health.get_ratio()).is_equal_approx(0.85, 0.001)
	assert_int(equipment.count_draughts()).is_equal(0)
	assert_array(told).contains(["You drink a healing draught."])


func test_nothing_is_drunk_at_full_health_or_from_an_empty_bag() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var told: Array[String] = []
	player.told.connect(func(text: String) -> void: told.append(text))
	assert_bool(player.get_supplies().drink()).is_false()
	assert_int(player.get_node("Equipment").count_draughts()).is_equal(1)

	var health: HealthPool = player.get_combatant().get_health()
	# Hurt past what one draught restores, so the second finds the bag empty
	# rather than the player whole.
	health.apply(DamagePacket.new(health.get_capacity() * 0.9, DamageType.Kind.BLUNT, 0.0))
	player.get_supplies().drink()
	assert_bool(player.get_supplies().drink()).is_false()
	assert_array(told).contains(["You are not hurt.", "You have nothing to drink."])


func test_the_draught_chosen_in_the_pack_is_the_one_drunk() -> void:
	var player: Player = _hurt_player()
	var equipment: Equipment = player.get_node("Equipment")
	var bought: ItemInstance = ItemInstance.new(load(DRAUGHT))
	equipment.get_inventory().try_add(bought)
	assert_bool(player.get_supplies().use(bought)).is_true()
	# The one lent for the run is still there; the one picked is gone.
	assert_int(equipment.count_draughts()).is_equal(1)
	assert_bool(equipment.get_inventory().get_items().has(bought)).is_false()


func test_a_belt_key_uses_the_lent_draught_before_one_carried_in() -> void:
	var player: Player = _hurt_player()
	var equipment: Equipment = player.get_node("Equipment")
	var bought: ItemInstance = ItemInstance.new(load(DRAUGHT))
	equipment.get_inventory().try_add(bought)
	var key: InputEventAction = InputEventAction.new()
	key.action = GameSettings.BELT_KEYS[0]
	key.pressed = true
	player._unhandled_input(key)
	assert_int(equipment.count_draughts()).is_equal(1)
	assert_bool(equipment.get_inventory().get_items().has(bought)).is_true()


func test_a_belt_slot_with_none_left_says_so() -> void:
	var player: Player = _hurt_player()
	var told: Array[String] = []
	player.told.connect(func(text: String) -> void: told.append(text))
	player.get_supplies().use_kind(&"climbing_rope")
	assert_array(told).contains(["You have no climbing rope left."])


func test_only_draughts_and_ropes_are_used_from_the_pack() -> void:
	assert_bool(Supplies.is_usable(load(DRAUGHT))).is_true()
	assert_bool(Supplies.is_usable(load(ROPE))).is_true()
	assert_bool(Supplies.is_usable(load(SKULL))).is_false()
	assert_bool(Supplies.is_usable(load(BUCKLER))).is_false()


func test_q_drinks_and_the_hud_counts_what_is_left() -> void:
	assert_bool(InputMap.has_action("drink")).is_true()
	assert_str(RunHud.key_label(&"drink")).is_equal("Q")

	var built: Node2D = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(built)
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: RunHud = built.get_node("%RunHud")
	# The draught is on the first slot of the belt until the player moves it.
	assert_str(String(Settings.data.belt[0])).is_equal("healing_draught")
	assert_int(hud.get_belt_counts()[0]).is_equal(1)
