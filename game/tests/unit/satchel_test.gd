extends GdUnitTestSuite
## The satchel (decision 0039): reagents counted rather than carried in cells, at risk on a
## run like gold, banked through the gate, lost with a death, and kept in a save.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"


func test_counts_go_up_and_down_and_never_below_nothing() -> void:
	var satchel: Satchel = Satchel.new()
	satchel.add(&"grave_dust", 3)
	satchel.add(&"grave_dust")
	assert_int(satchel.count(&"grave_dust")).is_equal(4)
	assert_bool(satchel.take(&"grave_dust", 5)).is_false()
	assert_int(satchel.count(&"grave_dust")).is_equal(4)
	assert_bool(satchel.take(&"grave_dust", 4)).is_true()
	assert_bool(satchel.is_empty()).is_true()
	satchel.add(&"grave_dust", 0)
	assert_bool(satchel.is_empty()).is_true()


func test_a_saved_satchel_comes_back_and_a_bad_count_does_not() -> void:
	var satchel: Satchel = Satchel.new()
	satchel.add(&"star_glass", 2)
	satchel.add(&"brimstone", 7)
	var restored: Satchel = Satchel.from_dictionary(satchel.to_dictionary())
	assert_int(restored.count(&"star_glass")).is_equal(2)
	assert_int(restored.count(&"brimstone")).is_equal(7)
	var edited: Satchel = Satchel.from_dictionary({"sunstone": -4, "glowmoss": "x"})
	assert_bool(edited.is_empty()).is_true()


func test_extraction_banks_the_reagents_and_a_death_loses_them() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new(4, 4)
	carried.satchel.add(&"brimstone", 5)
	var extracted: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED)
	assert_int(extracted.reagents_to_stash.count(&"brimstone")).is_equal(5)
	assert_int(carried.satchel.count(&"brimstone")).is_equal(5)

	var died: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)
	assert_bool(died.reagents_to_stash.is_empty()).is_true()
	assert_int(died.reagents_lost.count(&"brimstone")).is_equal(5)


func test_a_settled_run_adds_its_reagents_to_the_satchel_at_home() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.satchel.add(&"brimstone", 1)
	var carried: CarriedLoadout = CarriedLoadout.new(4, 4)
	carried.satchel.add(&"brimstone", 2)
	carried.satchel.add(&"sunstone", 1)
	profile.settle("run-1", RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED))
	assert_int(profile.satchel.count(&"brimstone")).is_equal(3)
	assert_int(profile.satchel.count(&"sunstone")).is_equal(1)
	# Settling the same run again adds nothing.
	profile.settle("run-1", RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED))
	assert_int(profile.satchel.count(&"brimstone")).is_equal(3)


func test_the_satchel_is_kept_in_the_profile_and_in_a_run_save() -> void:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var profile: PlayerProfile = PlayerProfile.new()
	profile.satchel.add(&"lamp_oil", 4)
	var loaded: PlayerProfile = PlayerProfile.new()
	loaded.from_dictionary(profile.to_dictionary(), catalogue)
	assert_int(loaded.satchel.count(&"lamp_oil")).is_equal(4)

	var carried: CarriedLoadout = CarriedLoadout.new(4, 4)
	carried.satchel.add(&"witch_hair", 2)
	var restored: CarriedLoadout = CarriedLoadout.from_dictionary(
		carried.to_dictionary(), catalogue
	)
	assert_int(restored.satchel.count(&"witch_hair")).is_equal(2)


func test_a_profile_saved_before_the_crucible_loads_with_an_empty_satchel() -> void:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var old: Dictionary = PlayerProfile.new().to_dictionary()
	old.erase("satchel")
	var loaded: PlayerProfile = PlayerProfile.new()
	loaded.from_dictionary(old, catalogue)
	assert_bool(loaded.satchel.is_empty()).is_true()
