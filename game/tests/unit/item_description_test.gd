extends GdUnitTestSuite
## What the pack says about an item: where it goes and what it does, from the same
## composed numbers the game plays by.

const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const CUIRASS: String = "res://src/resources/items/armour/knight_cuirass.tres"
const TORCH: String = "res://src/resources/items/lights/pitch_torch.tres"
const LANTERN: String = "res://src/resources/items/lights/bone_lantern.tres"
const CORD: String = "res://src/resources/items/armour/pallbearers_cord.tres"
const EYE: String = "res://src/resources/items/organs/eye_of_cthulhu.tres"
const KNIGHT_SET: String = "res://src/resources/items/sets/knight_set.tres"


func _item(path: String, quality: float = 0.5) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(path))
	item.quality = quality
	item.set_condition(1.0)
	return item


func _texts(item: ItemInstance, sets: Array[ArmourSet] = []) -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for line in ItemDescription.describe(item, sets):
		texts.append(line.text)
	return texts


func _line_starting(item: ItemInstance, start: String) -> ItemDescription.Line:
	for line in ItemDescription.describe(item):
		if line.text.begins_with(start):
			return line
	return null


## The number in a line such as "Quick 14 slash".
func _number_in(line: ItemDescription.Line) -> int:
	return line.text.split(" ")[1].to_int()


func test_every_item_says_which_part_of_the_body_it_is_for() -> void:
	assert_array(_texts(_item(SWORD))).contains(["Held in the main hand"])
	assert_array(_texts(_item(CUIRASS))).contains(["Worn on the chest"])
	assert_array(_texts(_item(TORCH))).contains(["Held in the off hand"])
	assert_array(_texts(_item(LANTERN))).contains(["Hung from the belt"])
	assert_array(_texts(_item(CORD))).contains(["Worn as an accessory"])
	assert_array(_texts(_item(EYE))).contains(["Installed by surgery"])


func test_the_name_comes_first_and_the_rarity_and_kind_after_it() -> void:
	var sword: ItemInstance = _item(SWORD)
	sword.rarity = ItemRarity.Tier.RARE
	var lines: Array[ItemDescription.Line] = ItemDescription.describe(sword)
	assert_str(lines[0].text).is_equal("Iron Sword")
	assert_int(lines[0].tone).is_equal(ItemDescription.Tone.NAME)
	assert_str(lines[1].text).is_equal("Rare sword")


func test_a_swing_is_described_by_the_damage_it_really_does() -> void:
	var sword: ItemInstance = _item(SWORD, 1.0)
	var weapon: WeaponItem = sword.definition as WeaponItem
	var expected: int = roundi(weapon.light.damage * sword.get_stats().damage_scale)
	assert_array(_texts(sword)).contains(["Quick %d slash" % expected])


func test_a_better_roll_reads_as_a_bigger_number() -> void:
	# The whole point of showing stats: two swords of one name are not the same.
	var poor: int = _number_in(_line_starting(_item(SWORD, 0.0), "Heavy"))
	var fine: int = _number_in(_line_starting(_item(SWORD, 1.0), "Heavy"))
	assert_int(fine).is_greater(poor)


func test_wear_takes_its_share_off_what_is_shown() -> void:
	var sharp: ItemInstance = _item(SWORD, 1.0)
	var worn: ItemInstance = _item(SWORD, 1.0)
	worn.set_condition(0.3)
	assert_int(_number_in(_line_starting(worn, "Quick"))).is_less(
		_number_in(_line_starting(sharp, "Quick"))
	)
	assert_int(_line_starting(worn, "Condition").tone).is_equal(ItemDescription.Tone.BAD)


func test_armour_shows_what_it_stops_and_what_it_costs() -> void:
	var cuirass: ItemInstance = _item(CUIRASS)
	var stats: ItemStats = cuirass.get_stats()
	var texts: PackedStringArray = _texts(cuirass)
	assert_array(texts).contains(["Slash armour %d" % roundi(stats.reduction_slash * 100.0)])
	assert_array(texts).contains(["Pierce armour %d" % roundi(stats.reduction_pierce * 100.0)])

	# Plate is loud and slow, and says so in the colour of a cost.
	assert_int(_line_starting(cuirass, "Noise +").tone).is_equal(ItemDescription.Tone.BAD)
	assert_int(_line_starting(cuirass, "Speed -").tone).is_equal(ItemDescription.Tone.BAD)


func test_the_accessory_shows_the_carrying_it_is_for() -> void:
	var line: ItemDescription.Line = _line_starting(_item(CORD), "Carry +")
	assert_object(line).is_not_null()
	assert_int(line.tone).is_equal(ItemDescription.Tone.GOOD)


func test_a_light_says_how_far_it_reaches_and_what_it_costs_to_hold() -> void:
	var torch_lines: PackedStringArray = _texts(_item(TORCH))
	assert_array(torch_lines).contains(["Takes a hand to carry"])
	assert_array(_texts(_item(LANTERN))).contains(["Leaves both hands free"])
	var reach: int = roundi((load(TORCH) as LightItem).light_radius / ItemDescription.TILE)
	assert_array(torch_lines).contains(["Lights %d tiles around you" % reach])


func test_weight_is_always_shown() -> void:
	var cuirass: ItemInstance = _item(CUIRASS)
	assert_array(_texts(cuirass)).contains(["Weight %.1f kg" % cuirass.get_weight()])


func test_a_set_piece_names_its_set() -> void:
	var sets: Array[ArmourSet] = [load(KNIGHT_SET)]
	var named: String = sets[0].display_name
	assert_array(_texts(_item(CUIRASS), sets)).contains(["Part of the %s set" % named])
	# Not a guess from the id when the set is not known.
	for text in _texts(_item(CUIRASS)):
		assert_bool(text.begins_with("Part of")).is_false()


func test_changes_are_written_as_signed_percentages() -> void:
	assert_str(ItemDescription.percent_change(1.2)).is_equal("+20%")
	assert_str(ItemDescription.percent_change(0.85)).is_equal("-15%")
	assert_str(ItemDescription.percent_change(1.0)).is_equal("+0%")


func test_every_description_can_be_written_in_the_painted_font() -> void:
	var sets: Array[ArmourSet] = [load(KNIGHT_SET)]
	var missing: Dictionary = {}
	for path in [SWORD, CUIRASS, TORCH, LANTERN, CORD, EYE]:
		for text in _texts(_item(path), sets):
			for index in text.length():
				if not GlyphPainter.has_glyph(text[index]):
					missing[text[index]] = true
	(
		assert_int(missing.size())
		. override_failure_message("descriptions write %s" % ", ".join(missing.keys()))
		. is_equal(0)
	)


func test_nothing_describes_as_nothing() -> void:
	assert_array(ItemDescription.describe(null)).is_empty()
