extends Node
## Everything that survives a run, loaded once and saved deliberately.
##
## Registered as the [code]Profile[/code] autoload. Wraps a [PlayerProfile] and
## owns exactly two things the domain object cannot: when it is read from disk,
## and when it is written back.
##
## Saving is explicit rather than continuous. A stash written on every change
## would rewrite the only irreplaceable file in the game dozens of times a
## minute, and each write is a chance to be interrupted. It is written at the
## moments that matter: after a run is settled, and when leaving the hub.
##
## Once the authoritative backend exists this mirrors what the server confirmed.
## The client never decides a balance, and this file becomes a cache rather than
## the truth.

## Emitted after the profile is loaded from disk, so screens can draw it.
signal loaded
## Emitted whenever the stash or balance changes.
signal changed

const SLOT: String = "player"
const CATALOGUE_PATH: String = "res://src/resources/items/catalogue.tres"

## What extracting pays, before any per floor scaling. A placeholder economy
## number: the real curve needs simulation and owner approval, per the token
## requirements, and none of it touches a real token.
const EXTRACTION_REWARD: int = 25

## Paid per floor descended, so going deeper is worth the risk.
const REWARD_PER_DEPTH: int = 15

var data: PlayerProfile = PlayerProfile.new()

var _catalogue: ItemCatalogue = null
var _loaded_from_disk: bool = false


func _ready() -> void:
	_catalogue = load(CATALOGUE_PATH)
	data.changed.connect(func() -> void: changed.emit())
	load_profile()


## The item catalogue every save is rebuilt against.
func get_catalogue() -> ItemCatalogue:
	return _catalogue


## Whether a profile was actually read from disk, as opposed to started fresh.
func was_loaded_from_disk() -> bool:
	return _loaded_from_disk


## Reads the profile. A missing file is a new player, not an error.
##
## A file that exists but cannot be read is left exactly where it is. Starting
## fresh over the top of a stash somebody spent a week filling would turn a
## recoverable problem into a permanent one.
func load_profile() -> SaveService.Status:
	_loaded_from_disk = false
	if not SaveService.has_slot(SLOT):
		Log.info("Profile", "no saved profile, starting a new one")
		loaded.emit()
		return SaveService.Status.OK

	var result: Dictionary = SaveService.load_slot(SLOT)
	var status: SaveService.Status = result["status"]
	if status != SaveService.Status.OK:
		Log.error("Profile", "profile not loaded, leaving the file untouched")
		loaded.emit()
		return status

	data.from_dictionary(result["data"].get("profile", {}), _catalogue)
	_loaded_from_disk = true
	_audit_loaded_balance()
	Log.info(
		"Profile", "loaded %d stashed items, balance %d" % [data.stash.get_count(), data.balance]
	)
	loaded.emit()
	return SaveService.Status.OK


## Checks that the balance just read still matches the history behind it.
##
## Phase 8 built this check and then never called it from anywhere but a test,
## which is the same as not having it: the one moment worth asking whether a
## balance is explained by its ledger is the moment it arrives from a file
## somebody could have edited.
##
## Reported rather than corrected. Refusing to load would lock a player out of
## a stash over a number, and silently rewriting the balance would destroy the
## evidence of whatever caused the drift. Phase 9 moves the answer to the
## server, where a mismatch is the server's number against the client's and the
## server simply wins.
func _audit_loaded_balance() -> void:
	if data.ledger.audit(data.balance, data.opening_balance):
		return
	Log.warn(
		"Profile",
		(
			"balance %d is not explained by its ledger (%d entries imply %d)"
			% [data.balance, data.ledger.size(), data.ledger.running_total(data.opening_balance)]
		)
	)


## Writes the profile. Atomic, through [SaveService].
func save_profile() -> SaveService.Status:
	var status: SaveService.Status = SaveService.save_slot(SLOT, {"profile": data.to_dictionary()})
	if status != SaveService.Status.OK:
		Log.error("Profile", "profile save failed with status %d" % status)
	return status


## Settles a finished run and writes the result to disk.
##
## The save happens here rather than being left to the caller, because the one
## moment a stash must not be lost is immediately after a run paid into it.
func settle_run(run_id: String, result: RunSettlement.Result) -> Array[ItemInstance]:
	var gained: Array[ItemInstance] = data.settle(run_id, result)
	save_profile()
	return gained


## What extracting from [param depth] pays.
func reward_for_depth(depth: int) -> int:
	return EXTRACTION_REWARD + REWARD_PER_DEPTH * maxi(0, depth - 1)


## Clears the profile and the file behind it. For tests and for a fresh start.
func reset() -> void:
	data = PlayerProfile.new()
	data.changed.connect(func() -> void: changed.emit())
	_loaded_from_disk = false
	changed.emit()
