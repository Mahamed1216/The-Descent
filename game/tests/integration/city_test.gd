extends GdUnitTestSuite
## The Ancient City: one-of-a-kind items that always roll whole and plain, a blade that gives
## light while it is held, inscriptions whose history is carried out alive or lost with a
## death, sentinels asleep among the statues, lamplighters that carry their own light, wards
## that flare and ring, and revenant guards.

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const INSCRIPTION_SCENE: String = "res://src/scenes/interactables/inscription.tscn"
const GLYPH_SCENE: String = "res://src/scenes/interactables/alarm_glyph.tscn"
const SENTINEL: String = "res://src/resources/enemies/ancient_sentinel.tres"
const LAMPLIGHTER: String = "res://src/resources/enemies/lamplighter.tres"
const REVENANT: String = "res://src/resources/enemies/revenant_guard.tres"
const ITEMS: String = "res://src/resources/items/"
const SUNBLADE: String = ITEMS + "weapons/sunblade.tres"
const CROWN: String = ITEMS + "armour/crown_of_the_last_king.tres"
const LAMP: String = ITEMS + "lights/lamp_of_the_ancients.tres"
const RARITY: String = ITEMS + "catacombs_rarity_table.tres"

var _controller: VisibilityController
var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1919)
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


func _lights_under(node: Node) -> int:
	var count: int = 0
	for child in node.get_children():
		if child is Torch:
			count += 1
	return count


# --- One of a kind -----------------------------------------------------------------


func test_a_unique_always_rolls_whole_at_its_best_and_without_affixes() -> void:
	var pool: Array[AffixDefinition] = [load(ITEMS + "affixes/keen.tres") as AffixDefinition]
	var table: RarityTable = load(RARITY)
	for path in [SUNBLADE, CROWN, LAMP]:
		var definition: ItemDefinition = load(path)
		assert_bool(definition.unique).is_true()
		assert_array(definition.describe_problems()).is_empty()
		for seed_value in range(1, 21):
			var item: ItemInstance = ItemFactory.roll(
				definition,
				ItemRarity.Tier.COMMON,
				19,
				pool,
				table,
				DeterministicRng.new(seed_value)
			)
			assert_int(item.rarity).is_equal(ItemRarity.Tier.NAMED_UNIQUE)
			assert_float(item.quality).is_equal(1.0)
			assert_float(item.condition).is_equal(1.0)
			assert_array(item.affixes).is_empty()


func test_an_ordinary_item_still_rolls_as_it_did() -> void:
	var sword: ItemDefinition = load(ITEMS + "weapons/iron_sword.tres")
	assert_bool(sword.unique).is_false()
	var item: ItemInstance = ItemFactory.roll(
		sword, ItemRarity.Tier.RARE, 3, [], load(RARITY), DeterministicRng.new(7)
	)
	assert_int(item.rarity).is_equal(ItemRarity.Tier.RARE)


func test_a_unique_says_it_is_one_of_a_kind() -> void:
	var item: ItemInstance = ItemFactory.roll(
		load(SUNBLADE), ItemRarity.Tier.COMMON, 19, [], load(RARITY), DeterministicRng.new(1)
	)
	var said: PackedStringArray = PackedStringArray()
	for line in ItemDescription.describe(item):
		said.append(line.text)
	assert_bool(said.has("One of a kind")).is_true()
	assert_bool(" ".join(said).contains("Gives light")).is_true()


func test_the_sunblade_lights_the_way_only_while_it_is_held() -> void:
	var player: Player = _player(Vector2.ZERO)
	var blade: WeaponItem = load(SUNBLADE)
	player.weapon = blade
	await _run_for(0.05)
	assert_object(player.weapon_light).is_not_null()
	assert_float(player.weapon_light.radius).is_equal(blade.gives_light)
	player.weapon = load(ITEMS + "weapons/iron_sword.tres")
	await _run_for(0.05)
	assert_object(player.weapon_light).is_null()


func test_every_city_treasure_is_modelled() -> void:
	assert_bool(HeldModels.builds(&"sunblade")).is_true()
	assert_bool(HeldModels.builds(&"lamp_of_the_ancients")).is_true()
	assert_bool(LootModels.builds(&"crown_of_the_last_king")).is_true()
	assert_bool(LootModels.builds(&"gilded_idol")).is_true()
	assert_float((load(LAMP) as LightItem).light_radius).is_greater(300.0)


# --- Hidden history ------------------------------------------------------------------


func test_the_lore_book_is_whole() -> void:
	var book: LoreBook = LoreBook.load_default()
	assert_array(book.describe_problems()).is_empty()
	assert_int(book.entries.size()).is_greater_equal(8)
	assert_object(book.entry(&"the_last_king")).is_not_null()


func test_reading_an_inscription_carries_its_history_once() -> void:
	var player: Player = _player(Vector2.ZERO)
	var inscription: Inscription = auto_free(load(INSCRIPTION_SCENE).instantiate())
	inscription.entry = LoreBook.load_default().entry(&"founding")
	_root.add_child(inscription)
	assert_bool(inscription.interact(player)).is_true()
	assert_bool(inscription.is_read()).is_true()
	inscription.interact(player)
	assert_array(RunState.carried.discoveries).contains_exactly([&"founding"])


func test_history_comes_home_through_the_gate_and_is_lost_with_a_death() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.discoveries.append(&"founding")
	var extracted: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED)
	assert_array(extracted.discoveries).contains_exactly([&"founding"])
	var died: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)
	assert_array(died.discoveries).is_empty()


func test_the_chronicle_keeps_each_piece_once_and_is_saved() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	var result: RunSettlement.Result = RunSettlement.Result.new()
	result.discoveries = [&"founding", &"the_wards"]
	profile.settle("run_a", result)
	var again: RunSettlement.Result = RunSettlement.Result.new()
	again.discoveries = [&"founding"]
	profile.settle("run_b", again)
	assert_array(profile.discoveries).contains_exactly([&"founding", &"the_wards"])

	var catalogue: ItemCatalogue = load(ITEMS + "catalogue.tres")
	var restored: PlayerProfile = PlayerProfile.new()
	restored.from_dictionary(profile.to_dictionary(), catalogue)
	assert_array(restored.discoveries).contains_exactly([&"founding", &"the_wards"])

	# A save from before the Ancient City has learned nothing.
	var old: Dictionary = profile.to_dictionary()
	old.erase("discoveries")
	restored.from_dictionary(old, catalogue)
	assert_array(restored.discoveries).is_empty()


func test_a_run_saved_midway_remembers_what_it_has_read() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.discoveries.append(&"the_void")
	var catalogue: ItemCatalogue = load(ITEMS + "catalogue.tres")
	var restored: CarriedLoadout = CarriedLoadout.from_dictionary(
		carried.to_dictionary(), catalogue
	)
	assert_array(restored.discoveries).contains_exactly([&"the_void"])
	restored.clear()
	assert_array(restored.discoveries).is_empty()


# --- The city's guardians ---------------------------------------------------------------


func test_a_sentinel_sleeps_until_it_is_struck() -> void:
	var sentinel: Enemy = _enemy(SENTINEL, Vector2.ZERO)
	var player: Player = _player(Vector2(500.0, 0.0))
	sentinel.set_sense_candidate(player)
	await _run_for(0.5)
	assert_bool(sentinel.dormant).is_true()
	assert_vector(sentinel.global_position).is_equal(Vector2.ZERO)
	var packet: DamagePacket = DamagePacket.new(5.0, DamageType.Kind.BLUNT, 0.0)
	packet.origin = Vector2(40.0, 0.0)
	sentinel.receive_attack(packet)
	assert_bool(sentinel.dormant).is_false()


func test_a_sentinel_wakes_when_something_comes_close() -> void:
	var sentinel: Enemy = _enemy(SENTINEL, Vector2.ZERO)
	var player: Player = _player(Vector2(0.0, 80.0))
	sentinel.set_sense_candidate(player)
	await _run_for(1.5)
	assert_bool(sentinel.dormant).is_false()


func test_a_lamplighter_carries_its_own_light_and_throws_lances() -> void:
	var lamplighter: Enemy = _enemy(LAMPLIGHTER, Vector2.ZERO)
	await get_tree().physics_frame
	assert_int(_lights_under(lamplighter)).is_equal(1)
	var lance: AttackDefinition = lamplighter.definition.attack
	assert_bool(lance.is_loosed()).is_true()
	assert_str(String(lance.projectile_look)).is_equal("lance")
	var bolt: Bolt = auto_free(
		Bolt.loose(_root, Vector2.ZERO, Vector2(1.0, 0.0), 600.0, 400.0, null, &"lance")
	)
	assert_array(bolt.drawn_fixtures()).contains_exactly([&"lance_orb"])


func test_a_revenant_swings_its_haft_round_when_crowded() -> void:
	var revenant: EnemyDefinition = load(REVENANT)
	assert_object(revenant.close_attack).is_not_null()
	assert_float(revenant.close_attack.reach).is_less(revenant.attack.reach)


func test_the_city_s_creatures_are_built_in_code() -> void:
	for path in [SENTINEL, LAMPLIGHTER, REVENANT]:
		var definition: EnemyDefinition = load(path)
		assert_object(definition.loot_table).is_not_null()
		assert_bool(CreatureModels.has_model(definition.id)).is_true()
		assert_array(CreatureModels.parts_of(definition.id)).is_not_empty()
	assert_float(CreatureModels.height_of(&"ancient_sentinel")).is_greater(2.0)


# --- Wards ----------------------------------------------------------------------------------


func test_a_ward_flares_once_and_is_spent() -> void:
	var player: Player = _player(Vector2(300.0, 300.0))
	var glyph: AlarmGlyph = auto_free(load(GLYPH_SCENE).instantiate())
	_root.add_child(glyph)
	assert_array(glyph.drawn_fixtures()).contains_exactly([&"glyph_armed"])
	var before: int = _lights_under(_root)
	glyph.spring(player)
	assert_bool(glyph.is_armed()).is_false()
	assert_int(_lights_under(_root)).is_equal(before + 1)
	assert_array(glyph.drawn_fixtures()).contains_exactly([&"glyph_spent"])
	# It costs nothing but being found.
	assert_float(player.get_combatant().get_health().get_current()).is_equal(130.0)
	glyph.spring(player)
	assert_int(_lights_under(_root)).is_equal(before + 1)


func test_every_city_piece_is_modelled() -> void:
	for kind in [&"glyph_armed", &"glyph_spent", &"inscription", &"lance_orb"]:
		assert_bool(PropModels.has_model(kind)).is_true()
