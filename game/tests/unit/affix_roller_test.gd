extends GdUnitTestSuite
## The "invalid affix combinations cannot roll" acceptance test.
##
## Validity is re-derived by [AffixRules] rather than taken from the roller, so
## these do not reduce to asking the roller whether it approves of itself. The
## same split as [FloorValidator] against [FloorGenerator] in Phase 3.

const SWEEP: int = 400


func _affix(
	id: StringName, kind: int, group: StringName = &"", weight: float = 1.0
) -> AffixDefinition:
	var affix: AffixDefinition = AffixDefinition.new()
	affix.id = id
	affix.display_name = str(id)
	affix.kind = kind as AffixDefinition.Kind
	affix.group = group
	affix.weight = weight
	return affix


func _sword() -> ItemDefinition:
	var definition: ItemDefinition = WeaponItem.new()
	definition.id = &"test_sword"
	definition.slot = ItemSlot.Slot.WEAPON
	definition.family = &"sword"
	return definition


func _band(count: int, stat_cap: int, trait_needed: bool = false) -> RarityBand:
	var band: RarityBand = RarityBand.new()
	band.rarity = ItemRarity.Tier.RARE
	band.affix_min = count
	band.affix_max = count
	band.stat_affix_cap = stat_cap
	band.requires_trait = trait_needed
	return band


## A pool where "keen" and "serrated" cannot coexist, declared on one side only.
func _conflicting_pool() -> Array[AffixDefinition]:
	var keen: AffixDefinition = _affix(&"keen", AffixDefinition.Kind.PROPERTY)
	keen.tags = [&"sharp"]

	var serrated: AffixDefinition = _affix(&"serrated", AffixDefinition.Kind.PROPERTY)
	serrated.excludes_tags = [&"sharp"]

	var heavy: AffixDefinition = _affix(&"heavy", AffixDefinition.Kind.PROPERTY)
	var balanced: AffixDefinition = _affix(&"balanced", AffixDefinition.Kind.PROPERTY)
	return [keen, serrated, heavy, balanced]


# --- The acceptance test ---------------------------------------------------


func test_invalid_affix_combinations_never_roll() -> void:
	var pool: Array[AffixDefinition] = _conflicting_pool()
	var definition: ItemDefinition = _sword()
	var band: RarityBand = _band(3, 3)

	for seed_value in range(1, SWEEP + 1):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			definition, ItemRarity.Tier.RARE, pool, band, DeterministicRng.new(seed_value)
		)
		(
			assert_bool(AffixRules.is_valid_combination(chosen))
			. override_failure_message("seed %d rolled an invalid combination" % seed_value)
			. is_true()
		)


func test_conflicting_affixes_never_appear_together() -> void:
	var pool: Array[AffixDefinition] = _conflicting_pool()
	var band: RarityBand = _band(3, 3)

	for seed_value in range(1, SWEEP + 1):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.RARE, pool, band, DeterministicRng.new(seed_value)
		)
		var ids: Array[StringName] = []
		for affix in chosen:
			ids.append(affix.id)
		(
			assert_bool(ids.has(&"keen") and ids.has(&"serrated"))
			. override_failure_message("seed %d rolled keen alongside serrated" % seed_value)
			. is_false()
		)


func test_exclusion_works_whichever_side_declares_it() -> void:
	# Only one author has to know about the incompatibility.
	var a: AffixDefinition = _affix(&"a", AffixDefinition.Kind.PROPERTY)
	a.tags = [&"loud"]
	var b: AffixDefinition = _affix(&"b", AffixDefinition.Kind.PROPERTY)
	b.excludes_tags = [&"loud"]

	assert_bool(AffixRules.conflicts(a, b)).is_true()
	assert_bool(AffixRules.conflicts(b, a)).is_true()


func test_two_affixes_from_one_group_never_co_occur() -> void:
	var pool: Array[AffixDefinition] = [
		_affix(&"sharp_one", AffixDefinition.Kind.STAT, &"edge"),
		_affix(&"sharp_two", AffixDefinition.Kind.STAT, &"edge"),
		_affix(&"sharp_three", AffixDefinition.Kind.STAT, &"edge"),
	]
	var band: RarityBand = _band(3, 3)

	for seed_value in range(1, 100):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.RARE, pool, band, DeterministicRng.new(seed_value)
		)
		(
			assert_int(chosen.size())
			. override_failure_message(
				"seed %d rolled more than one affix from the edge group" % seed_value
			)
			. is_equal(1)
		)


func test_an_affix_above_the_item_rarity_never_appears() -> void:
	var common: AffixDefinition = _affix(&"common_edge", AffixDefinition.Kind.STAT)
	var legendary: AffixDefinition = _affix(&"legendary_edge", AffixDefinition.Kind.STAT)
	legendary.min_rarity = ItemRarity.Tier.LEGENDARY
	var pool: Array[AffixDefinition] = [common, legendary]

	for seed_value in range(1, 100):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.COMMON, pool, _band(1, 1), DeterministicRng.new(seed_value)
		)
		for affix in chosen:
			assert_str(str(affix.id)).is_not_equal("legendary_edge")


func test_an_affix_outside_its_allowed_slot_never_appears() -> void:
	var helmet_only: AffixDefinition = _affix(&"visored", AffixDefinition.Kind.PROPERTY)
	helmet_only.allowed_slots = [int(ItemSlot.Slot.HEAD)]
	var anywhere: AffixDefinition = _affix(&"plain", AffixDefinition.Kind.PROPERTY)

	for seed_value in range(1, 60):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			_sword(),
			ItemRarity.Tier.RARE,
			[helmet_only, anywhere],
			_band(1, 1),
			DeterministicRng.new(seed_value)
		)
		for affix in chosen:
			assert_str(str(affix.id)).is_equal("plain")


func test_an_affix_outside_its_allowed_family_never_appears() -> void:
	# The bible's weapon identities: a hammer should never roll a blade affix.
	var bladed: AffixDefinition = _affix(&"keen_edge", AffixDefinition.Kind.STAT)
	bladed.allowed_families = [&"sword", &"dagger"]

	var hammer: ItemDefinition = _sword()
	hammer.family = &"hammer"

	for seed_value in range(1, 60):
		(
			assert_array(
				AffixRoller.roll(
					hammer,
					ItemRarity.Tier.RARE,
					[bladed],
					_band(2, 2),
					DeterministicRng.new(seed_value)
				)
			)
			. is_empty()
		)


# --- The stat cap ----------------------------------------------------------


func test_the_stat_cap_stops_an_item_being_a_stack_of_damage_rolls() -> void:
	# "The rarest items must not simply multiply damage."
	var pool: Array[AffixDefinition] = [
		_affix(&"stat_a", AffixDefinition.Kind.STAT, &"a"),
		_affix(&"stat_b", AffixDefinition.Kind.STAT, &"b"),
		_affix(&"stat_c", AffixDefinition.Kind.STAT, &"c"),
		_affix(&"stat_d", AffixDefinition.Kind.STAT, &"d"),
		_affix(&"prop_a", AffixDefinition.Kind.PROPERTY, &"e"),
		_affix(&"prop_b", AffixDefinition.Kind.PROPERTY, &"f"),
	]
	var band: RarityBand = _band(4, 2)

	for seed_value in range(1, 200):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.RARE, pool, band, DeterministicRng.new(seed_value)
		)
		var stats: int = AffixRules.count_of_kind(chosen, AffixDefinition.Kind.STAT)
		(
			assert_int(stats)
			. override_failure_message(
				"seed %d rolled %d stat affixes against a cap of 2" % [seed_value, stats]
			)
			. is_less_equal(2)
		)


func test_a_band_requiring_a_trait_always_gets_one() -> void:
	var pool: Array[AffixDefinition] = [
		_affix(&"stat_a", AffixDefinition.Kind.STAT, &"a", 50.0),
		_affix(&"stat_b", AffixDefinition.Kind.STAT, &"b", 50.0),
		_affix(&"prop_a", AffixDefinition.Kind.PROPERTY, &"c", 50.0),
		_affix(&"the_trait", AffixDefinition.Kind.TRAIT, &"d", 0.1),
	]
	var band: RarityBand = _band(3, 1, true)

	for seed_value in range(1, 200):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.LEGENDARY, pool, band, DeterministicRng.new(seed_value)
		)
		(
			assert_int(AffixRules.count_of_kind(chosen, AffixDefinition.Kind.TRAIT))
			. override_failure_message("seed %d produced a legendary with no trait" % seed_value)
			. is_greater_equal(1)
		)


# --- Determinism and degradation -------------------------------------------


func test_the_same_seed_rolls_the_same_affixes() -> void:
	var pool: Array[AffixDefinition] = _conflicting_pool()
	for seed_value in [1, 55, 9090]:
		var first: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.RARE, pool, _band(2, 2), DeterministicRng.new(seed_value)
		)
		var second: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.RARE, pool, _band(2, 2), DeterministicRng.new(seed_value)
		)
		assert_int(second.size()).is_equal(first.size())
		for index in first.size():
			assert_str(str(second[index].id)).is_equal(str(first[index].id))


func test_different_seeds_produce_different_affixes() -> void:
	# Guards against a pool collapsing to one entry that is always picked.
	var pool: Array[AffixDefinition] = _conflicting_pool()
	var seen: Dictionary = {}
	for seed_value in range(1, 40):
		var chosen: Array[AffixDefinition] = AffixRoller.roll(
			_sword(), ItemRarity.Tier.RARE, pool, _band(1, 1), DeterministicRng.new(seed_value)
		)
		if not chosen.is_empty():
			seen[chosen[0].id] = true
	assert_int(seen.size()).is_greater(1)


func test_an_exhausted_pool_returns_fewer_affixes_rather_than_an_invalid_one() -> void:
	# Everything conflicts with everything, so only one can ever be chosen.
	var pool: Array[AffixDefinition] = [
		_affix(&"one", AffixDefinition.Kind.PROPERTY, &"only"),
		_affix(&"two", AffixDefinition.Kind.PROPERTY, &"only"),
	]
	var chosen: Array[AffixDefinition] = AffixRoller.roll(
		_sword(), ItemRarity.Tier.RARE, pool, _band(5, 5), DeterministicRng.new(3)
	)

	assert_int(chosen.size()).is_equal(1)
	assert_bool(AffixRules.is_valid_combination(chosen)).is_true()


func test_an_empty_pool_rolls_nothing_without_complaint() -> void:
	var empty: Array[AffixDefinition] = []
	(
		assert_array(
			AffixRoller.roll(
				_sword(), ItemRarity.Tier.RARE, empty, _band(3, 3), DeterministicRng.new(1)
			)
		)
		. is_empty()
	)


func test_a_band_asking_for_no_affixes_rolls_none() -> void:
	(
		assert_array(
			AffixRoller.roll(
				_sword(),
				ItemRarity.Tier.WORN,
				_conflicting_pool(),
				_band(0, 0),
				DeterministicRng.new(1)
			)
		)
		. is_empty()
	)
