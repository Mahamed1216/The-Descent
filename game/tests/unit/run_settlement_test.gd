extends GdUnitTestSuite
## The Phase 6 acceptance tests for what a run is worth.
##
## "Extracted loot persists; dead players do not retain unsecured carried loot;
## duplicate extraction cannot duplicate items."
##
## Settlement is pure, so every rule here is asserted against data rather than
## against a dungeon. The interactions between the rules get their own tests,
## because that is where a protection system usually goes wrong: not in whether
## the relic works, but in what the relic does to the insurance.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const SWORD: StringName = &"iron_sword"
const CUIRASS: StringName = &"knight_cuirass"
const CORD: StringName = &"pallbearers_cord"


func _catalogue() -> ItemCatalogue:
	return load(CATALOGUE)


func _item(id: StringName) -> ItemInstance:
	return ItemInstance.new(_catalogue().find_definition(id))


## A relic with a chosen number of uses left.
func _relic(charges_left: int = 5) -> ItemInstance:
	var definition: RelicItem = RelicItem.new()
	definition.id = &"test_relic"
	definition.display_name = "Test Relic"
	definition.slot = ItemSlot.Slot.ACCESSORY
	definition.grid_size = Vector2i.ONE
	definition.weight = 0.2
	definition.charges = 5

	var instance: ItemInstance = ItemInstance.new(definition)
	instance.charges_remaining = charges_left
	return instance


## A run carrying a sword on the body and a breastplate in the bag.
func _carried() -> CarriedLoadout:
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.worn.equip(ItemSlot.Slot.WEAPON, _item(SWORD))
	carried.bag.place(_item(CUIRASS), Vector2i.ZERO)
	return carried


func _ids(items: Array[ItemInstance]) -> Array[String]:
	var ids: Array[String] = []
	for item in items:
		ids.append(String(item.definition.id))
	ids.sort()
	return ids


# --- Extraction ---------------------------------------------------------------


func test_extracting_brings_everything_home() -> void:
	var result: RunSettlement.Result = RunSettlement.settle(
		_carried(), RunOutcome.Kind.EXTRACTED, []
	)

	assert_array(_ids(result.to_stash)).is_equal(["iron_sword", "knight_cuirass"])
	assert_array(result.lost).is_empty()


func test_no_outcome_pays_any_currency() -> void:
	# Decision 0013 took the faucet out of play: a hard capped supply cannot fund
	# one. A run pays in loot, and currency reaches a player through a contract, a
	# bounty, or somebody buying what they found.
	for outcome in [RunOutcome.Kind.EXTRACTED, RunOutcome.Kind.DIED, RunOutcome.Kind.ABANDONED]:
		var result: RunSettlement.Result = RunSettlement.settle(_carried(), outcome, [])
		(
			assert_bool("currency_reward" in result)
			. override_failure_message(
				"settling %s still reports currency" % RunOutcome.to_name(outcome)
			)
			. is_false()
		)


# --- Death --------------------------------------------------------------------


func test_a_dead_player_keeps_nothing_they_carried_or_wore() -> void:
	# The acceptance criterion, and the owner's rule that death takes what you
	# were wearing as well as what you were holding.
	var result: RunSettlement.Result = RunSettlement.settle(_carried(), RunOutcome.Kind.DIED)

	(
		assert_array(result.to_stash)
		. override_failure_message("a dead player still banked something they were carrying")
		. is_empty()
	)
	assert_array(_ids(result.lost)).is_equal(["iron_sword", "knight_cuirass"])


func test_an_abandoned_run_loses_the_same_as_a_death() -> void:
	# Otherwise closing the window is a way to keep your loot, and death becomes
	# optional.
	var result: RunSettlement.Result = RunSettlement.settle(_carried(), RunOutcome.Kind.ABANDONED)
	assert_array(result.to_stash).is_empty()
	assert_int(result.lost.size()).is_equal(2)


# --- The safe box -------------------------------------------------------------


func test_the_safe_box_comes_home_from_a_death() -> void:
	var carried: CarriedLoadout = _carried()
	carried.safe_box.place(_item(CORD), Vector2i.ZERO)

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)

	(
		assert_array(_ids(result.to_stash))
		. override_failure_message(
			"the safe box did not survive a death, which is the only thing it is for"
		)
		. is_equal(["pallbearers_cord"])
	)
	assert_array(_ids(result.lost)).is_equal(["iron_sword", "knight_cuirass"])


# --- Insurance ----------------------------------------------------------------


func test_an_insured_item_comes_home_when_nobody_looted_it() -> void:
	var carried: CarriedLoadout = _carried()
	var sword: ItemInstance = carried.worn.get_item(ItemSlot.Slot.WEAPON)
	var policy: InsurancePolicy = InsurancePolicy.new(sword, 15)

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED, [policy])

	assert_array(_ids(result.to_stash)).is_equal(["iron_sword"])
	assert_array(_ids(result.returned_by_insurance)).is_equal(["iron_sword"])
	assert_array(_ids(result.lost)).is_equal(["knight_cuirass"])


func test_an_insured_item_a_rival_carried_out_is_gone() -> void:
	# The Phase 11 half of the rule, provable now. Nothing in single player can
	# set this flag, so the single player behaviour above is a consequence of
	# the rule rather than a stand-in for it.
	var carried: CarriedLoadout = _carried()
	var policy: InsurancePolicy = InsurancePolicy.new(
		carried.worn.get_item(ItemSlot.Slot.WEAPON), 15
	)
	policy.looted_by_another = true

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED, [policy])

	assert_array(result.to_stash).is_empty()
	assert_int(result.lost.size()).is_equal(2)


func test_a_policy_is_used_up_whether_or_not_it_pays() -> void:
	var carried: CarriedLoadout = _carried()
	var paid: InsurancePolicy = InsurancePolicy.new(carried.worn.get_item(ItemSlot.Slot.WEAPON), 15)
	var unpaid: InsurancePolicy = InsurancePolicy.new(carried.bag.item_at(Vector2i.ZERO), 15)
	unpaid.looted_by_another = true

	var result: RunSettlement.Result = RunSettlement.settle(
		carried, RunOutcome.Kind.DIED, [paid, unpaid]
	)

	(
		assert_int(result.policies_used.size())
		. override_failure_message("a policy survived the run it was bought for")
		. is_equal(2)
	)


func test_insurance_is_not_consumed_by_a_successful_extraction() -> void:
	var carried: CarriedLoadout = _carried()
	var policy: InsurancePolicy = InsurancePolicy.new(
		carried.worn.get_item(ItemSlot.Slot.WEAPON), 15
	)

	var result: RunSettlement.Result = RunSettlement.settle(
		carried, RunOutcome.Kind.EXTRACTED, [policy]
	)
	assert_array(result.policies_used).is_empty()


# --- The relic ----------------------------------------------------------------


func test_the_relic_protects_gear_and_spends_exactly_one_charge() -> void:
	var carried: CarriedLoadout = _carried()
	var relic: ItemInstance = _relic(5)
	carried.bag.place(relic, Vector2i(4, 0))

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)

	assert_bool(result.protected_by_relic).is_true()
	assert_array(result.lost).is_empty()
	assert_int(result.charges_spent).is_equal(1)
	(
		assert_int(relic.charges_remaining)
		. override_failure_message("the relic spent more or less than one charge")
		. is_equal(4)
	)


func test_a_spent_relic_protects_nothing() -> void:
	var carried: CarriedLoadout = _carried()
	carried.bag.place(_relic(0), Vector2i(4, 0))

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)

	assert_bool(result.protected_by_relic).is_false()
	assert_int(result.charges_spent).is_equal(0)
	(
		assert_int(result.lost.size())
		. override_failure_message("a relic with no charges left still saved the run")
		. is_equal(3)
	)


func test_a_relic_spends_nothing_on_a_successful_run() -> void:
	# Charges are for the runs that went wrong. Burning one on every extraction
	# would make the relic worthless in five easy runs.
	var carried: CarriedLoadout = _carried()
	var relic: ItemInstance = _relic(5)
	carried.bag.place(relic, Vector2i(4, 0))

	RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED)

	assert_int(relic.charges_remaining).is_equal(5)


func test_a_relic_in_the_safe_box_still_works() -> void:
	# It is on the body either way. Banking it for safekeeping must not switch
	# it off.
	var carried: CarriedLoadout = _carried()
	carried.safe_box.place(_relic(2), Vector2i.ZERO)

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)
	assert_bool(result.protected_by_relic).is_true()
	assert_array(result.lost).is_empty()


func test_a_relic_saves_an_insurance_policy_from_being_spent() -> void:
	# The interaction worth getting right. If the relic saved the gear but the
	# policy was consumed anyway, the player paid twice for one death.
	var carried: CarriedLoadout = _carried()
	carried.bag.place(_relic(3), Vector2i(4, 0))
	var policy: InsurancePolicy = InsurancePolicy.new(
		carried.worn.get_item(ItemSlot.Slot.WEAPON), 15
	)

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED, [policy])

	assert_bool(result.protected_by_relic).is_true()
	(
		assert_array(result.policies_used)
		. override_failure_message("the relic saved the gear and the policy was burned anyway")
		. is_empty()
	)


# --- Degradation --------------------------------------------------------------


func test_settling_nothing_is_harmless() -> void:
	var result: RunSettlement.Result = RunSettlement.settle(null, RunOutcome.Kind.DIED)
	assert_array(result.to_stash).is_empty()
	assert_array(result.lost).is_empty()


func test_an_empty_run_extracts_with_nothing() -> void:
	var result: RunSettlement.Result = RunSettlement.settle(
		CarriedLoadout.new(), RunOutcome.Kind.EXTRACTED, []
	)
	assert_array(result.to_stash).is_empty()


func test_cover_survives_a_restart() -> void:
	# The bug this is here for: a policy used to bind to the item by object
	# reference while only the item's *definition* was written to disk. After
	# any restart the reference was null, so no policy matched anything and
	# insurance silently never paid out. It passed every test, because no test
	# saved a policy and loaded it back.
	var carried: CarriedLoadout = _carried()
	var sword: ItemInstance = carried.worn.get_item(ItemSlot.Slot.WEAPON)

	var policy: InsurancePolicy = InsurancePolicy.new(sword, 15)
	var reloaded: InsurancePolicy = InsurancePolicy.from_dictionary(policy.to_dictionary())

	(
		assert_bool(reloaded.covers(sword))
		. override_failure_message("a reloaded policy no longer covers the item it was bought for")
		. is_true()
	)

	var result: RunSettlement.Result = RunSettlement.settle(
		carried, RunOutcome.Kind.DIED, [reloaded]
	)
	assert_array(_ids(result.returned_by_insurance)).is_equal(["iron_sword"])


func test_cover_follows_one_item_rather_than_everything_like_it() -> void:
	# The other half of the same rule. Binding by definition id would have made
	# a reloaded policy cover every sword the player owns.
	var carried: CarriedLoadout = _carried()
	var insured: ItemInstance = carried.worn.get_item(ItemSlot.Slot.WEAPON)
	var identical: ItemInstance = _item(SWORD)

	var reloaded: InsurancePolicy = InsurancePolicy.from_dictionary(
		InsurancePolicy.new(insured, 15).to_dictionary()
	)

	assert_bool(reloaded.covers(insured)).is_true()
	(
		assert_bool(reloaded.covers(identical))
		. override_failure_message("insuring one sword insured another just like it")
		. is_false()
	)


func test_a_policy_covering_nothing_covers_nothing() -> void:
	var empty: InsurancePolicy = InsurancePolicy.new()
	assert_bool(empty.covers(_item(SWORD))).is_false()
	assert_bool(empty.covers(null)).is_false()
