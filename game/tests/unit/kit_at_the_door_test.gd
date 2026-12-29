extends GdUnitTestSuite
## A first kit goes on by itself as a run begins (decision 0076): offline and on the instance
## server by the same rule, nothing lost or doubled, and nothing but the kit touched.


func after_test() -> void:
	RunState.reset()


func _packed(id: StringName) -> CarriedLoadout:
	var definition: ClassDefinition = ClassRoster.shipped().find(id)
	var character: Character = Character.new()
	character.character_id = "chr-door"
	var entry: CarriedLoadout = CarriedLoadout.new()
	assert_bool(ClassKit.place_all(ClassKit.make(definition, character), entry.bag)).is_true()
	return entry


static func _ids(items: Array[ItemInstance]) -> Array:
	var ids: Array = items.map(func(item: ItemInstance) -> String: return item.item_id)
	ids.sort()
	return ids


func test_every_class_goes_down_armed_dressed_and_lit() -> void:
	for id: StringName in [&"knight", &"ranger", &"mystic", &"assassin"]:
		var entry: CarriedLoadout = _packed(id)
		var before: Array = _ids(entry.all_items())
		RunState.start_run(76, entry)
		assert_object(entry.worn.get_weapon()).override_failure_message(str(id)).is_not_null()
		assert_object(entry.worn.get_light()).override_failure_message(str(id)).is_not_null()
		assert_int(entry.worn.get_armour_pieces().size()).is_greater(0)
		# All of it is still carried, once: only the run's own draught is new.
		assert_array(_ids(entry.chosen_items())).is_equal(before)


func test_the_knights_torch_has_the_hand_and_the_shield_waits_in_the_bag() -> void:
	var entry: CarriedLoadout = _packed(&"knight")
	ClassKit.put_on(entry)
	assert_bool(entry.worn.get_item(ItemSlot.Slot.OFFHAND).definition is LightItem).is_true()
	var shields: int = 0
	for placement in entry.bag.get_placements():
		if placement.item.definition is ShieldItem:
			shields += 1
	assert_int(shields).is_equal(1)


func test_found_gear_the_safe_box_and_a_filled_slot_are_left_alone() -> void:
	var entry: CarriedLoadout = _packed(&"knight")
	var sword: ItemDefinition = Profile.get_catalogue().find_definition(&"iron_sword")
	var held: ItemInstance = ItemInstance.new(sword)
	entry.worn.equip(ItemSlot.Slot.WEAPON, held)
	var found: ItemInstance = ItemInstance.new(sword)
	entry.bag.place_auto(found)
	var torch: ItemInstance = ItemInstance.new(
		Profile.get_catalogue().find_definition(&"pitch_torch")
	)
	torch.kit_of = "chr-door"
	entry.safe_box.place_auto(torch)

	ClassKit.put_on(entry)
	assert_object(entry.worn.get_item(ItemSlot.Slot.WEAPON)).is_same(held)
	assert_array(entry.banked_items()).contains([torch])
	var bagged: Array = entry.bag.get_placements().map(
		func(placement: Variant) -> ItemInstance: return placement.item
	)
	assert_array(bagged).contains([found])

	var plain: CarriedLoadout = CarriedLoadout.new()
	plain.bag.place_auto(ItemInstance.new(sword))
	assert_array(ClassKit.put_on(plain)).is_empty()
	assert_object(plain.worn.get_weapon()).is_null()


func test_the_instance_server_puts_the_kit_on_by_the_same_rule() -> void:
	var rows: Array = []
	var ids: Array = []
	for base: String in ["iron_sword", "grave_shield", "pitch_torch", "knight_helm"]:
		var id: String = "id-%s" % base
		ids.append(id)
		(
			rows
			. append(
				{
					"id": id,
					"definition": base,
					"rarity": 0,
					"quality": 0.35,
					"condition": 0.8,
					"affixes": [],
					"charges": -1,
					"rerolls": 0,
					"kitOf": "chr-door",
				}
			)
		)
	var body: Dictionary = {"run": {"id": "run-1", "gold": 0}, "items": rows, "organ": null}
	var pack: DelverPack = DelverPack.from_service(body, Profile.get_catalogue())
	assert_str(pack.carried.worn.get_item(ItemSlot.Slot.WEAPON).item_id).is_equal("id-iron_sword")
	assert_str(pack.carried.worn.get_item(ItemSlot.Slot.OFFHAND).item_id).is_equal("id-pitch_torch")
	assert_int(pack.carried.worn.get_armour_pieces().size()).is_equal(1)
	ids.sort()
	assert_array(_ids(pack.carried.chosen_items())).is_equal(ids)
	# And the player can still trade the torch for the shield.
	var laid: Dictionary = DelverPack.layout_of(pack.carried)
	for row: Dictionary in laid["worn"]:
		if row["id"] == "id-pitch_torch":
			row["id"] = "id-grave_shield"
	for cell: Dictionary in laid["bag"]:
		if cell["id"] == "id-grave_shield":
			cell["id"] = "id-pitch_torch"
	assert_str(pack.arrange(laid)).is_empty()
	assert_object(pack.carried.worn.get_light()).is_null()
