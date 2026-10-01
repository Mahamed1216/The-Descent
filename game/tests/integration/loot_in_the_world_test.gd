extends GdUnitTestSuite
## Proves loot gets from a table into a bag.
##
## The domain tests prove a table rolls the same items from the same seed. These
## prove the chain actually exists in the world: a searched body scatters what it
## rolled, the item on the floor can be picked up, the bag refuses when full
## rather than swallowing it, and searching bodies in a different order does not
## change what any of them held.

const URN_SCENE: String = "res://src/scenes/interactables/loot_urn.tscn"
const GROUND_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const CUIRASS: String = "res://src/resources/items/armour/knight_cuirass.tres"
const RATTLER_LOOT: String = "res://src/resources/items/loot/rattler_loot.tres"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(8181)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _player() -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	return player


## A searchable with a guaranteed drop, so a legitimately empty roll cannot make
## a test about scattering look like a test about luck.
func _source(source_id: int = 0) -> LootUrn:
	var urn: LootUrn = auto_free(load(URN_SCENE).instantiate())
	urn.loot_table = _table()
	urn.source_id = source_id
	_root.add_child(urn)
	return urn


func _table() -> LootTable:
	var table: LootTable = LootTable.new()
	var entry: LootEntry = LootEntry.new()
	entry.definition = load(SWORD)
	entry.weight = 1.0
	entry.guaranteed = true
	table.entries = [entry]
	table.rolls_min = 0
	table.rolls_max = 0
	table.rarity_table = load("res://src/resources/items/catacombs_rarity_table.tres")
	return table


func _drops() -> Array[GroundItem]:
	var found: Array[GroundItem] = []
	for child in _root.get_children():
		if child is GroundItem:
			found.append(child)
	return found


func _ground(item: ItemInstance) -> GroundItem:
	# Not auto freed: a taken item frees itself, and _root owns whatever is left.
	var ground: GroundItem = load(GROUND_SCENE).instantiate()
	ground.setup(item)
	_root.add_child(ground)
	return ground


func _item(path: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(path))
	item.set_condition(1.0)
	return item


# --- Searching puts loot in the world -----------------------------------------


func test_searching_scatters_what_it_rolled_onto_the_floor() -> void:
	var urn: LootUrn = _source()
	assert_array(_drops()).is_empty()

	urn.interact(_player())

	assert_bool(urn.is_searched()).is_true()
	(
		assert_array(_drops())
		. override_failure_message("a searched source dropped nothing into the world")
		. is_not_empty()
	)


func test_a_source_can_only_be_searched_once() -> void:
	var urn: LootUrn = _source()
	var player: Player = _player()

	urn.interact(player)
	var after_first: int = _drops().size()

	assert_bool(urn.can_interact(player)).is_false()
	assert_bool(urn.interact(player)).is_false()
	assert_int(_drops().size()).is_equal(after_first)


func test_several_drops_do_not_land_on_top_of_each_other() -> void:
	var urn: LootUrn = _source()
	urn.loot_table.entries[0].count_min = 3
	urn.loot_table.entries[0].count_max = 3
	urn.interact(_player())

	var drops: Array[GroundItem] = _drops()
	assert_int(drops.size()).is_equal(3)
	assert_vector(drops[0].global_position).is_not_equal(drops[1].global_position)
	assert_vector(drops[1].global_position).is_not_equal(drops[2].global_position)


func test_an_urn_is_heard_being_opened() -> void:
	# Greed has to be audible: the detour is a decision about who hears you.
	var heard: Array[NoiseEvent] = []
	var bus: NoiseBus = auto_free(NoiseBus.new())
	add_child(bus)
	bus.noise_emitted.connect(func(event: NoiseEvent) -> void: heard.append(event))

	_source().interact(_player())

	assert_array(heard).is_not_empty()
	assert_str(str(heard[0].kind)).is_equal("search")


# --- Picking it up ------------------------------------------------------------


func test_taking_an_item_puts_it_in_the_bag_and_removes_it_from_the_world() -> void:
	var player: Player = _player()
	var equipment: Equipment = player.get_node("Equipment")
	var ground: GroundItem = _ground(_item(CUIRASS))
	var before: int = equipment.get_inventory().get_grid().get_count()

	assert_bool(ground.interact(player)).is_true()
	await get_tree().process_frame

	assert_int(equipment.get_inventory().get_grid().get_count()).is_equal(before + 1)
	(
		assert_bool(is_instance_valid(ground))
		. override_failure_message(
			"a taken item was left in the world, where it stays in interaction targeting"
		)
		. is_false()
	)


func test_a_full_bag_refuses_rather_than_destroying_the_item() -> void:
	var player: Player = _player()
	var grid: InventoryGrid = player.get_node("Equipment").get_inventory().get_grid()
	while grid.place_auto(_item(CUIRASS)) != InventoryGrid.NONE:
		pass

	var ground: GroundItem = _ground(_item(CUIRASS))
	var told: Array[String] = []
	player.told.connect(func(text: String) -> void: told.append(text))
	ground.interact(player)
	await get_tree().process_frame

	(
		assert_bool(is_instance_valid(ground))
		. override_failure_message("a refused pick up destroyed the item anyway")
		. is_true()
	)
	assert_object(ground.get_item()).is_not_null()
	# Said, rather than written over the prompt. The prompt used to become "Bag
	# full" for good, and still said so after the bag had been emptied.
	assert_array(told).contains(["No room in the bag."])
	assert_str(ground.get_prompt(player)).contains("Cuirass")


func test_a_ground_item_is_drawn_as_the_item_it_is() -> void:
	# The tied bundle every drop used to be said nothing about what was in it, and
	# a small item could only be told from another by walking up to it.
	var ground: GroundItem = _ground(_item(CUIRASS))
	assert_str(String(ground.drawn_art())).is_equal("knight_cuirass")
	var drawn: Rect2 = GroundItem.floor_rect(ground.drawn_art())
	assert_bool(drawn.has_area()).is_true()
	assert_float(maxf(drawn.size.x, drawn.size.y)).is_less_equal(GroundItem.FLOOR_BOX.x)


func test_a_small_item_on_the_floor_is_not_shrunk() -> void:
	# The fit only ever makes an icon smaller. The ring-sized things are the ones
	# that were hard to see, and shrinking them further would undo the point.
	var small: Vector2 = Vector2(ItemPainter.region_of(&"pallbearers_cord").size)
	assert_vector(GroundItem.floor_rect(&"pallbearers_cord").size).is_equal(small)


func test_a_ground_item_is_labelled_in_its_rarity() -> void:
	var item: ItemInstance = _item(CUIRASS)
	item.rarity = ItemRarity.Tier.RARE
	var ground: GroundItem = _ground(item)
	assert_str(ground.get_label()).is_equal(item.get_display_name())
	assert_that(ground.get_label_colour()).is_equal(ItemRarity.colour_for(ItemRarity.Tier.RARE))


func test_a_ground_item_names_what_it_is() -> void:
	# The prompt is how a player decides whether the detour was worth it.
	var ground: GroundItem = _ground(_item(CUIRASS))
	assert_str(ground.prompt).contains("Cuirass")


# --- Determinism, which only shows up in play ---------------------------------


func test_searching_in_a_different_order_gives_the_same_drops() -> void:
	# The trap: if every body drew from one shared stream, killing the same
	# skeletons in a different order would change what each of them held. It
	# would pass every unit test and be invisible until two runs were compared.
	var forwards: Array[String] = []
	for source_id in [0, 1, 2]:
		forwards.append(_names(_source(source_id).roll_loot()))

	var backwards: Dictionary = {}
	for source_id in [2, 1, 0]:
		backwards[source_id] = _names(_source(source_id).roll_loot())

	for source_id in [0, 1, 2]:
		(
			assert_str(backwards[source_id])
			. override_failure_message(
				"source %d gave up different loot when searched in another order" % source_id
			)
			. is_equal(forwards[source_id])
		)


func test_bodies_and_urns_do_not_share_a_stream() -> void:
	# Both are loot sources numbered from zero. Without a stream per kind, urn
	# four would mirror body four exactly and a floor's loot would read as a
	# pattern rather than as a place.
	var differences: int = 0

	for source_id in 8:
		var urn: LootUrn = _source(source_id)
		urn.loot_table = load(RATTLER_LOOT)
		var body: LootUrn = _source(source_id)
		body.loot_kind = &"body"
		body.loot_table = load(RATTLER_LOOT)

		if _names(body.roll_loot()) != _names(urn.roll_loot()):
			differences += 1

	(
		assert_int(differences)
		. override_failure_message("every urn gave up exactly what the body of the same index did")
		. is_greater(0)
	)


func test_the_same_seed_gives_the_same_drops() -> void:
	var first: String = _names(_source(4).roll_loot())

	RunState.reset()
	RunState.start_run(8181)
	assert_str(_names(_source(4).roll_loot())).is_equal(first)


func _names(items: Array[ItemInstance]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for item in items:
		parts.append("%s@%d" % [item.definition.id, item.rarity])
	return ",".join(parts)


# --- End to end, from a kill --------------------------------------------------


func test_a_killed_creature_leaves_a_body_that_can_be_searched_for_its_loot() -> void:
	# The whole chain: the creature's own table, activated by its death, rolled
	# from its own index, scattered where it fell and picked up from the floor.
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load("res://src/resources/enemies/skeleton_warrior.tres")
	enemy.loot_source_id = 2
	_root.add_child(enemy)
	await get_tree().process_frame

	var corpse: Corpse = enemy.get_node("Corpse")
	(
		assert_object(corpse.loot_table)
		. override_failure_message("the creature's corpse was given nothing to hold")
		. is_not_null()
	)
	(
		assert_bool(corpse.can_interact(_player()))
		. override_failure_message("a body was lootable before its creature died")
		. is_false()
	)

	enemy.get_combatant().get_health().apply(_lethal(), null)
	await get_tree().process_frame

	var player: Player = _player()
	assert_bool(corpse.can_interact(player)).is_true()
	corpse.interact(player)

	# The warrior's table can legitimately roll nothing, so what is proved here
	# is that the body was searched through the real path, not that it was rich.
	assert_bool(corpse.is_searched()).is_true()
	assert_int(_drops().size()).is_equal(corpse.roll_loot().size())


func _lethal() -> DamagePacket:
	var packet: DamagePacket = DamagePacket.new()
	packet.amount = 10000.0
	packet.kind = DamageType.Kind.BLUNT
	return packet


func test_a_player_can_walk_up_to_a_drop_and_take_it_with_the_interact_key() -> void:
	# The whole feature, through the real path: the sensor finds it, the selector
	# picks it, E takes it. A pickup nothing can reach is not a pickup, and the
	# collision layers that decide it are invisible to every other test here.
	var runner: GdUnitSceneRunner = scene_runner(PLAYER_SCENE)
	runner.simulate_frames(1)
	var player: Player = runner.scene()

	var ground: GroundItem = load(GROUND_SCENE).instantiate()
	ground.setup(_item(CUIRASS))
	player.get_parent().add_child(ground)
	# Directly ahead of the default southward facing, inside interaction range.
	ground.global_position = player.global_position + Vector2(0.0, 28.0)
	# The target is chosen in the physics tick, and simulate_frames advances idle
	# frames. A fixed four frames can hold no physics tick under a loaded suite,
	# which failed this test twice in full runs and never alone. Waiting for the
	# condition, bounded, keeps the assertion exactly as strict.
	for i in 40:
		if player.get_interaction_target() == ground:
			break
		await runner.simulate_frames(1)

	(
		assert_object(player.get_interaction_target())
		. override_failure_message("the player could not see a drop lying right in front of them")
		. is_same(ground)
	)

	var grid: InventoryGrid = player.get_node("Equipment").get_inventory().get_grid()
	# Counted from what the bag already held: every run is issued a draught.
	var before: int = grid.get_count()
	runner.simulate_key_pressed(KEY_E)
	await runner.simulate_frames(4)

	(
		assert_int(grid.get_count())
		. override_failure_message("pressing interact on a drop did not put it in the bag")
		. is_equal(before + 1)
	)
	assert_bool(is_instance_valid(ground)).is_false()


func test_a_drop_never_lands_in_a_wall_or_down_a_pit() -> void:
	# The scatter is a fixed ring, so a body that dies with its back to a wall, or
	# at the edge of a chasm, would drop its loot where nobody can ever pick it up.
	var stone: StaticBody2D = auto_free(StaticBody2D.new())
	stone.collision_layer = WallGeometry.WORLD_LAYER
	stone.collision_mask = 0
	var shape: CollisionShape2D = CollisionShape2D.new()
	var box: RectangleShape2D = RectangleShape2D.new()
	box.size = Vector2(200.0, 200.0)
	shape.shape = box
	shape.position = Vector2(100.0, 0.0)
	stone.add_child(shape)
	_root.add_child(stone)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Hard against the stone, so most of the ring is inside it.
	var urn: LootUrn = _source()
	urn.global_position = Vector2(-4.0, 0.0)
	urn.interact(_player())
	await get_tree().physics_frame

	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.collision_mask = WallGeometry.WORLD_LAYER
	var drops: int = 0
	for child in _root.get_children():
		if not child is GroundItem:
			continue
		drops += 1
		query.position = (child as GroundItem).global_position
		(
			assert_array(_root.get_world_2d().direct_space_state.intersect_point(query, 1))
			. override_failure_message("a drop landed inside the stone at %s" % query.position)
			. is_empty()
		)
	assert_int(drops).is_greater(0)
