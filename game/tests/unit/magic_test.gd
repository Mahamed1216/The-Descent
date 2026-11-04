extends GdUnitTestSuite
## Magic as rules (decision 0071): mana spent up front and returning slowly after a delay, fast
## while meditating, held back by a blow; a ward that turns the next blow; the five spells by the
## plan's table; the foci; the mana draught; the Mystic's kit; and their place in the catalogue,
## the shelf and the loot.

const SPELLS: String = "res://src/resources/magic/spells/%s.tres"
const ASH_STAFF: String = "res://src/resources/items/weapons/ash_staff.tres"
const CINDER_ROD: String = "res://src/resources/items/weapons/cinder_rod.tres"
const RIME_STAFF: String = "res://src/resources/items/weapons/rime_staff.tres"
const MANA_DRAUGHT: String = "res://src/resources/items/consumables/mana_draught.tres"
const HEALING_DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"
const MYSTIC: String = "res://src/resources/classes/mystic.tres"
const STOCK: String = "res://src/resources/store/quartermaster.tres"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"


func test_mana_is_paid_up_front_and_never_overspent() -> void:
	var mana: ManaPool = ManaPool.new(30.0)
	assert_bool(mana.try_spend(22.0)).is_true()
	assert_float(mana.get_current()).is_equal(8.0)
	assert_bool(mana.try_spend(12.0)).is_false()
	assert_float(mana.get_current()).is_equal(8.0)


func test_mana_returns_slowly_and_only_after_a_while_without_casting() -> void:
	var mana: ManaPool = ManaPool.new(100.0)
	mana.try_spend(40.0)
	mana.tick(3.9)
	assert_float(mana.get_current()).is_equal(60.0)
	mana.tick(1.1)
	# Past the four seconds, two a second.
	assert_float(mana.get_current()).is_equal_approx(62.2, 0.01)
	# Struck, it is held back again.
	mana.interrupt()
	mana.tick(2.0)
	assert_float(mana.get_current()).is_equal_approx(62.2, 0.01)


func test_meditating_brings_mana_back_fast_whatever_the_delay() -> void:
	var mana: ManaPool = ManaPool.new(100.0)
	mana.try_spend(50.0)
	mana.tick(1.0, true)
	assert_float(mana.get_current()).is_equal_approx(60.0, 0.01)
	mana.tick(10.0, true)
	assert_float(mana.get_current()).is_equal(100.0)


func test_the_pool_survives_a_rollback() -> void:
	var mana: ManaPool = ManaPool.new(100.0)
	mana.try_spend(30.0)
	mana.tick(1.5)
	var kept: Vector2 = mana.to_vector()
	var again: ManaPool = ManaPool.new(100.0)
	again.from_vector(kept)
	assert_float(again.get_current()).is_equal(70.0)
	again.tick(2.6)
	assert_float(again.get_current()).is_greater(70.0)


func test_a_ward_turns_the_next_blow_up_to_its_amount_and_is_spent() -> void:
	var ward: Barrier = Barrier.new()
	ward.raise(30.0, 10.0)
	assert_float(ward.absorb(45.0)).is_equal(15.0)
	assert_bool(ward.is_up()).is_false()
	assert_float(ward.absorb(45.0)).is_equal(45.0)
	ward.raise(30.0, 10.0)
	assert_float(ward.absorb(12.0)).is_equal(0.0)
	assert_bool(ward.is_up()).is_false()
	# One no blow came for falls.
	ward.raise(30.0, 10.0)
	ward.tick(10.5)
	assert_float(ward.absorb(20.0)).is_equal(20.0)


func test_the_spells_cost_and_take_what_the_plan_says_dearer_by_tier() -> void:
	var table: Dictionary = {
		&"spark": [1, 8.0, 0.3, SpellDefinition.Kind.BOLT],
		&"wisp_light": [1, 12.0, 0.5, SpellDefinition.Kind.LIGHT],
		&"ember_bolt": [2, 22.0, 0.7, SpellDefinition.Kind.BOLT],
		&"ward": [2, 20.0, 0.4, SpellDefinition.Kind.WARD],
		&"frost_nova": [3, 40.0, 0.9, SpellDefinition.Kind.NOVA],
	}
	for id: StringName in table.keys():
		var spell: SpellDefinition = load(SPELLS % id)
		var row: Array = table[id]
		assert_array(Array(spell.describe_problems())).is_empty()
		assert_int(spell.tier).is_equal(row[0])
		assert_float(spell.mana).is_equal(row[1])
		assert_float(spell.cast_time).is_equal_approx(row[2], 0.001)
		assert_int(spell.kind).is_equal(row[3])
	var nova: SpellDefinition = load(SPELLS % &"frost_nova")
	assert_float(nova.cooldown).is_equal(12.0)
	assert_float(nova.blow.snare_seconds).is_greater(0.0)
	var ember: SpellDefinition = load(SPELLS % &"ember_bolt")
	assert_float(ember.blow.burn).is_greater(0.0)
	assert_float(ember.blow.damage).is_greater(
		(load(SPELLS % &"spark") as SpellDefinition).blow.damage
	)


func test_a_focus_carries_spells_and_the_ash_staff_these_three() -> void:
	var staff: FocusItem = load(ASH_STAFF)
	assert_array(Array(staff.describe_problems())).is_empty()
	var ids: Array[StringName] = []
	for spell in staff.spells:
		ids.append(spell.id)
	assert_array(ids).contains_exactly([&"spark", &"wisp_light", &"ward"])
	assert_bool(staff.spell_at(3) == staff.spells[0]).is_true()
	assert_bool(staff.spell_at(-1) == staff.spells[2]).is_true()
	# Held, it is swung as a staff, for no mana.
	assert_object(staff.light).is_not_null()
	assert_bool(staff.light.is_loosed()).is_false()
	for path in [CINDER_ROD, RIME_STAFF]:
		assert_array(Array((load(path) as FocusItem).describe_problems())).is_empty()


func test_a_mana_draught_restores_half_the_pool_and_no_more_than_is_missing() -> void:
	var draught: ManaDraughtItem = load(MANA_DRAUGHT)
	assert_array(Array(draught.describe_problems())).is_empty()
	assert_bool(draught.is_wearable()).is_false()
	assert_float(draught.mana_for(100.0, 80.0)).is_equal(50.0)
	assert_float(draught.mana_for(100.0, 20.0)).is_equal(20.0)
	# A little more limited than a healing draught.
	assert_float(draught.mana_ratio).is_less((load(HEALING_DRAUGHT) as DraughtItem).heal_ratio)


func test_a_mana_draught_is_sold_dearer_than_a_healing_one_and_found_half_as_often() -> void:
	var stock: StoreStock = load(STOCK)
	var mana: int = stock.price_of(load(MANA_DRAUGHT))
	assert_int(mana).is_greater(stock.price_of(load(HEALING_DRAUGHT)))
	for table_name in ["barrel_loot", "crate_loot", "potion_shelf_loot", "urn_loot"]:
		var table: LootTable = load("res://src/resources/items/loot/%s.tres" % table_name)
		var healing: float = 0.0
		var restoring: float = 0.0
		for entry in table.entries:
			if entry != null and entry.definition != null:
				if entry.definition.id == &"healing_draught":
					healing = entry.weight
				elif entry.definition.id == &"mana_draught":
					restoring = entry.weight
		assert_float(restoring).is_equal_approx(healing * 0.5, 0.001)


func test_the_mystic_is_given_a_staff_a_robe_two_mana_draughts_and_a_torch() -> void:
	var mystic: ClassDefinition = load(MYSTIC)
	assert_array(Array(mystic.describe_problems())).is_empty()
	var ids: Array[StringName] = []
	for item in mystic.kit:
		ids.append(item.id)
	assert_array(ids).contains_exactly_in_any_order(
		[&"ash_staff", &"novice_robe", &"mana_draught", &"mana_draught", &"pitch_torch"]
	)
	assert_float(mystic.mana).is_equal(100.0)


func test_the_mystic_s_things_are_catalogued_drawn_and_modelled() -> void:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	for id: StringName in [&"ash_staff", &"novice_robe", &"mana_draught"]:
		var definition: ItemDefinition = catalogue.find_definition(id)
		assert_object(definition).is_not_null()
		var region: Rect2i = ItemPainter.region_of(id)
		assert_bool(region.has_area()).is_true()
		assert_that(region.size / ItemPainter.CELL).is_equal(definition.grid_size)
	for id: StringName in [&"cinder_rod", &"rime_staff"]:
		assert_object(catalogue.find_definition(id)).is_not_null()
		assert_str(String(ItemLooks.resolve(id))).is_equal("ash_staff")
	assert_bool(HeldModels.builds(&"ash_staff")).is_true()
	assert_bool(LootModels.builds(&"mana_draught")).is_true()
	assert_bool(LootModels.builds(&"novice_robe")).is_true()
