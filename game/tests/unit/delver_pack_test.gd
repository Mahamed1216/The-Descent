extends GdUnitTestSuite
## What one player carries in an instance, as its server keeps it (decision 0055): made from what
## the service says they brought, with the run's issued supplies; arranged only as it really fits,
## holding exactly what is carried; and what the gear does to whoever wears it.

const SWORD: String = "iron_sword"
const TORCH: String = "pitch_torch"


func _catalogue() -> ItemCatalogue:
	return Profile.get_catalogue()


## A row as the service describes a carried item.
static func _row(id: String, definition: String, safe_box: bool = false) -> Dictionary:
	var row: Dictionary = {
		"id": id,
		"definition": definition,
		"rarity": 1,
		"quality": 0.5,
		"condition": 1.0,
		"affixes": [],
		"charges": -1,
		"rerolls": 0,
	}
	if safe_box:
		row["safe_box"] = true
	return row


func _pack(rows: Array) -> DelverPack:
	return DelverPack.from_service(
		{"run": {"id": "run-1", "gold": 7}, "items": rows, "organ": null}, _catalogue()
	)


func test_what_the_service_says_was_brought_is_carried_with_the_run_supplies() -> void:
	var pack: DelverPack = _pack([_row("aaaa-sword", SWORD), _row("bbbb-torch", TORCH, true)])
	assert_str(pack.run_id).is_equal("run-1")
	assert_int(pack.purse).is_equal(7)
	assert_object(pack.find("aaaa-sword")).is_not_null()
	assert_array(pack.safe_box_ids()).is_equal(["bbbb-torch"])
	# The draught every run is issued, which comes home with nobody.
	var draught: ItemInstance = pack.draught()
	assert_object(draught).is_not_null()
	assert_bool(draught.issued).is_true()
	# Something was brought, so nothing is handed out to fight with.
	assert_object(pack.carried.worn.get_weapon()).is_null()


func test_a_run_that_brought_nothing_goes_down_armed_and_lit_by_the_run() -> void:
	var pack: DelverPack = _pack([])
	var effects: LoadoutEffects = pack.effects()
	assert_object(effects.weapon).is_not_null()
	assert_object(effects.light).is_not_null()
	for item in pack.carried.worn.get_equipped():
		assert_bool(item.issued).is_true()
	# Issued, none of it is the service's to bank.
	assert_array(pack.safe_box_ids()).is_empty()


func test_an_arrangement_is_taken_only_if_it_holds_what_is_carried_and_fits() -> void:
	var pack: DelverPack = _pack([_row("aaaa-sword", SWORD), _row("bbbb-torch", TORCH)])
	var laid: Dictionary = DelverPack.layout_of(pack.carried)
	# The sword worn instead of carried, the torch in the safe box: a real arrangement.
	var proposal: Dictionary = laid.duplicate(true)
	var sword: ItemInstance = pack.find("aaaa-sword")
	var bag: Array = []
	for cell: Dictionary in proposal["bag"]:
		if cell["id"] != "aaaa-sword" and cell["id"] != "bbbb-torch":
			bag.append(cell)
	proposal["bag"] = bag
	proposal["worn"] = [{"id": "aaaa-sword", "slot": sword.get_slot()}]
	proposal["box"] = [{"id": "bbbb-torch", "x": 0, "y": 0, "r": false}]
	assert_str(pack.arrange(proposal)).is_empty()
	assert_object(pack.carried.worn.get_weapon()).is_not_null()
	assert_array(pack.safe_box_ids()).is_equal(["bbbb-torch"])

	# Leaving something out is not a way to lose it, nor naming something not carried a way to
	# have it, nor two things in one cell a way to carry more, nor a torch a sword.
	var missing: Dictionary = DelverPack.layout_of(pack.carried)
	(missing["box"] as Array).clear()
	assert_str(pack.arrange(missing)).is_equal(DelverPack.MISSING)
	var invented: Dictionary = DelverPack.layout_of(pack.carried)
	(invented["bag"] as Array).append({"id": "cccc-forged", "x": 5, "y": 5, "r": false})
	assert_str(pack.arrange(invented)).is_equal(DelverPack.NOT_HELD)
	var stacked: Dictionary = DelverPack.layout_of(pack.carried)
	(stacked["box"] as Array).append({"id": "aaaa-sword", "x": 0, "y": 0, "r": false})
	(stacked["worn"] as Array).clear()
	assert_str(pack.arrange(stacked)).is_equal(DelverPack.DOES_NOT_FIT)
	var miscast: Dictionary = DelverPack.layout_of(pack.carried)
	(miscast["box"] as Array).clear()
	(miscast["worn"] as Array).append({"id": "bbbb-torch", "slot": sword.get_slot()})
	assert_str(pack.arrange(miscast)).is_equal(DelverPack.WRONG_SLOT)
	# Every refusal left the pack as it was.
	assert_object(pack.carried.worn.get_weapon()).is_not_null()
	assert_array(pack.safe_box_ids()).is_equal(["bbbb-torch"])


func test_what_is_taken_lies_in_the_bag_and_what_is_put_down_leaves_it() -> void:
	var pack: DelverPack = _pack([])
	var found: ItemInstance = ItemInstance.new(_catalogue().find_definition(&"iron_sword"))
	assert_bool(pack.take(found)).is_true()
	assert_object(pack.find(found.item_id)).is_same(found)
	assert_object(pack.remove(found.item_id)).is_same(found)
	assert_object(pack.find(found.item_id)).is_null()


func test_the_gear_worn_is_what_the_delver_fights_and_moves_by() -> void:
	var pack: DelverPack = _pack([_row("aaaa-sword", SWORD)])
	var sword: ItemInstance = pack.find("aaaa-sword")
	pack.remove(sword.item_id)
	pack.carried.worn.equip(sword.get_slot(), sword)
	var effects: LoadoutEffects = pack.effects()
	assert_object(effects.weapon).is_same(sword.definition)
	assert_float(effects.weapon_damage_scale).is_equal_approx(sword.get_stats().damage_scale, 0.001)
	assert_float(effects.load_ratio).is_greater_equal(0.0)
	assert_float(effects.carry_capacity).is_greater(0.0)
