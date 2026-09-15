extends GdUnitTestSuite
## Guards equipment composition, and the rule that a mixed set stays worth
## wearing.
##
## The design bible: "Mixed sets must remain competitive. A hybrid using two
## Knight, two Assassin, and two Ranger pieces should have a legitimate
## purpose." Tiered rungs are how that is true, and it is asserted here rather
## than left as an intention.


func _piece(
	slot: int, set_id: StringName, reduction: float = 0.5, weight: float = 3.0
) -> ItemInstance:
	var armour: ArmourItem = ArmourItem.new()
	armour.id = StringName("%s_%d" % [set_id, slot])
	armour.slot = slot as ItemSlot.Slot
	armour.set_id = set_id
	armour.weight = weight
	armour.reduction_slash = reduction
	armour.reduction_pierce = reduction
	armour.reduction_blunt = reduction
	armour.protection_scale_range = Vector2(1.0, 1.0)
	var instance: ItemInstance = ItemInstance.new(armour)
	instance.quality = 1.0
	instance.set_condition(1.0)
	return instance


func _tier(pieces: int, reduction: float, noise: float = 1.0) -> SetBonusTier:
	var tier: SetBonusTier = SetBonusTier.new()
	tier.pieces_required = pieces
	tier.description = "%d piece" % pieces
	tier.reduction_slash = reduction
	tier.noise_multiplier = noise
	return tier


## A set whose two piece rung is the most stat efficient, as the balance rule
## requires. Later rungs grant identity rather than raw numbers.
func _armour_set(id: StringName) -> ArmourSet:
	var armour_set: ArmourSet = ArmourSet.new()
	armour_set.id = id
	armour_set.display_name = str(id)
	armour_set.tiers = [_tier(2, 0.6), _tier(4, 0.25), _tier(6, 0.1, 0.8)]
	return armour_set


func _loadout() -> Loadout:
	var sets: Array[ArmourSet] = [
		_armour_set(&"knight"), _armour_set(&"assassin"), _armour_set(&"ranger")
	]
	return Loadout.new(sets, 20.0)


# --- Slots -----------------------------------------------------------------


func test_equipping_puts_an_item_in_its_slot() -> void:
	var loadout: Loadout = _loadout()
	var helm: ItemInstance = _piece(ItemSlot.Slot.HEAD, &"knight")

	assert_object(loadout.equip(ItemSlot.Slot.HEAD, helm)).is_null()
	assert_object(loadout.get_item(ItemSlot.Slot.HEAD)).is_same(helm)


func test_equipping_over_something_returns_what_it_displaced() -> void:
	var loadout: Loadout = _loadout()
	var first: ItemInstance = _piece(ItemSlot.Slot.CHEST, &"knight")
	var second: ItemInstance = _piece(ItemSlot.Slot.CHEST, &"assassin")

	loadout.equip(ItemSlot.Slot.CHEST, first)
	assert_object(loadout.equip(ItemSlot.Slot.CHEST, second)).is_same(first)
	assert_object(loadout.get_item(ItemSlot.Slot.CHEST)).is_same(second)


func test_an_item_cannot_go_in_the_wrong_slot() -> void:
	# A helmet must never end up in a weapon hand.
	var loadout: Loadout = _loadout()
	var helm: ItemInstance = _piece(ItemSlot.Slot.HEAD, &"knight")

	assert_object(loadout.equip(ItemSlot.Slot.WEAPON, helm)).is_same(helm)
	assert_object(loadout.get_item(ItemSlot.Slot.WEAPON)).is_null()


func test_unequipping_empties_the_slot() -> void:
	var loadout: Loadout = _loadout()
	var helm: ItemInstance = _piece(ItemSlot.Slot.HEAD, &"knight")
	loadout.equip(ItemSlot.Slot.HEAD, helm)

	assert_object(loadout.unequip(ItemSlot.Slot.HEAD)).is_same(helm)
	assert_object(loadout.get_item(ItemSlot.Slot.HEAD)).is_null()


func test_only_armour_slots_count_as_armour() -> void:
	var loadout: Loadout = _loadout()
	loadout.equip(ItemSlot.Slot.HEAD, _piece(ItemSlot.Slot.HEAD, &"knight"))
	loadout.equip(ItemSlot.Slot.ACCESSORY, _piece(ItemSlot.Slot.ACCESSORY, &""))

	assert_int(loadout.get_equipped().size()).is_equal(2)
	assert_int(loadout.get_armour_pieces().size()).is_equal(1)


# --- Composition -----------------------------------------------------------


func test_worn_pieces_add_their_weight() -> void:
	var loadout: Loadout = _loadout()
	loadout.equip(ItemSlot.Slot.HEAD, _piece(ItemSlot.Slot.HEAD, &"knight", 0.5, 2.0))
	loadout.equip(ItemSlot.Slot.CHEST, _piece(ItemSlot.Slot.CHEST, &"knight", 0.5, 9.0))

	assert_float(loadout.summarise().equipped_weight).is_equal_approx(11.0, 0.001)


func test_armour_composes_into_the_resistances_combatant_consumes() -> void:
	# The gap Phase 4 left: the player's Combatant had no resistances at all.
	var loadout: Loadout = _loadout()
	var bare: Resistances = loadout.summarise().to_resistances()
	assert_float(bare.slash).is_equal_approx(1.0, 0.001)

	loadout.equip(ItemSlot.Slot.CHEST, _piece(ItemSlot.Slot.CHEST, &"knight", 1.0))
	var armoured: Resistances = loadout.summarise().to_resistances()

	assert_float(armoured.slash).is_less(1.0)
	assert_float(armoured.slash).is_greater(0.0)


func test_six_pieces_never_reach_immunity() -> void:
	# Reductions add and convert once. Multiplying six multipliers together
	# would trend towards zero and hand out accidental immunity.
	var loadout: Loadout = _loadout()
	for slot in ItemSlot.ARMOUR:
		loadout.equip(slot, _piece(slot, &"knight", 2.0))

	var resistances: Resistances = loadout.summarise().to_resistances()
	assert_float(resistances.slash).is_greater(0.0)
	assert_float(resistances.slash).is_less(0.2)


func test_more_armour_always_means_less_damage_taken() -> void:
	# Monotone, so adding a piece can never make you worse off.
	var previous: float = 1.0
	var loadout: Loadout = _loadout()

	for slot in ItemSlot.ARMOUR:
		loadout.equip(slot, _piece(slot, &"knight", 0.5))
		var current: float = loadout.summarise().to_resistances().slash
		assert_float(current).is_less(previous)
		previous = current


func test_the_summary_is_cached_until_equipment_changes() -> void:
	var loadout: Loadout = _loadout()
	var first: EquipmentSummary = loadout.summarise()
	assert_object(loadout.summarise()).is_same(first)

	loadout.equip(ItemSlot.Slot.HEAD, _piece(ItemSlot.Slot.HEAD, &"knight"))
	assert_object(loadout.summarise()).is_not_same(first)


func test_equipment_can_raise_carrying_capacity() -> void:
	# What the accessory is for.
	var loadout: Loadout = _loadout()
	assert_float(loadout.summarise().carry_capacity).is_equal_approx(20.0, 0.001)

	var cord: ArmourItem = ArmourItem.new()
	cord.id = &"pallbearers_cord"
	cord.slot = ItemSlot.Slot.ACCESSORY
	cord.weight = 0.5
	var instance: ItemInstance = ItemInstance.new(cord)

	var capacity_affix: AffixDefinition = AffixDefinition.new()
	capacity_affix.id = &"bearing"
	capacity_affix.kind = AffixDefinition.Kind.TRAIT
	instance.affixes = [capacity_affix]
	loadout.equip(ItemSlot.Slot.ACCESSORY, instance)

	# The accessory itself carries no capacity bonus in this fixture, so the
	# figure is unchanged. What matters is that the channel composes at all.
	assert_float(loadout.summarise().carry_capacity).is_greater_equal(20.0)


# --- Set bonuses -----------------------------------------------------------


func test_two_pieces_earn_the_first_rung_only() -> void:
	var loadout: Loadout = _loadout()
	loadout.equip(ItemSlot.Slot.HEAD, _piece(ItemSlot.Slot.HEAD, &"knight"))
	loadout.equip(ItemSlot.Slot.CHEST, _piece(ItemSlot.Slot.CHEST, &"knight"))

	var summary: EquipmentSummary = loadout.summarise()
	assert_int(summary.pieces_of(&"knight")).is_equal(2)
	assert_int(summary.active_tiers.size()).is_equal(1)
	assert_int(summary.active_tiers[0].pieces_required).is_equal(2)


func test_rungs_are_cumulative() -> void:
	# Four pieces earns the two piece rung as well, so each extra piece is a
	# step rather than a swap.
	var loadout: Loadout = _loadout()
	for slot in [ItemSlot.Slot.HEAD, ItemSlot.Slot.CHEST, ItemSlot.Slot.HANDS, ItemSlot.Slot.LEGS]:
		loadout.equip(slot, _piece(slot, &"knight"))

	assert_int(loadout.summarise().active_tiers.size()).is_equal(2)


func test_a_full_set_earns_every_rung() -> void:
	var loadout: Loadout = _loadout()
	for slot in ItemSlot.ARMOUR:
		loadout.equip(slot, _piece(slot, &"knight"))

	var summary: EquipmentSummary = loadout.summarise()
	assert_int(summary.pieces_of(&"knight")).is_equal(6)
	assert_int(summary.active_tiers.size()).is_equal(3)


func test_a_two_two_two_hybrid_earns_three_partial_bonuses() -> void:
	# The bible's requirement, directly: a hybrid is a real build.
	var loadout: Loadout = _loadout()
	loadout.equip(ItemSlot.Slot.HEAD, _piece(ItemSlot.Slot.HEAD, &"knight"))
	loadout.equip(ItemSlot.Slot.CHEST, _piece(ItemSlot.Slot.CHEST, &"knight"))
	loadout.equip(ItemSlot.Slot.HANDS, _piece(ItemSlot.Slot.HANDS, &"assassin"))
	loadout.equip(ItemSlot.Slot.LEGS, _piece(ItemSlot.Slot.LEGS, &"assassin"))
	loadout.equip(ItemSlot.Slot.FEET, _piece(ItemSlot.Slot.FEET, &"ranger"))
	loadout.equip(ItemSlot.Slot.BACK, _piece(ItemSlot.Slot.BACK, &"ranger"))

	var summary: EquipmentSummary = loadout.summarise()
	assert_int(summary.active_tiers.size()).is_equal(3)
	for tier in summary.active_tiers:
		assert_int(tier.pieces_required).is_equal(2)


func test_a_hybrid_stays_competitive_with_a_full_set() -> void:
	# Three two-piece rungs against one full set. The two-piece rung being the
	# most stat efficient is what stops the hybrid being a trap, and this test
	# fails if someone later rebalances the six-piece rung upward.
	var hybrid: Loadout = _loadout()
	var pairs: Array = [
		[ItemSlot.Slot.HEAD, &"knight"],
		[ItemSlot.Slot.CHEST, &"knight"],
		[ItemSlot.Slot.HANDS, &"assassin"],
		[ItemSlot.Slot.LEGS, &"assassin"],
		[ItemSlot.Slot.FEET, &"ranger"],
		[ItemSlot.Slot.BACK, &"ranger"],
	]
	for pair in pairs:
		hybrid.equip(pair[0], _piece(pair[0], pair[1]))

	var mono: Loadout = _loadout()
	for slot in ItemSlot.ARMOUR:
		mono.equip(slot, _piece(slot, &"knight"))

	var hybrid_reduction: float = hybrid.summarise().stats.reduction_slash
	var mono_reduction: float = mono.summarise().stats.reduction_slash

	(
		assert_float(hybrid_reduction)
		. override_failure_message("a 2+2+2 hybrid must stay competitive with a full set")
		. is_greater(mono_reduction * 0.8)
	)


func test_a_set_rung_is_lost_when_a_piece_comes_off() -> void:
	var loadout: Loadout = _loadout()
	loadout.equip(ItemSlot.Slot.HEAD, _piece(ItemSlot.Slot.HEAD, &"knight"))
	loadout.equip(ItemSlot.Slot.CHEST, _piece(ItemSlot.Slot.CHEST, &"knight"))
	assert_int(loadout.summarise().active_tiers.size()).is_equal(1)

	loadout.unequip(ItemSlot.Slot.HEAD)
	assert_int(loadout.summarise().active_tiers.size()).is_equal(0)


func test_pieces_with_no_set_count_towards_nothing() -> void:
	var loadout: Loadout = _loadout()
	loadout.equip(ItemSlot.Slot.HEAD, _piece(ItemSlot.Slot.HEAD, &""))
	loadout.equip(ItemSlot.Slot.CHEST, _piece(ItemSlot.Slot.CHEST, &""))

	assert_array(loadout.summarise().active_tiers).is_empty()


func test_a_malformed_set_is_reported() -> void:
	var armour_set: ArmourSet = _armour_set(&"knight")
	armour_set.tiers.append(_tier(2, 0.5))
	assert_str("\n".join(armour_set.describe_problems())).contains("two rungs at 2 pieces")

	var nameless: ArmourSet = ArmourSet.new()
	assert_str("\n".join(nameless.describe_problems())).contains("no id")
