extends GdUnitTestSuite
## The Phase 6 acceptance test for "extracted loot persists", and the part of
## the roadmap that says a save must survive being interrupted.
##
## The stash is the only state in this game that cannot be regenerated. A floor
## can be rebuilt from its seed and a run can be replayed, but a stash exists
## only in one file, so every failure mode here is permanent if it is wrong.

const SWORD: StringName = &"iron_sword"
const CUIRASS: StringName = &"knight_cuirass"


func before_test() -> void:
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func after_test() -> void:
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _item(id: StringName) -> ItemInstance:
	return ItemInstance.new(Profile.get_catalogue().find_definition(id))


func _extracted(items: Array[ItemInstance], reward: int = 25) -> RunSettlement.Result:
	var result: RunSettlement.Result = RunSettlement.Result.new()
	result.to_stash = items
	result.currency_reward = reward
	return result


# --- Extracted loot persists ---------------------------------------------------


func test_extracted_loot_reaches_the_stash() -> void:
	var gained: Array[ItemInstance] = Profile.settle_run(
		"run-1", _extracted([_item(SWORD), _item(CUIRASS)])
	)

	assert_int(gained.size()).is_equal(2)
	assert_int(Profile.data.stash.get_count()).is_equal(2)
	assert_int(Profile.data.balance).is_equal(25)


func test_extracted_loot_survives_a_reload() -> void:
	# The criterion in full: not "reaches the stash" but "is still there next
	# time", which is the only version a player experiences.
	Profile.settle_run("run-1", _extracted([_item(SWORD)]))

	Profile.reset()
	assert_int(Profile.data.stash.get_count()).is_equal(0)

	assert_int(Profile.load_profile()).is_equal(SaveService.Status.OK)
	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message(
			"extracted loot did not survive a reload, which is the whole point of a stash"
		)
		. is_equal(1)
	)
	assert_int(Profile.data.balance).is_equal(25)


func test_an_items_condition_survives_the_stash() -> void:
	var worn: ItemInstance = _item(SWORD)
	worn.set_condition(0.31)
	Profile.settle_run("run-1", _extracted([worn]))

	Profile.reset()
	Profile.load_profile()

	var back: ItemInstance = Profile.data.stash.get_placements()[0].item
	assert_float(back.condition).is_equal_approx(0.31, 0.0001)


# --- Duplicate extraction cannot duplicate items -------------------------------


func test_settling_the_same_run_twice_does_not_duplicate_anything() -> void:
	# The acceptance criterion, at the only place that can create items from
	# nothing. The gate is already one-shot, but a gate is a scene and this is
	# the ledger.
	Profile.settle_run("run-1", _extracted([_item(SWORD)]))
	assert_int(Profile.data.stash.get_count()).is_equal(1)

	var again: Array[ItemInstance] = Profile.settle_run("run-1", _extracted([_item(SWORD)]))

	assert_array(again).is_empty()
	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message("the same run paid out twice and duplicated an item")
		. is_equal(1)
	)
	(
		assert_int(Profile.data.balance)
		. override_failure_message("the same run paid its reward twice")
		. is_equal(25)
	)


func test_a_settled_run_stays_settled_across_a_reload() -> void:
	# Otherwise reloading is the duplication exploit: settle, quit, reload,
	# settle the same run again.
	Profile.settle_run("run-1", _extracted([_item(SWORD)]))
	Profile.reset()
	Profile.load_profile()

	(
		assert_bool(Profile.data.is_settled("run-1"))
		. override_failure_message("a reload forgot which runs had already paid out")
		. is_true()
	)

	Profile.settle_run("run-1", _extracted([_item(SWORD)]))
	assert_int(Profile.data.stash.get_count()).is_equal(1)


func test_different_runs_both_pay_out() -> void:
	Profile.settle_run("run-1", _extracted([_item(SWORD)]))
	Profile.settle_run("run-2", _extracted([_item(CUIRASS)]))
	assert_int(Profile.data.stash.get_count()).is_equal(2)


func test_a_run_with_no_id_is_refused_rather_than_settled_blindly() -> void:
	assert_array(Profile.data.settle("", _extracted([_item(SWORD)]))).is_empty()
	assert_int(Profile.data.stash.get_count()).is_equal(0)


# --- Recovery from interrupted saves -------------------------------------------


func test_a_missing_profile_is_a_new_player_rather_than_an_error() -> void:
	assert_int(Profile.load_profile()).is_equal(SaveService.Status.OK)
	assert_bool(Profile.was_loaded_from_disk()).is_false()
	assert_int(Profile.data.stash.get_count()).is_equal(0)


func test_an_interrupted_save_leaves_the_previous_profile_intact() -> void:
	# Saves are written to a temporary file and only then swapped in. A process
	# killed mid write leaves the stray temporary file behind, and the real
	# stash must be exactly as it was.
	Profile.settle_run("run-1", _extracted([_item(SWORD)]))

	var partial: FileAccess = FileAccess.open(
		"%s/%s%s" % [SaveService.SAVE_DIR, Profile.SLOT, SaveService.TEMP_EXTENSION],
		FileAccess.WRITE
	)
	partial.store_string('{"profile": {"balance": 99999')
	partial.close()

	Profile.reset()
	assert_int(Profile.load_profile()).is_equal(SaveService.Status.OK)
	(
		assert_int(Profile.data.stash.get_count())
		. override_failure_message(
			"a half written temporary file was read instead of the real save"
		)
		. is_equal(1)
	)
	assert_int(Profile.data.balance).is_equal(25)


func test_a_corrupt_profile_is_reported_and_never_overwritten() -> void:
	# Starting fresh on top of an unreadable stash turns a recoverable problem
	# into a permanent one.
	Profile.settle_run("run-1", _extracted([_item(SWORD)]))

	var corrupt: FileAccess = FileAccess.open(SaveService.slot_path(Profile.SLOT), FileAccess.WRITE)
	corrupt.store_string("this is not json at all")
	corrupt.close()

	Profile.reset()
	assert_int(Profile.load_profile()).is_not_equal(SaveService.Status.OK)
	assert_bool(Profile.was_loaded_from_disk()).is_false()

	var still_there: String = FileAccess.get_file_as_string(SaveService.slot_path(Profile.SLOT))
	(
		assert_str(still_there)
		. override_failure_message(
			"a corrupt profile was overwritten, so the original is gone for good"
		)
		. is_equal("this is not json at all")
	)


func test_a_version_one_save_migrates_without_being_rejected() -> void:
	var legacy: FileAccess = FileAccess.open(SaveService.slot_path(Profile.SLOT), FileAccess.WRITE)
	legacy.store_string('{"save_version": 1, "build": "0.0.1"}')
	legacy.close()

	(
		assert_int(Profile.load_profile())
		. override_failure_message("a save from an older build was refused instead of migrated")
		. is_equal(SaveService.Status.OK)
	)
	assert_int(Profile.data.stash.get_count()).is_equal(0)


func test_a_save_from_a_newer_build_is_refused_rather_than_guessed_at() -> void:
	var future: FileAccess = FileAccess.open(SaveService.slot_path(Profile.SLOT), FileAccess.WRITE)
	future.store_string('{"save_version": 999, "profile": {}}')
	future.close()

	assert_int(Profile.load_profile()).is_equal(SaveService.Status.VERSION_TOO_NEW)


# --- The balance ---------------------------------------------------------------


func test_currency_cannot_be_spent_that_is_not_there() -> void:
	Profile.data.credit(10)
	assert_bool(Profile.data.try_spend(50)).is_false()
	(
		assert_int(Profile.data.balance)
		. override_failure_message("a refused purchase still moved the balance")
		. is_equal(10)
	)

	assert_bool(Profile.data.try_spend(10)).is_true()
	assert_int(Profile.data.balance).is_equal(0)


func test_a_negative_spend_is_refused_rather_than_paying_the_player() -> void:
	Profile.data.credit(10)
	assert_bool(Profile.data.try_spend(-100)).is_false()
	assert_int(Profile.data.balance).is_equal(10)


func test_deeper_runs_pay_more() -> void:
	assert_int(Profile.reward_for_depth(3)).is_greater(Profile.reward_for_depth(1))
