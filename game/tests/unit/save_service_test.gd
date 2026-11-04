extends GdUnitTestSuite
## Guards save integrity: round trips, version stamping, refusal of unreadable
## or future files, and the atomic replace that protects an existing save.

const SLOT: String = "__test_slot"
const OTHER_SLOT: String = "__test_slot_other"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"


func before_test() -> void:
	SaveService.delete_slot(SLOT)
	SaveService.delete_slot(OTHER_SLOT)


func after_test() -> void:
	SaveService.delete_slot(SLOT)
	SaveService.delete_slot(OTHER_SLOT)


func test_round_trip_preserves_payload() -> void:
	var payload: Dictionary = {
		"stash": {"gold": 120, "items": ["rusted_sword", "torch"]},
		"last_seed": 987654,
	}
	assert_int(SaveService.save_slot(SLOT, payload)).is_equal(SaveService.Status.OK)

	var result: Dictionary = SaveService.load_slot(SLOT)
	assert_int(result["status"]).is_equal(SaveService.Status.OK)

	var data: Dictionary = result["data"]
	assert_int(int(data["last_seed"])).is_equal(987654)
	var stash: Dictionary = data["stash"]
	assert_int(int(stash["gold"])).is_equal(120)
	assert_array(stash["items"]).contains(["rusted_sword", "torch"])


func test_save_stamps_version_metadata() -> void:
	SaveService.save_slot(SLOT, {"a": 1})
	var data: Dictionary = SaveService.load_slot(SLOT)["data"]
	assert_int(int(data["save_version"])).is_equal(GameVersion.SAVE_FORMAT_VERSION)
	assert_str(str(data["build"])).is_equal(GameVersion.BUILD)
	assert_bool(data.has("saved_at_unix")).is_true()


func test_saving_does_not_mutate_the_caller_payload() -> void:
	var payload: Dictionary = {"a": 1}
	SaveService.save_slot(SLOT, payload)
	assert_bool(payload.has("save_version")).is_false()
	assert_int(payload.size()).is_equal(1)


func test_missing_slot_reports_not_found() -> void:
	var result: Dictionary = SaveService.load_slot("__definitely_missing")
	assert_int(result["status"]).is_equal(SaveService.Status.NOT_FOUND)


func test_has_slot_and_delete_slot() -> void:
	assert_bool(SaveService.has_slot(SLOT)).is_false()
	SaveService.save_slot(SLOT, {"a": 1})
	assert_bool(SaveService.has_slot(SLOT)).is_true()
	assert_bool(SaveService.delete_slot(SLOT)).is_true()
	assert_bool(SaveService.has_slot(SLOT)).is_false()
	# Deleting a slot that is already gone is not an error.
	assert_bool(SaveService.delete_slot(SLOT)).is_true()


func test_list_slots_reports_saved_slots() -> void:
	SaveService.save_slot(SLOT, {"a": 1})
	SaveService.save_slot(OTHER_SLOT, {"a": 2})
	var slots: PackedStringArray = SaveService.list_slots()
	assert_bool(slots.has(SLOT)).is_true()
	assert_bool(slots.has(OTHER_SLOT)).is_true()


func test_corrupt_file_is_rejected_not_guessed() -> void:
	var file: FileAccess = FileAccess.open(SaveService.slot_path(SLOT), FileAccess.WRITE)
	file.store_string("this is not json {{{")
	file.close()

	var result: Dictionary = SaveService.load_slot(SLOT)
	assert_int(result["status"]).is_equal(SaveService.Status.CORRUPT)
	assert_dict(result["data"]).is_empty()


func test_file_without_version_is_rejected() -> void:
	var file: FileAccess = FileAccess.open(SaveService.slot_path(SLOT), FileAccess.WRITE)
	file.store_string(JSON.stringify({"stash": {}}))
	file.close()

	assert_int(SaveService.load_slot(SLOT)["status"]).is_equal(SaveService.Status.CORRUPT)


func test_future_version_is_refused_rather_than_misread() -> void:
	var file: FileAccess = FileAccess.open(SaveService.slot_path(SLOT), FileAccess.WRITE)
	file.store_string(
		JSON.stringify({"save_version": GameVersion.SAVE_FORMAT_VERSION + 5, "stash": {}})
	)
	file.close()

	var result: Dictionary = SaveService.load_slot(SLOT)
	assert_int(result["status"]).is_equal(SaveService.Status.VERSION_TOO_NEW)
	assert_dict(result["data"]).is_empty()


func test_overwrite_replaces_content_and_leaves_no_temp_file() -> void:
	SaveService.save_slot(SLOT, {"generation": 1})
	SaveService.save_slot(SLOT, {"generation": 2})

	var data: Dictionary = SaveService.load_slot(SLOT)["data"]
	assert_int(int(data["generation"])).is_equal(2)

	var temp_path: String = "%s/%s%s" % [SaveService.save_dir, SLOT, SaveService.TEMP_EXTENSION]
	assert_bool(FileAccess.file_exists(temp_path)).is_false()


func test_loaded_document_always_carries_current_version() -> void:
	SaveService.save_slot(SLOT, {"a": 1})
	var data: Dictionary = SaveService.load_slot(SLOT)["data"]
	assert_int(int(data["save_version"])).is_equal(GameVersion.SAVE_FORMAT_VERSION)


func test_a_v2_save_keeps_its_balance_and_gains_a_ledger_to_match() -> void:
	# A file written before there was a ledger has a real balance and no history
	# behind it. Zeroing the balance would rob the player; inventing entries to
	# explain it would put fiction in an audit trail. It becomes the opening
	# balance instead, and the ledger audits from the first real transaction.
	var path: String = SaveService.slot_path(SLOT)
	DirAccess.make_dir_recursive_absolute(SaveService.save_dir)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(
		JSON.stringify({"save_version": 2, "profile": {"balance": 1240, "stash": {}}})
	)
	file.close()

	var loaded: Dictionary = SaveService.load_slot(SLOT)
	assert_int(int(loaded["status"])).is_equal(SaveService.Status.OK)

	var profile_data: Dictionary = loaded["data"]["profile"]
	assert_int(int(profile_data["balance"])).is_equal(1240)
	assert_int(int(profile_data["opening_balance"])).is_equal(1240)
	assert_array(profile_data["ledger"]).is_empty()

	var profile: PlayerProfile = PlayerProfile.new()
	profile.from_dictionary(profile_data, Profile.get_catalogue())
	var economy: LocalEconomyProvider = LocalEconomyProvider.new(profile)
	(
		assert_bool(economy.is_consistent())
		. override_failure_message("a migrated save does not audit")
		. is_true()
	)

	# And it keeps auditing once real transactions start arriving.
	await economy.spend(40, &"repair", "mend:1").settled()
	assert_int(economy.get_balance()).is_equal(1200)
	assert_bool(economy.is_consistent()).is_true()


func test_a_v5_save_migrates_to_no_gold_and_nothing_issued() -> void:
	# There was no gold to earn before v6 and nothing was ever issued, so zero and
	# false are what a v5 file honestly holds, not a guess.
	var path: String = SaveService.slot_path(SLOT)
	DirAccess.make_dir_recursive_absolute(SaveService.save_dir)
	var sword: ItemInstance = ItemInstance.new(load(SWORD))
	var stashed: Dictionary = sword.to_dictionary()
	stashed.erase("issued")
	var stash: InventoryGrid = InventoryGrid.new(
		PlayerProfile.STASH_WIDTH, PlayerProfile.STASH_HEIGHT
	)
	stash.place_auto(ItemInstance.from_dictionary(stashed, Profile.get_catalogue()))
	var v5: Dictionary = {
		"save_version": 5, "profile": {"balance": 300, "stash": stash.to_dictionary()}
	}
	# Rewritten without the fields v6 added, as a v5 build would have written it.
	for entry: Variant in v5["profile"]["stash"].get("items", []):
		(entry as Dictionary).get("item", {}).erase("issued")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(v5))
	file.close()

	var loaded: Dictionary = SaveService.load_slot(SLOT)
	assert_int(int(loaded["status"])).is_equal(SaveService.Status.OK)
	var profile_data: Dictionary = loaded["data"]["profile"]
	assert_int(int(profile_data["gold"])).is_equal(0)

	var profile: PlayerProfile = PlayerProfile.new()
	profile.from_dictionary(profile_data, Profile.get_catalogue())
	assert_int(profile.gold).is_equal(0)
	assert_int(profile.balance).is_equal(300)
	assert_int(profile.stash.get_count()).is_equal(1)
	for item in profile.stash.get_placements():
		assert_bool(item.item.issued).is_false()


func test_a_v6_save_migrates_to_no_character_and_no_kit() -> void:
	# Nobody had chosen a class before v7, so none is invented: the camp asks for a character, and
	# nothing in the stash was anybody's kit. Decision 0069.
	var path: String = SaveService.slot_path(SLOT)
	DirAccess.make_dir_recursive_absolute(SaveService.save_dir)
	var stash: InventoryGrid = InventoryGrid.new(
		PlayerProfile.STASH_WIDTH, PlayerProfile.STASH_HEIGHT
	)
	stash.place_auto(ItemInstance.new(load(SWORD)))
	var v6: Dictionary = {
		"save_version": 6, "profile": {"balance": 0, "gold": 40, "stash": stash.to_dictionary()}
	}
	for entry: Variant in v6["profile"]["stash"].get("items", []):
		(entry as Dictionary).get("item", {}).erase("kit_of")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(v6))
	file.close()

	var loaded: Dictionary = SaveService.load_slot(SLOT)
	assert_int(int(loaded["status"])).is_equal(SaveService.Status.OK)
	var profile_data: Dictionary = loaded["data"]["profile"]
	var profile: PlayerProfile = PlayerProfile.new()
	profile.from_dictionary(profile_data, Profile.get_catalogue())
	assert_bool(profile.has_character()).is_false()
	assert_array(profile.fallen).is_empty()
	assert_int(profile.gold).is_equal(40)
	assert_int(profile.stash.get_count()).is_equal(1)
	for placement in profile.stash.get_placements():
		assert_bool(placement.item.is_kit()).is_false()


func test_a_v7_save_migrates_to_no_saved_looks_and_its_character_in_its_own_colours() -> void:
	# Nobody had chosen colours before v8, so none are invented: the living character is drawn in
	# its body's own, and no looks are kept yet. Decision 0072.
	var path: String = SaveService.slot_path(SLOT)
	DirAccess.make_dir_recursive_absolute(SaveService.save_dir)
	var v7: Dictionary = {
		"save_version": 7,
		"profile":
		{
			"balance": 0,
			"gold": 12,
			"character": {"character_id": "c-7", "class_id": "knight", "made_at": 5, "look": {}},
			"fallen": [],
		},
	}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(v7))
	file.close()

	var loaded: Dictionary = SaveService.load_slot(SLOT)
	assert_int(int(loaded["status"])).is_equal(SaveService.Status.OK)
	var profile_data: Dictionary = loaded["data"]["profile"]
	assert_array(profile_data["looks"]).is_empty()
	var profile: PlayerProfile = PlayerProfile.new()
	profile.from_dictionary(profile_data, Profile.get_catalogue())
	assert_bool(profile.has_character()).is_true()
	assert_bool(profile.character.get_look().is_own()).is_true()
	assert_int(profile.looks.size()).is_equal(0)


func test_gold_survives_a_save_round_trip() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit_gold(345)
	var restored: PlayerProfile = PlayerProfile.new()
	restored.from_dictionary(profile.to_dictionary(), Profile.get_catalogue())
	assert_int(restored.gold).is_equal(345)


func test_the_test_runner_never_touches_a_players_saves() -> void:
	# The suite writes, corrupts and deletes saves on purpose. Doing it in the real
	# folder wiped the stash of whoever played the build on the same machine.
	assert_bool(SaveService.is_test_run()).is_true()
	assert_str(SaveService.save_dir).is_equal(SaveService.TEST_SAVE_DIR)
	assert_str(SaveService.save_dir).is_not_equal(SaveService.SAVE_DIR)
	(
		assert_bool(SaveService.slot_path(Profile.SLOT).begins_with(SaveService.TEST_SAVE_DIR))
		. is_true()
	)
