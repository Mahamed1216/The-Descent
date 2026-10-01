extends GdUnitTestSuite
## What all the gear adds up to, as the pack prints it: from the same numbers the game
## plays by, with no attributes anywhere, and short enough to fit its panel.

const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const BUCKLER: String = "res://src/resources/items/shields/bone_buckler.tres"
const LANTERN: String = "res://src/resources/items/lights/bone_lantern.tres"
const TORCH: String = "res://src/resources/items/lights/pitch_torch.tres"
const OWN_GUARD: String = "res://src/resources/player/default_block_profile.tres"
const KNIGHT: String = "res://src/resources/items/sets/knight_set.tres"
const KNIGHT_PIECES: Array[String] = [
	"res://src/resources/items/armour/knight_helm.tres",
	"res://src/resources/items/armour/knight_cuirass.tres",
	"res://src/resources/items/armour/knight_gauntlets.tres",
	"res://src/resources/items/armour/knight_greaves.tres",
	"res://src/resources/items/armour/knight_sabatons.tres",
	"res://src/resources/items/armour/knight_mantle.tres",
]

## The panel the sheet is printed in, as the pack lays it out.
const PANEL: Vector2 = Vector2(380.0, 396.0)


func _item(path: String) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(path))
	item.set_condition(1.0)
	return item


func _sets() -> Array[ArmourSet]:
	var sets: Array[ArmourSet] = [load(KNIGHT) as ArmourSet]
	return sets


func _texts(lines: Array[ItemDescription.Line]) -> Array[String]:
	var texts: Array[String] = []
	for line in lines:
		texts.append(line.text)
	return texts


func _tone_of(lines: Array[ItemDescription.Line], starts: String) -> int:
	for line in lines:
		if line.text.begins_with(starts):
			return line.tone
	return -1


func test_nothing_worn_says_what_is_missing() -> void:
	var lines: Array[ItemDescription.Line] = GearSheet.describe(
		Loadout.new(), load(OWN_GUARD), 0.0, 22.0
	)
	var texts: Array[String] = _texts(lines)
	(
		assert_array(texts)
		. contains(
			[
				"No weapon: you cannot strike",
				"Guard: your weapon",
				"No armour worn",
				"You carry no light",
				"Carrying 0.0 of 22.0 kg",
			]
		)
	)


func test_a_weapon_is_described_by_the_blows_its_own_roll_lands() -> void:
	var loadout: Loadout = Loadout.new()
	var sword: ItemInstance = _item(SWORD)
	loadout.equip(ItemSlot.Slot.WEAPON, sword)
	var weapon: WeaponItem = sword.definition as WeaponItem
	var scale: float = sword.get_stats().damage_scale
	var quick: int = roundi(weapon.light.damage * scale)
	var heavy: int = roundi(weapon.heavy.damage * scale)
	var texts: Array[String] = _texts(GearSheet.describe(loadout, load(OWN_GUARD), 0.0, 22.0))
	assert_array(texts).contains([sword.get_display_name()])
	(
		assert_array(texts)
		. contains(
			[
				(
					"Quick %d %s, heavy %d %s"
					% [
						quick,
						DamageType.to_name(weapon.light.kind),
						heavy,
						DamageType.to_name(weapon.heavy.kind),
					]
				)
			]
		)
	)


func test_a_shield_is_the_guard_and_a_lantern_the_light() -> void:
	var loadout: Loadout = Loadout.new()
	var buckler: ItemInstance = _item(BUCKLER)
	loadout.equip(ItemSlot.Slot.OFFHAND, buckler)
	var texts: Array[String] = _texts(GearSheet.describe(loadout, load(OWN_GUARD), 0.0, 22.0))
	assert_array(texts).contains(["Guard: %s" % buckler.get_display_name()])
	var guard: BlockProfile = (buckler.definition as ShieldItem).guard
	assert_array(texts).contains(
		["Stops %d%% of a blocked blow" % roundi(guard.damage_reduction * 100.0)]
	)
	# A shield in the hand and nothing else: no light in hand.
	assert_array(texts).contains(["You carry no light in hand"])

	loadout.equip(ItemSlot.Slot.LIGHT, _item(LANTERN))
	texts = _texts(GearSheet.describe(loadout, load(OWN_GUARD), 0.0, 22.0))
	var lantern: LightItem = load(LANTERN)
	assert_array(texts).contains(["Light reaches %d tiles" % roundi(lantern.light_radius / 32.0)])
	assert_array(texts).not_contains(["It takes your off hand"])


func test_a_torch_says_it_takes_the_off_hand() -> void:
	var loadout: Loadout = Loadout.new()
	loadout.equip(ItemSlot.Slot.OFFHAND, _item(TORCH))
	var texts: Array[String] = _texts(GearSheet.describe(loadout, load(OWN_GUARD), 0.0, 22.0))
	assert_array(texts).contains(["It takes your off hand"])


func test_set_pieces_count_and_name_the_rungs_they_earn() -> void:
	var loadout: Loadout = Loadout.new(_sets())
	for path in KNIGHT_PIECES.slice(0, 2):
		var piece: ItemInstance = _item(path)
		loadout.equip(piece.get_slot(), piece)
	var lines: Array[ItemDescription.Line] = GearSheet.describe(
		loadout, load(OWN_GUARD), 0.0, 22.0, _sets()
	)
	var knight: ArmourSet = load(KNIGHT)
	assert_array(_texts(lines)).contains(["Knight set, 2 of 6"])
	var rung: SetBonusTier = knight.tiers_for(2)[0]
	assert_array(_texts(lines)).contains(["2: %s" % rung.description])
	assert_int(_tone_of(lines, "2: ")).is_equal(ItemDescription.Tone.GOOD)
	# Points of armour, from the same composed numbers the game plays by.
	var slash: int = roundi(loadout.summarise().stats.reduction_slash * 100.0)
	(
		assert_bool(
			_texts(lines).any(func(text: String) -> bool: return text.contains("slash %d" % slash))
		)
		. is_true()
	)


func test_too_much_in_the_pack_is_said_as_a_cost() -> void:
	var lines: Array[ItemDescription.Line] = GearSheet.describe(
		Loadout.new(), load(OWN_GUARD), 30.0, 22.0
	)
	assert_int(_tone_of(lines, "Carrying")).is_equal(ItemDescription.Tone.BAD)


func test_the_fullest_gear_still_fits_the_panel() -> void:
	# Six pieces of one set earn every rung it has, and each rung is a line or two.
	var loadout: Loadout = Loadout.new(_sets())
	for path in KNIGHT_PIECES:
		var piece: ItemInstance = _item(path)
		loadout.equip(piece.get_slot(), piece)
	loadout.equip(ItemSlot.Slot.WEAPON, _item(SWORD))
	loadout.equip(ItemSlot.Slot.OFFHAND, _item(BUCKLER))
	loadout.equip(ItemSlot.Slot.LIGHT, _item(LANTERN))
	var rows: int = 0
	for line in GearSheet.describe(loadout, load(OWN_GUARD), 30.0, 22.0, _sets()):
		rows += PixelText.wrap(line.text, int(PANEL.x)).size()
	assert_int(rows * GlyphPainter.LINE_HEIGHT).is_less_equal(int(PANEL.y))
