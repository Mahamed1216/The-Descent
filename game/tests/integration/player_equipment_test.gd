extends GdUnitTestSuite
## Proves equipment reaches the actor.
##
## The domain tests prove the composition arithmetic. These prove the [Equipment]
## node pushes the result somewhere it matters: the weapon the player swings, the
## resistances the damage code already consumes, the weight the movement curve
## already understands, and the price of acting. Every one of those was a number
## computed and thrown away until this was wired.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const CUIRASS: String = "res://src/resources/items/armour/knight_cuirass.tres"
const GREAVES: String = "res://src/resources/items/armour/knight_greaves.tres"
const HELM: String = "res://src/resources/items/armour/knight_helm.tres"
const HOOD: String = "res://src/resources/items/armour/assassin_hood.tres"
const JERKIN: String = "res://src/resources/items/armour/assassin_jerkin.tres"
const CORD: String = "res://src/resources/items/armour/pallbearers_cord.tres"
const DAGGER: String = "res://src/resources/items/weapons/bone_dagger.tres"


func before_test() -> void:
	RunState.reset()
	RunState.start_run(77)


func after_test() -> void:
	RunState.reset()


## One runner per test. Two live runners silently abort the whole suite.
func _runner() -> GdUnitSceneRunner:
	var runner: GdUnitSceneRunner = scene_runner(PLAYER_SCENE)
	runner.simulate_frames(1)
	return runner


## A player in the tree without a runner, for tests that need two of them.
func _spawn() -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	add_child(player)
	return player


func _equipment(player: Player) -> Equipment:
	return player.get_node("Equipment")


## A pristine item, so a condition roll cannot make an assertion flaky.
func _item(path: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(path))
	item.set_condition(1.0)
	return item


func _wear(player: Player, paths: Array[String]) -> void:
	var loadout: Loadout = _equipment(player).get_loadout()
	for path in paths:
		var item: ItemInstance = _item(path)
		loadout.equip(item.get_slot(), item)


# --- The weapon comes from the slot -------------------------------------------


func test_the_player_is_armed_by_whatever_is_in_the_weapon_slot() -> void:
	var player: Player = _runner().scene()

	(
		assert_object(player.weapon)
		. override_failure_message("the player was not armed by its own equipment")
		. is_not_null()
	)
	assert_str(str(player.weapon.id)).is_equal("iron_sword")

	var dagger: ItemInstance = _item(DAGGER)
	_equipment(player).get_loadout().equip(ItemSlot.Slot.WEAPON, dagger)

	assert_str(str(player.weapon.id)).is_equal("bone_dagger")


# --- Armour reaches the damage code ------------------------------------------


func test_armour_reaches_the_resistances_the_damage_code_consumes() -> void:
	# The Phase 4 gap: the player had no resistance profile at all and took
	# fully unmitigated damage.
	var player: Player = _runner().scene()
	var combat: Combatant = player.get_combatant()
	var bare: float = combat.resistances.multiplier_for(DamageType.Kind.SLASH)

	_wear(player, [CUIRASS, GREAVES, HELM])

	assert_float(combat.resistances.multiplier_for(DamageType.Kind.SLASH)).is_less(bare)
	assert_float(combat.resistances.multiplier_for(DamageType.Kind.SLASH)).is_greater(0.0)


func test_worn_plate_really_takes_less_damage() -> void:
	var player: Player = _runner().scene()
	var health: HealthPool = player.get_combatant().get_health()

	var packet: DamagePacket = DamagePacket.new()
	packet.amount = 30.0
	packet.kind = DamageType.Kind.SLASH
	packet.blockable = false

	player.receive_attack(packet)
	var bare_loss: float = health.get_capacity() - health.get_current()

	health.reset()
	_wear(player, [CUIRASS, GREAVES, HELM])
	player.receive_attack(packet)
	var armoured_loss: float = health.get_capacity() - health.get_current()

	(
		assert_float(armoured_loss)
		. override_failure_message("plate made no difference to what a blow took off")
		. is_less(bare_loss)
	)
	assert_float(armoured_loss).is_greater(0.0)


func test_equipping_never_writes_back_to_the_authored_resource() -> void:
	# Resistance resources are shared. If composition mutated one, the second run
	# of the game would start behind the first and nothing would say why.
	var player: Player = _runner().scene()
	_wear(player, [CUIRASS, GREAVES, HELM])

	var authored: Resistances = load("res://src/resources/combat/player_resistances.tres")
	assert_float(authored.slash).is_equal_approx(1.0, 0.001)
	assert_object(player.get_combatant().resistances).is_not_same(authored)


# --- Weight and the movement curve -------------------------------------------


func test_a_loaded_bag_really_slows_the_player() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(45)
	var empty_handed: float = player.velocity.length()
	# Near nothing rather than nothing: every run is issued a draught, and a flask
	# weighs a little.
	assert_float(player.carried_load_ratio).is_less(0.05)

	var inventory: Inventory = _equipment(player).get_inventory()
	for path in [CUIRASS, GREAVES, HELM]:
		assert_bool(inventory.try_add(_item(path))).is_true()
	await runner.simulate_frames(45)

	(
		assert_float(player.carried_load_ratio)
		. override_failure_message("a bag full of plate did not register as carried weight")
		. is_greater(0.5)
	)
	assert_float(player.velocity.length()).is_less(empty_handed)


func test_the_accessory_buys_back_carrying_capacity() -> void:
	var player: Player = _runner().scene()
	var equipment: Equipment = _equipment(player)
	var inventory: Inventory = equipment.get_inventory()
	inventory.try_add(_item(CUIRASS))

	var before: float = inventory.get_capacity()
	var burdened: float = player.carried_load_ratio

	_wear(player, [CORD])

	(
		assert_float(inventory.get_capacity())
		. override_failure_message("the accessory that exists to carry more carried nothing")
		. is_greater(before)
	)
	assert_float(player.carried_load_ratio).is_less(burdened)
	# And it is paid for: acting is dearer than it was.
	assert_float(player.stamina_cost_multiplier).is_greater(1.0)


# --- Armour as a decision rather than an upgrade ------------------------------


func test_plate_is_slower_and_dearer_than_leather() -> void:
	# What makes the two sets a choice rather than a ladder. Every one of these
	# three numbers was computed and discarded before the player consumed them.
	# Two plain instances rather than a runner: no input is needed, and a runner
	# alongside a second live player is the shape that has silently aborted
	# whole suites before.
	#
	# No run, either. A run owns one carried loadout and every player in it
	# adopts that same one, which is right in a dungeon and wrong here: both
	# bodies would end up wearing one pile of armour and comparing equal.
	RunState.reset()

	var plate: Player = _spawn()
	var leather: Player = _spawn()
	await get_tree().process_frame

	_wear(plate, [CUIRASS, GREAVES, HELM])
	_wear(leather, [HOOD, JERKIN])

	assert_float(plate.equipment_move_multiplier).is_less(leather.equipment_move_multiplier)
	assert_float(plate.stamina_cost_multiplier).is_greater(leather.stamina_cost_multiplier)
	assert_float(plate.noise_multiplier).is_greater(leather.noise_multiplier)


func test_a_quiet_set_makes_the_player_quieter() -> void:
	var player: Player = _runner().scene()
	assert_float(player.noise_multiplier).is_equal_approx(1.0, 0.001)

	_wear(player, [HOOD, JERKIN])

	assert_float(player.noise_multiplier).is_less(0.8)


# --- Refusals ----------------------------------------------------------------


func test_unequipping_into_a_full_bag_is_refused_rather_than_losing_the_item() -> void:
	var player: Player = _runner().scene()
	var equipment: Equipment = _equipment(player)
	var grid: InventoryGrid = equipment.get_inventory().get_grid()

	while grid.place_auto(_item(HOOD)) != InventoryGrid.NONE:
		pass

	assert_bool(equipment.unequip_to_inventory(ItemSlot.Slot.WEAPON)).is_false()
	assert_object(equipment.get_weapon()).is_not_null()
	assert_object(player.weapon).is_not_null()
