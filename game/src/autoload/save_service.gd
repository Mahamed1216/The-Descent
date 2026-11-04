extends Node
## Versioned, atomic save and load for persistent player data.
##
## Registered as the [code]SaveService[/code] autoload.
##
## Every save carries a [code]save_version[/code]. Loading a file from an older
## supported version runs it through [method _migrate] before returning it, so
## an engine or content update never silently discards a stash. Loading a file
## from a newer version is refused rather than misread.
##
## Writes are atomic: data goes to a temporary file that is flushed and closed
## before replacing the real slot. A crash mid write leaves the previous save
## intact instead of a truncated file. Phase 6 builds run recovery on top of
## this guarantee.
##
## This is local player convenience data only. Once the authoritative backend
## exists it owns stash contents, balances and extraction results. A local file
## is never evidence of ownership or currency.

## Emitted after a slot is written successfully.
signal slot_saved(slot: String)
## Emitted after a slot is read successfully.
signal slot_loaded(slot: String)

enum Status {
	OK,
	NOT_FOUND,
	UNREADABLE,
	CORRUPT,
	VERSION_TOO_NEW,
	VERSION_UNSUPPORTED,
	WRITE_FAILED,
}

const SAVE_DIR: String = "user://saves"

## Where the test runner keeps its saves. Tests write, corrupt and delete saves on
## purpose, and doing that in [constant SAVE_DIR] wiped the stash of whoever had
## been playing the build on the same machine every time the suite ran.
const TEST_SAVE_DIR: String = "user://test_saves"
const SLOT_EXTENSION: String = ".save.json"
const TEMP_EXTENSION: String = ".save.tmp"

## The folder saves are read from and written to: [constant SAVE_DIR], or
## [constant TEST_SAVE_DIR] when this process is the test runner.
var save_dir: String = TEST_SAVE_DIR if is_test_run() else SAVE_DIR


func _ready() -> void:
	_ensure_save_dir()


## Whether this process is the test runner, or one of the tools under
## [code]res://tools/[/code] that capture and measure the game, from the way it was
## started. The capture of the hub resets the profile to show an empty stash, and
## run as the game it did that to the real one.
##
## The game itself played by scripted steps ([code]--steps=[/code], as the instance smoke plays
## it) is a tool too: it told the first lessons to nobody, and wrote them down as told in the
## settings of whoever plays on that machine (decision 0060).
static func is_test_run() -> bool:
	for argument in OS.get_cmdline_args():
		var lowered: String = argument.to_lower()
		if lowered.contains("gdunit") or lowered.begins_with("res://tools/"):
			return true
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--steps="):
			return true
	return false


## Absolute path for a slot name.
func slot_path(slot: String) -> String:
	return "%s/%s%s" % [save_dir, slot, SLOT_EXTENSION]


## Returns [code]true[/code] when the slot exists on disk.
func has_slot(slot: String) -> bool:
	return FileAccess.file_exists(slot_path(slot))


## Returns every existing slot name, sorted.
func list_slots() -> PackedStringArray:
	var slots: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(save_dir)
	if dir == null:
		return slots
	for file_name in dir.get_files():
		if file_name.ends_with(SLOT_EXTENSION):
			slots.append(file_name.trim_suffix(SLOT_EXTENSION))
	slots.sort()
	return slots


## Writes [param payload] to [param slot], stamping the current save version.
## Returns a [enum Status].
func save_slot(slot: String, payload: Dictionary) -> Status:
	_ensure_save_dir()

	var document: Dictionary = payload.duplicate(true)
	document["save_version"] = GameVersion.SAVE_FORMAT_VERSION
	document["build"] = GameVersion.BUILD
	document["saved_at_unix"] = Time.get_unix_time_from_system()

	var temp_path: String = "%s/%s%s" % [save_dir, slot, TEMP_EXTENSION]
	if not _write_text(temp_path, JSON.stringify(document, "\t")):
		return Status.WRITE_FAILED

	# The real slot is only replaced once the temporary file is fully on disk.
	if not _replace_slot(temp_path, slot_path(slot)):
		return Status.WRITE_FAILED

	slot_saved.emit(slot)
	return Status.OK


## Reads [param slot], migrating older formats forward.
## On success [code]result.status[/code] is [constant Status.OK] and
## [code]result.data[/code] holds the migrated payload.
func load_slot(slot: String) -> Dictionary:
	var read_result: Dictionary = _read_document(slot)
	if read_result["status"] != Status.OK:
		return read_result

	var document: Dictionary = read_result["data"]
	var version_status: Status = _check_version(document, slot)
	if version_status != Status.OK:
		return {"status": version_status, "data": {}}

	var migrated: Dictionary = _migrate(document, int(document["save_version"]))
	slot_loaded.emit(slot)
	return {"status": Status.OK, "data": migrated}


## Deletes a slot. Returns [code]true[/code] when the slot no longer exists.
func delete_slot(slot: String) -> bool:
	var dir: DirAccess = DirAccess.open(save_dir)
	if dir == null:
		return not has_slot(slot)
	var path: String = slot_path(slot)
	if not dir.file_exists(path):
		return true
	return dir.remove(path) == OK


## Reads and parses a slot without interpreting its version.
func _read_document(slot: String) -> Dictionary:
	var path: String = slot_path(slot)
	if not FileAccess.file_exists(path):
		return {"status": Status.NOT_FOUND, "data": {}}

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		Log.error("SaveService", "cannot read %s" % path)
		return {"status": Status.UNREADABLE, "data": {}}
	var text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		Log.error("SaveService", "slot %s is not a JSON object" % slot)
		return {"status": Status.CORRUPT, "data": {}}

	return {"status": Status.OK, "data": parsed}


## Decides whether this build may read [param document].
func _check_version(document: Dictionary, slot: String) -> Status:
	if not document.has("save_version"):
		Log.error("SaveService", "slot %s has no save_version" % slot)
		return Status.CORRUPT

	var version: int = int(document["save_version"])
	if version > GameVersion.SAVE_FORMAT_VERSION:
		Log.error("SaveService", "slot %s was written by a newer build (v%d)" % [slot, version])
		return Status.VERSION_TOO_NEW
	if version < GameVersion.MIN_SUPPORTED_SAVE_VERSION:
		Log.error("SaveService", "slot %s is too old to migrate (v%d)" % [slot, version])
		return Status.VERSION_UNSUPPORTED

	return Status.OK


## Upgrades [param document] from [param from_version] to the current format.
## Each future version adds one step here and never rewrites earlier steps.
func _migrate(document: Dictionary, from_version: int) -> Dictionary:
	var working: Dictionary = document.duplicate(true)
	var version: int = from_version

	# v1 predates the profile entirely. It is given an empty one rather than
	# being refused: the file is readable, it simply has nothing in it yet.
	if version == 1:
		if not working.has("profile"):
			working["profile"] = {}
		version = 2

	# v2 has a balance and no history behind it. The balance is real, so it
	# becomes the opening balance rather than being zeroed or explained away with
	# invented entries; the ledger then audits from the first real transaction.
	if version == 2:
		var profile: Dictionary = working.get("profile", {})
		profile["opening_balance"] = maxi(0, int(profile.get("balance", 0)))
		profile["ledger"] = []
		working["profile"] = profile
		version = 3

	# v3 items have no id, and no rewriting of this document could invent one
	# that means anything: identity is minted as each item loads, in
	# `ItemInstance.from_dictionary`. The step is here so the version moves and
	# the reason is written down, not because there is anything to rewrite.
	if version == 3:
		version = 4

	# v4 items have no re-roll count, and zero is the only number that can
	# honestly be assumed about an item from before re-rolls existed. Applied as
	# each item loads, like the id above, rather than rewritten here.
	if version == 4:
		version = 5

	# v5 has no gold and no issued items. There was no gold to earn and nothing was
	# issued, so zero and false are what a v5 file honestly holds; both are applied
	# as the profile and its items load. Written here so a v5 save that has any gold
	# at all is the thing that looks wrong, not the other way round.
	if version == 5:
		var profile_v5: Dictionary = working.get("profile", {})
		profile_v5["gold"] = 0
		working["profile"] = profile_v5
		version = 6

	# v6 has no character. Nobody had chosen a class, so none is invented: the profile is left
	# without one, its stash untouched, and the camp asks for a character at the next visit. No
	# item was anyone's kit, which is what an absent mark already says as each item loads.
	if version == 6:
		var profile_v6: Dictionary = working.get("profile", {})
		profile_v6["character"] = {}
		profile_v6["fallen"] = []
		working["profile"] = profile_v6
		version = 7

	# v7 has no saved looks, and no character's look: nobody had chosen colours, so none are
	# invented. An empty book, and a character worn in its body's own colours, are what it holds.
	if version == 7:
		var profile_v7: Dictionary = working.get("profile", {})
		profile_v7["looks"] = []
		working["profile"] = profile_v7
		version = 8

	working["save_version"] = GameVersion.SAVE_FORMAT_VERSION
	if version != GameVersion.SAVE_FORMAT_VERSION:
		Log.warn("SaveService", "migration left version %d" % version)
	return working


## Writes [param text] to [param path]. Returns [code]true[/code] on success.
func _write_text(path: String, text: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		Log.error("SaveService", "cannot open %s for writing" % path)
		return false
	file.store_string(text)
	file.close()
	return true


## Moves a completed temporary file over the real slot.
func _replace_slot(temp_path: String, target_path: String) -> bool:
	var dir: DirAccess = DirAccess.open(save_dir)
	if dir == null:
		Log.error("SaveService", "cannot open %s" % save_dir)
		return false

	if dir.file_exists(target_path) and dir.remove(target_path) != OK:
		Log.error("SaveService", "cannot replace %s" % target_path)
		return false

	if dir.rename(temp_path, target_path) != OK:
		Log.error("SaveService", "cannot rename %s" % temp_path)
		return false

	return true


func _ensure_save_dir() -> void:
	if DirAccess.dir_exists_absolute(save_dir):
		return
	if DirAccess.make_dir_recursive_absolute(save_dir) != OK:
		Log.error("SaveService", "cannot create %s" % save_dir)
