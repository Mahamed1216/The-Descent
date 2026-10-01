extends GdUnitTestSuite
## Gold on the floor, the quartermaster's supplies in use, and the store in the hub.

const GOLD_SCENE: String = "res://src/scenes/items/gold_pile.tscn"
const URN_SCENE: String = "res://src/scenes/interactables/loot_urn.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const KEY: String = "res://src/resources/items/supplies/skeleton_key.tres"
const ROPE: String = "res://src/resources/items/supplies/climbing_rope.tres"
const SKULL: String = "res://src/resources/items/trophies/rattler_skull.tres"
const RARITY: String = "res://src/resources/items/catacombs_rarity_table.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(4321)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()
	SceneRouter.enabled = true
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _player() -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	return player


func _give(player: Player, path: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(path))
	player.get_node("Equipment").try_pick_up(item)
	return item


## The rope in [param player]'s bag, or null once it has been climbed.
func _rope_in(player: Player) -> ItemInstance:
	var equipment: Equipment = player.get_node("Equipment")
	return equipment.find_in_bag(func(base: ItemDefinition) -> bool: return base is RopeItem)


func _told(player: Player) -> Array[String]:
	var lines: Array[String] = []
	player.told.connect(func(text: String) -> void: lines.append(text))
	return lines


# --- Gold on the floor -----------------------------------------------------------


func test_a_pile_is_named_by_how_much_is_in_it_and_goes_in_the_purse() -> void:
	var pile: GoldPile = load(GOLD_SCENE).instantiate()
	pile.setup(34)
	_root.add_child(pile)
	assert_str(pile.get_label()).is_equal("Gold (34)")
	assert_str(pile.get_prompt(null)).is_equal("Take 34 gold")

	var player: Player = _player()
	var told: Array[String] = _told(player)
	var before: int = RunState.carried.gold
	assert_bool(pile.interact(player)).is_true()
	assert_int(RunState.carried.gold).is_equal(before + 34)
	assert_array(told).contains(["Took 34 gold."])
	assert_bool(pile.can_interact(player)).is_false()


func test_a_searched_urn_can_tip_out_gold_with_its_loot() -> void:
	var table: LootTable = LootTable.new()
	table.rarity_table = load(RARITY)
	table.nothing_weight = 1.0
	table.gold_chance = 1.0
	table.gold_range = Vector2i(10, 10)
	var urn: LootUrn = auto_free(load(URN_SCENE).instantiate())
	urn.loot_table = table
	_root.add_child(urn)
	urn.interact(null)

	var piles: Array[GoldPile] = []
	for child in _root.get_children():
		if child is GoldPile:
			piles.append(child)
	assert_int(piles.size()).is_equal(1)
	assert_int(piles[0].amount).is_equal(10)


func test_a_floor_lays_its_loose_gold_where_the_plan_says() -> void:
	var config: FloorConfig = load(CONFIG)
	var plan: FloorPlan = FloorGenerator.generate(config, DeterministicRng.new(2468), 1, 2468).plan
	var again: FloorPlan = FloorGenerator.generate(config, DeterministicRng.new(2468), 1, 2468).plan
	var piles: int = 0
	for index in plan.rooms.size():
		assert_array(Array(plan.rooms[index].gold_piles)).is_equal(
			Array(again.rooms[index].gold_piles)
		)
		assert_array(Array(plan.rooms[index].gold_amounts)).is_equal(
			Array(again.rooms[index].gold_amounts)
		)
		piles += plan.rooms[index].gold_piles.size()
		# Never on top of an urn: piles take only the loot points urns left.
		for spot in plan.rooms[index].gold_piles:
			assert_bool(plan.rooms[index].containers.has(spot)).is_false()
	assert_int(piles).is_equal(config.gold_pile_count)


func test_the_hud_shows_the_gold_being_carried() -> void:
	var built: Node2D = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(built)
	await get_tree().process_frame
	RunState.carried.gold = 88
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(built.get_node("%RunHud").get_gold()).is_equal(88)
	assert_int(built.get("_built").gold_piles.size()).is_greater(0)


# --- The skeleton key ------------------------------------------------------------


func test_a_skeleton_key_opens_a_locked_door_and_breaks() -> void:
	var door: Door = auto_free(load(DOOR_SCENE).instantiate())
	door.locked = true
	door.key_id = &"catacomb_key"
	_root.add_child(door)
	var player: Player = _player()
	var told: Array[String] = _told(player)

	assert_str(door.get_prompt(player)).is_equal("Locked")
	_give(player, KEY)
	assert_str(door.get_prompt(player)).is_equal("Unlock with a skeleton key")

	door.interact(player)
	assert_bool(door.closed).is_false()
	assert_bool(door.locked).is_false()
	assert_bool(player.get_supplies().carries_skeleton_key()).is_false()
	assert_array(told).contains(["The skeleton key turns, and snaps in the lock."])


# --- The rope --------------------------------------------------------------------


func test_a_rope_climbed_standing_still_gets_the_player_out() -> void:
	var player: Player = _player()
	_give(player, ROPE)
	var climbed: Array[bool] = []
	player.get_supplies().climbed_out.connect(func() -> void: climbed.append(true))

	assert_bool(player.get_supplies().start_climbing()).is_true()
	assert_bool(player.get_supplies().is_climbing()).is_true()
	var seconds: float = (load(ROPE) as RopeItem).climb_seconds
	for _step in ceili(seconds * 60.0) + 10:
		player.get_supplies().process_climb(Vector2.ZERO, 1.0 / 60.0)
		if not climbed.is_empty():
			break

	assert_array(climbed).is_not_empty()
	assert_object(_rope_in(player)).is_null()


func test_a_step_or_a_blow_brings_a_climber_down() -> void:
	var player: Player = _player()
	_give(player, ROPE)
	var told: Array[String] = _told(player)

	player.get_supplies().start_climbing()
	player.get_supplies().process_climb(Vector2.RIGHT, 1.0 / 60.0)
	assert_bool(player.get_supplies().is_climbing()).is_false()
	assert_array(told).contains(["You let go of the rope."])

	player.get_supplies().start_climbing()
	player.receive_attack(DamagePacket.new(5.0, DamageType.Kind.SLASH, 0.0))
	assert_bool(player.get_supplies().is_climbing()).is_false()
	assert_array(told).contains(["You are pulled back down."])
	# Neither used the rope up.
	assert_object(_rope_in(player)).is_not_null()


func test_no_rope_no_climb() -> void:
	var player: Player = _player()
	var told: Array[String] = _told(player)
	assert_bool(player.get_supplies().start_climbing()).is_false()
	assert_array(told).contains(["You have no rope to climb."])
	assert_bool(InputMap.has_action("climb")).is_true()
	assert_str(RunHud.key_label(&"climb")).is_equal("X")


# --- The quartermaster in the hub ------------------------------------------------


func _hub() -> HubScreen:
	# As the hub's own tests do: no scene changes, and a profile of nobody's.
	SceneRouter.enabled = false
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()
	var hub: HubScreen = auto_free(load(HUB_SCENE).instantiate())
	add_child(hub)
	return hub


func test_buying_from_the_hub_spends_gold_and_stocks_the_stash() -> void:
	var hub: HubScreen = _hub()
	await get_tree().process_frame
	var gold_before: int = Profile.data.gold
	Profile.data.credit_gold(200)
	var stash_before: int = Profile.data.stash.get_count()
	var stock: StoreStock = load(HubScreen.STOCK)

	assert_int(hub.buy(stock.offers[0])).is_equal(Store.Outcome.BOUGHT)
	assert_int(Profile.data.gold).is_equal(gold_before + 200 - stock.offers[0].price)
	assert_int(Profile.data.stash.get_count()).is_equal(stash_before + 1)


func test_selling_what_is_in_hand_pays_gold_and_lets_it_go() -> void:
	var hub: HubScreen = _hub()
	await get_tree().process_frame
	var skull: ItemInstance = ItemInstance.new(load(SKULL))
	Profile.data.deposit(skull)
	var gold_before: int = Profile.data.gold

	# Pick it up the way a player would: a click on the stash cell it went into.
	var cell: Vector2i = Vector2i.ZERO
	for placement in Profile.data.stash.get_placements():
		if placement.item == skull:
			cell = placement.origin
	hub.get_node("%StashView").cell_pressed.emit(cell)
	assert_bool(hub.is_holding_item()).is_true()

	var paid: int = hub.sell_held()
	assert_int(paid).is_equal((load(SKULL) as TrophyItem).value)
	assert_int(Profile.data.gold).is_equal(gold_before + paid)
	assert_bool(hub.is_holding_item()).is_false()
