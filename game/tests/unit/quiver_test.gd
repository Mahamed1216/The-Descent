extends GdUnitTestSuite
## The bow and its arrows as rules (decision 0070): a snap shot and a full draw, bundles of twenty
## spent one a shot and gathered back whole, a part bundle worth its part, a third of the arrows
## falling whole by the seed, and the Ranger's kit.

const BOW: String = "res://src/resources/items/weapons/hunting_bow.tres"
const ARROWS: String = "res://src/resources/items/ammo/arrows.tres"
const RANGER: String = "res://src/resources/classes/ranger.tres"
const STOCK: String = "res://src/resources/store/quartermaster.tres"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"


func _bundle(count: int, kit_of: String = "") -> ItemInstance:
	var bundle: ItemInstance = Quiver.fallen(load(ARROWS) as AmmoItem, count)
	bundle.kit_of = kit_of
	return bundle


func _bag(bundles: Array[ItemInstance]) -> InventoryGrid:
	var bag: InventoryGrid = InventoryGrid.new(6, 4)
	for bundle in bundles:
		bag.place_auto(bundle)
	return bag


func test_a_bow_is_loosed_as_a_snap_shot_or_at_full_draw() -> void:
	var bow: WeaponItem = load(BOW) as WeaponItem
	assert_array(Array(bow.describe_problems())).is_empty()
	assert_bool(bow.spends_ammo()).is_true()
	assert_bool(bow.swing_for(0.3) == bow.light).is_true()
	assert_bool(bow.swing_for(0.8) == bow.heavy).is_true()
	assert_bool(bow.light.is_loosed() and bow.heavy.is_loosed()).is_true()
	# A full draw flies further, faster and hits harder for the time it took.
	assert_float(bow.heavy.reach).is_greater(bow.light.reach)
	assert_float(bow.heavy.projectile_speed).is_greater(bow.light.projectile_speed)
	assert_float(bow.heavy.damage).is_greater(bow.light.damage)
	assert_float(bow.draw_cost_per_second).is_greater(0.0)
	# An arrow cannot be parried: there is no blade to turn. A shield takes it.
	assert_bool(bow.heavy.parryable).is_false()
	assert_bool(bow.heavy.blockable).is_true()


func test_a_blade_that_spent_arrows_would_be_refused() -> void:
	var odd: WeaponItem = (load(SWORD)).duplicate()
	odd.ammo = &"arrow"
	assert_array(Array(odd.describe_problems())).is_not_empty()


func test_a_new_bundle_holds_twenty_and_says_so() -> void:
	var bundle: ItemInstance = ItemInstance.new(load(ARROWS) as AmmoItem)
	assert_int(bundle.charges_remaining).is_equal(20)
	assert_str(bundle.get_display_name()).is_equal("Arrows (20)")
	assert_bool(bundle.definition.is_wearable()).is_false()
	assert_array(Array((load(ARROWS) as AmmoItem).describe_problems())).is_empty()


func test_what_the_hud_shows_is_the_bag_s_arrows_for_a_bow_and_nothing_for_a_blade() -> void:
	var bag: InventoryGrid = _bag([_bundle(20), _bundle(4)])
	assert_int(Quiver.shown_for(load(BOW) as WeaponItem, bag)).is_equal(24)
	var sword: WeaponItem = load(SWORD)
	assert_int(Quiver.shown_for(sword, bag)).is_equal(-1)
	assert_int(Quiver.shown_for(null, bag)).is_equal(-1)


func test_a_bundle_from_a_file_is_held_to_its_stack() -> void:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var data: Dictionary = _bundle(5).to_dictionary()
	data["charges_remaining"] = 99
	assert_int(ItemInstance.from_dictionary(data, catalogue).charges_remaining).is_equal(20)
	data["charges_remaining"] = 0
	assert_int(ItemInstance.from_dictionary(data, catalogue).charges_remaining).is_equal(1)
	data["charges_remaining"] = 7
	assert_int(ItemInstance.from_dictionary(data, catalogue).charges_remaining).is_equal(7)


func test_a_shot_spends_from_the_bundle_holding_fewest_and_an_empty_one_is_gone() -> void:
	var full: ItemInstance = _bundle(20)
	var last: ItemInstance = _bundle(1)
	var bag: InventoryGrid = _bag([full, last])
	assert_int(Quiver.arrows_in(bag, &"arrow")).is_equal(21)
	assert_bool(Quiver.spend(bag, &"arrow") == last).is_true()
	assert_int(bag.get_count()).is_equal(1)
	assert_bool(Quiver.spend(bag, &"arrow") == full).is_true()
	assert_int(full.charges_remaining).is_equal(19)
	assert_int(Quiver.arrows_in(bag, &"arrow")).is_equal(19)


func test_with_no_arrows_nothing_is_spent() -> void:
	var bag: InventoryGrid = _bag([])
	assert_object(Quiver.spend(bag, &"arrow")).is_null()
	assert_int(Quiver.arrows_in(bag, &"arrow")).is_equal(0)


func test_gathered_arrows_go_whole_into_a_bundle_with_room_or_take_a_cell() -> void:
	var carried: ItemInstance = _bundle(18)
	var bag: InventoryGrid = _bag([carried])
	var two: ItemInstance = _bundle(2)
	assert_bool(Quiver.room_for(bag, two) == carried).is_true()
	assert_bool(Quiver.merge(carried, two)).is_true()
	assert_int(carried.charges_remaining).is_equal(20)
	assert_int(two.charges_remaining).is_equal(0)
	# Never split: three into a full bundle go nowhere but a cell of their own.
	assert_object(Quiver.room_for(bag, _bundle(3))).is_null()
	assert_bool(Quiver.merge(carried, _bundle(3))).is_false()


func test_a_character_s_kit_arrows_keep_to_themselves() -> void:
	var kit: ItemInstance = _bundle(10, "chr-1")
	var bag: InventoryGrid = _bag([kit])
	# Found arrows never become unsellable kit, and kit never spreads into what outlives it.
	assert_object(Quiver.room_for(bag, _bundle(2))).is_null()
	assert_bool(Quiver.merge(kit, _bundle(2))).is_false()
	assert_bool(Quiver.room_for(bag, _bundle(2, "chr-1")) == kit).is_true()


func test_a_part_bundle_is_worth_its_part() -> void:
	var stock: StoreStock = load(STOCK)
	var whole: ItemInstance = _bundle(20)
	var last: ItemInstance = _bundle(1)
	assert_int(stock.price_of(whole.definition)).is_greater(0)
	assert_int(Store.sell_price(last, stock)).is_less(Store.sell_price(whole, stock))
	assert_int(Store.sell_price(whole, stock)).is_less(stock.price_of(whole.definition))
	assert_int(ItemValue.market_value(last)).is_less(ItemValue.market_value(whole))
	assert_float(ItemValue.share_of_whole(_bundle(10))).is_equal_approx(0.5, 0.001)


func test_about_a_third_fall_whole_and_the_seed_decides_which() -> void:
	var arrows: AmmoItem = load(ARROWS) as AmmoItem
	var first: DeterministicRng = DeterministicRng.new(4242)
	var again: DeterministicRng = DeterministicRng.new(4242)
	var whole: int = 0
	for shot in 600:
		var falls: bool = Quiver.falls_whole(first, arrows)
		assert_bool(Quiver.falls_whole(again, arrows)).is_equal(falls)
		whole += 1 if falls else 0
	assert_int(whole).is_between(160, 250)
	assert_bool(Quiver.falls_whole(null, arrows)).is_false()


func test_the_ranger_is_given_a_bow_leathers_a_torch_and_thirty_arrows() -> void:
	var ranger: ClassDefinition = load(RANGER)
	assert_array(Array(ranger.describe_problems())).is_empty()
	var character: Character = Character.new(&"ranger", 0)
	var kit: Array[ItemInstance] = ClassKit.make(ranger, character)
	var ids: Array[StringName] = []
	var arrows: Array[int] = []
	for item in kit:
		assert_str(item.kit_of).is_equal(character.character_id)
		ids.append(item.definition.id)
		if Quiver.is_ammo(item):
			arrows.append(item.charges_remaining)
	assert_array(ids).contains([&"hunting_bow", &"archer_hood", &"archer_jerkin", &"pitch_torch"])
	assert_array(arrows).contains_exactly([20, 10])


func test_the_bow_and_arrows_are_catalogued_drawn_modelled_and_sold() -> void:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	assert_object(catalogue.find_definition(&"hunting_bow")).is_not_null()
	assert_object(catalogue.find_definition(&"arrows")).is_not_null()
	for id: StringName in [&"hunting_bow", &"arrows"]:
		var region: Rect2i = ItemPainter.region_of(id)
		assert_bool(region.has_area()).is_true()
		assert_that(region.size / ItemPainter.CELL).is_equal(
			catalogue.find_definition(id).grid_size
		)
	assert_bool(HeldModels.builds(&"hunting_bow")).is_true()
	assert_bool(LootModels.builds(&"arrows")).is_true()
	(
		assert_int((load(STOCK) as StoreStock).price_of(catalogue.find_definition(&"arrows")))
		. is_greater(0)
	)
