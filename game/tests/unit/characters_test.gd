extends GdUnitTestSuite
## Characters and classes (decision 0069): the roster as shipped, a character made once with its
## kit, the kit used and repaired and nothing more, a character dying with its delver, and a
## class's numbers given to a body offline and on the instance server.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const MOVEMENT: String = "res://src/resources/player/default_movement_profile.tres"
const STAMINA: String = "res://src/resources/player/default_stamina_profile.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const ORGAN: String = "res://src/resources/items/organs/eye_of_cthulhu.tres"

var _roster: ClassRoster = null


func before() -> void:
	_roster = ClassRoster.shipped()


func _knight() -> ClassDefinition:
	return _roster.find(&"knight")


## A carried loadout holding [param items] in the bag, for a settlement.
func _carrying(items: Array[ItemInstance]) -> CarriedLoadout:
	var carried: CarriedLoadout = CarriedLoadout.new()
	for item in items:
		carried.bag.place_auto(item)
	return carried


## Takes [param item] out of [param profile]'s stash, as packing it for a run does.
func _take_out(profile: PlayerProfile, item: ItemInstance) -> void:
	for placement in profile.stash.get_placements():
		if placement.item == item:
			profile.withdraw(placement.origin)
			return


func _kit_in(profile: PlayerProfile) -> Array[ItemInstance]:
	var kit: Array[ItemInstance] = []
	for placement in profile.stash.get_placements():
		if placement.item.is_kit():
			kit.append(placement.item)
	return kit


# --- The roster -------------------------------------------------------------------------------


func test_the_shipped_roster_has_no_problems() -> void:
	assert_array(_roster.describe_problems()).is_empty()


func test_four_classes_are_offered_and_all_are_playable() -> void:
	var ids: Array = _roster.classes.map(func(each: ClassDefinition) -> StringName: return each.id)
	assert_array(ids).contains_exactly([&"knight", &"ranger", &"mystic", &"assassin"])
	# The Ranger's bow came in 13b (decision 0070) and the Mystic's focus in 13c (decision 0071).
	for id: StringName in ids:
		assert_bool(_roster.find(id).playable).is_true()


func test_every_class_has_mana_and_the_mystic_the_most() -> void:
	for definition in _roster.classes:
		assert_float(definition.mana).is_greater(0.0)
		assert_float(definition.mana).is_less_equal(_roster.find(&"mystic").mana)


# --- A character ------------------------------------------------------------------------------


func test_a_character_survives_a_round_trip_and_a_class_taken_away_does_not() -> void:
	var character: Character = Character.new(&"knight", 1000)
	character.look = {"cloth": 5, "leather": 0, "metal": 2, "skin": 1}
	var restored: Character = Character.from_dictionary(character.to_dictionary(), _roster)
	assert_str(restored.character_id).is_equal(character.character_id)
	assert_str(String(restored.class_id)).is_equal("knight")
	assert_int(restored.made_at).is_equal(1000)
	assert_dict(restored.look).is_equal({"cloth": 5, "leather": 0, "metal": 2, "skin": 1})
	# A look is held to the fixed lists (decision 0072): a colour off them is the body's own.
	character.look = {"cloth": "ash"}
	(
		assert_bool(
			Character.from_dictionary(character.to_dictionary(), _roster).get_look().is_own()
		)
		. is_true()
	)
	var gone: Dictionary = character.to_dictionary()
	gone["class_id"] = "necromancer"
	assert_object(Character.from_dictionary(gone, _roster)).is_null()


func test_making_a_character_puts_its_kit_in_the_stash_worn_and_marked() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	assert_int(profile.make_character(_knight(), 50)).is_equal(PlayerProfile.MakeRefusal.NONE)
	assert_bool(profile.has_character()).is_true()
	var kit: Array[ItemInstance] = _kit_in(profile)
	assert_int(kit.size()).is_equal(_knight().kit.size())
	for item in kit:
		assert_str(item.kit_of).is_equal(profile.character.character_id)
		assert_int(item.rarity).is_equal(ItemRarity.Tier.WORN)
		assert_float(item.condition).is_equal_approx(ClassKit.CONDITION, 0.001)


func test_a_second_character_an_unplayable_class_and_a_full_stash_are_refused() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	# Every class shipped is playable now (decision 0071); one listed before it is ready is not.
	var listed: ClassDefinition = (_roster.find(&"knight") as ClassDefinition).duplicate()
	listed.playable = false
	assert_int(profile.make_character(listed, 0)).is_equal(PlayerProfile.MakeRefusal.NOT_PLAYABLE)
	assert_int(profile.make_character(null, 0)).is_equal(PlayerProfile.MakeRefusal.NO_CLASS)
	profile.make_character(_knight(), 0)
	assert_int(profile.make_character(_roster.find(&"assassin"), 0)).is_equal(
		PlayerProfile.MakeRefusal.ALREADY_LIVING
	)

	var full: PlayerProfile = PlayerProfile.new()
	var sword: ItemDefinition = load(SWORD)
	while full.stash.place_auto(ItemInstance.new(sword)) != InventoryGrid.NONE:
		pass
	var before: int = full.stash.get_count()
	assert_int(full.make_character(_knight(), 0)).is_equal(PlayerProfile.MakeRefusal.NO_ROOM)
	assert_bool(full.has_character()).is_false()
	# Refused whole: no piece of the kit was left behind.
	assert_int(full.stash.get_count()).is_equal(before)


# --- The kit: used and repaired, nothing more -------------------------------------------------


func test_the_kit_is_never_sold_listed_insured_bound_rerolled_dyed_or_raised() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.make_character(_knight(), 0)
	profile.credit(1000)
	for item in _kit_in(profile):
		assert_int(Store.sell_price(item)).is_equal(0)
		assert_bool(Binding.can_bind(item)).is_false()
		assert_bool(DyeBook.can_dye(item)).is_false()
		assert_bool(Reroll.can_reroll(item)).is_false()
		assert_bool(LightUpgrade.can_upgrade(item)).is_false()
		assert_bool(profile.insure(item, 10)).is_false()
		var form: MarketSellForm = MarketSellForm.new()
		form.item = item
		form.price = 100
		assert_str(form.refusal()).is_equal(MarketListing.REFUSALS["kit"])
	assert_int(profile.balance).is_equal(1000)


func test_a_kit_says_what_it_is() -> void:
	var item: ItemInstance = ItemInstance.new(load(SWORD))
	item.kit_of = "chr-x"
	var texts: Array = ItemDescription.describe(item).map(
		func(line: ItemDescription.Line) -> String: return line.text
	)
	assert_array(texts).contains(["Your character's first kit: it crumbles when they die"])


func test_a_kit_mark_survives_a_round_trip() -> void:
	var item: ItemInstance = ItemInstance.new(load(SWORD))
	item.kit_of = "chr-abc"
	var restored: ItemInstance = ItemInstance.from_dictionary(
		item.to_dictionary(), Profile.get_catalogue()
	)
	assert_str(restored.kit_of).is_equal("chr-abc")
	assert_bool(restored.is_kit()).is_true()


# --- A character dies with its delver ---------------------------------------------------------


func test_a_death_ends_the_character_and_its_kit_but_keeps_the_stash_and_the_organ() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.make_character(_knight(), 10)
	var keepsake: ItemInstance = ItemInstance.new(load(SWORD))
	profile.deposit(keepsake)
	profile.installed_organ = ItemInstance.new(load(ORGAN))
	var carried_kit: ItemInstance = _kit_in(profile)[0]
	_take_out(profile, carried_kit)

	var result: RunSettlement.Result = RunSettlement.settle(
		_carrying([carried_kit]), RunOutcome.Kind.DIED
	)
	assert_bool(result.died).is_true()
	profile.settle("run-1", result)

	assert_bool(profile.has_character()).is_false()
	assert_array(_kit_in(profile)).is_empty()
	assert_int(profile.stash.get_count()).is_equal(1)
	assert_object(profile.stash.get_placements()[0].item).is_same(keepsake)
	assert_object(profile.installed_organ).is_not_null()
	assert_int(profile.fallen.size()).is_equal(1)
	assert_str(str(profile.fallen[0]["class_id"])).is_equal("knight")


func test_a_kit_piece_in_the_safe_box_crumbles_with_the_rest() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.make_character(_knight(), 0)
	var helm: ItemInstance = _kit_in(profile)[0]
	_take_out(profile, helm)
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.safe_box.place_auto(helm)
	profile.settle("run-2", RunSettlement.settle(carried, RunOutcome.Kind.DIED))
	assert_array(_kit_in(profile)).is_empty()


func test_an_abandonment_ends_the_character_and_an_extraction_does_not() -> void:
	var stays: PlayerProfile = PlayerProfile.new()
	stays.make_character(_knight(), 0)
	stays.settle("run-3", RunSettlement.settle(_carrying([]), RunOutcome.Kind.EXTRACTED))
	assert_bool(stays.has_character()).is_true()
	assert_int(_kit_in(stays).size()).is_equal(_knight().kit.size())

	var leaves: PlayerProfile = PlayerProfile.new()
	leaves.make_character(_knight(), 0)
	leaves.settle("run-4", RunSettlement.settle(_carrying([]), RunOutcome.Kind.ABANDONED))
	assert_bool(leaves.has_character()).is_false()


func test_the_character_and_the_fallen_survive_a_save_round_trip() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.make_character(_knight(), 0)
	profile.end_character(99)
	profile.make_character(_roster.find(&"assassin"), 100)
	var restored: PlayerProfile = PlayerProfile.new()
	restored.from_dictionary(profile.to_dictionary(), Profile.get_catalogue())
	assert_str(restored.character.character_id).is_equal(profile.character.character_id)
	assert_str(String(restored.character.class_id)).is_equal("assassin")
	assert_int(restored.fallen.size()).is_equal(1)
	assert_int(int(restored.fallen[0]["died_at"])).is_equal(99)
	assert_int(_kit_in(restored).size()).is_equal(_roster.find(&"assassin").kit.size())


# --- A class's numbers on a body --------------------------------------------------------------


func test_a_class_gives_the_player_its_health_stamina_pace_and_carrying_room() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	add_child(player)
	var authored_speed: float = player.movement_profile.base_speed
	var knight: ClassDefinition = _knight()
	ClassEffects.apply_to_body(player, knight)
	var health: HealthPool = player.get_combatant().get_health()
	assert_float(health.get_capacity()).is_equal(knight.health)
	assert_float(health.get_current()).is_equal(knight.health)
	assert_float(player.get_stamina().get_capacity()).is_equal(knight.stamina)
	assert_float(player.movement_profile.base_speed).is_equal_approx(
		authored_speed * knight.move_multiplier, 0.001
	)
	var equipment: Equipment = player.get_node("Equipment")
	assert_float(equipment.base_carry_capacity).is_equal(knight.carry_capacity)
	# Given again, on the next floor, it is the same body, not a slower one.
	ClassEffects.apply_to_body(player, knight)
	assert_float(player.movement_profile.base_speed).is_equal_approx(
		authored_speed * knight.move_multiplier, 0.001
	)


func test_a_class_gives_the_delver_the_instance_server_stands_the_same_body() -> void:
	# Given its class before it is in the tree, as the instance server gives it. Its script with a
	# body to be hurt, without the scene's network nodes, which a test has no network for.
	var delver: NetDelver = auto_free(NetDelver.new())
	delver.movement_profile = load(MOVEMENT)
	delver.stamina_profile = load(STAMINA)
	var body: Combatant = Combatant.new()
	body.name = "Combatant"
	delver.add_child(body)
	var authored_speed: float = delver.movement_profile.base_speed
	var assassin: ClassDefinition = _roster.find(&"assassin")
	ClassEffects.apply_to_net_delver(delver, assassin)
	var combatant: Combatant = delver.get_node("Combatant")
	assert_float(combatant.health_capacity).is_equal(assassin.health)
	assert_float(delver.stamina_profile.capacity).is_equal(assassin.stamina)
	assert_float(delver.movement_profile.base_speed).is_equal_approx(
		authored_speed * assassin.move_multiplier, 0.001
	)


func test_a_pack_from_the_service_carries_the_class_and_its_carrying_room() -> void:
	var pack: DelverPack = DelverPack.from_service(
		{"run": {"id": "r1"}, "items": [], "character": {"id": "c1", "classId": "knight"}},
		Profile.get_catalogue()
	)
	assert_str(String(pack.class_id)).is_equal("knight")
	assert_float(pack.carried.worn.base_carry_capacity).is_equal(_knight().carry_capacity)
