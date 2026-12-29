extends Node
## Holds the state of the current dungeon run.
##
## Registered as the [code]RunState[/code] autoload.
##
## The run seed lives here and is recorded with every run so a floor can be
## regenerated exactly for debugging and for tests. Systems take a derived
## stream from [method rng_for] rather than sharing one generator, which keeps
## loot rolls from shifting dungeon layout.
##
## This is presentation side state. Once the authoritative backend exists the
## server owns run entry, loot and extraction results, and this object only
## mirrors what the server confirmed.

## Emitted when a run begins.
signal run_started(seed_value: int)
## Emitted when a run ends, whether by extraction or death.
signal run_ended(extracted: bool)
## Emitted when the player moves to a new floor.
signal floor_changed(floor_number: int)
## Emitted when a key is picked up.
signal key_gained(key_id: StringName)

enum Phase { IDLE, IN_RUN, ENDED }

var phase: Phase = Phase.IDLE
var run_seed: int = 0
var floor_number: int = 0
var extracted: bool = false

## Identifies this run for settlement. A stash refuses to pay the same id twice,
## so this is what stops a duplicate extraction duplicating items. It includes
## the start time as well as the seed, because replaying the same seed is a
## normal thing to do and must not be mistaken for the same run.
var run_id: String = ""

## What this run is carrying, across every floor of it. The scene borrows this
## rather than owning it; see [CarriedLoadout].
var carried: CarriedLoadout = null

var _rng: DeterministicRng = null
var _keys_held: Dictionary = {}


## Begins a run from a numeric seed.
func start_run(seed_value: int, entry: CarriedLoadout = null) -> void:
	run_seed = seed_value
	floor_number = 1
	extracted = false
	phase = Phase.IN_RUN
	run_id = "%d-%d" % [seed_value, Time.get_ticks_usec()]
	carried = entry if entry != null else CarriedLoadout.new()
	ClassKit.put_on(carried)
	RunProvisions.issue(carried, load(RunProvisions.DRAUGHT) as ItemDefinition)
	_keys_held.clear()
	_rng = DeterministicRng.new(seed_value)
	floor_number = debug_start_floor(OS.get_cmdline_user_args(), OS.is_debug_build())
	Log.info("RunState", "run started with seed %d" % seed_value)
	run_started.emit(seed_value)


## The floor a run starts on: the first, unless this is a debug build started with
## `-- --start-floor=N`, which drops straight to floor N to test a deep biome without
## playing down to it. A release build ignores the argument: where a run starts decides
## what it can find, and that is never the client's to choose for a real run.
static func debug_start_floor(arguments: PackedStringArray, debug_build: bool) -> int:
	if not debug_build:
		return 1
	for argument in arguments:
		if argument.begins_with("--start-floor="):
			var chosen: int = clampi(argument.trim_prefix("--start-floor=").to_int(), 1, 99)
			if chosen > 1:
				Log.warn("RunState", "debug build: starting the run on floor %d" % chosen)
			return chosen
	return 1


## Begins a run from a typed seed phrase. An empty phrase picks a fresh seed.
func start_run_from_text(seed_text: String) -> void:
	start_run(DeterministicRng.seed_from_text(seed_text))


## Returns an independent generator for a named subsystem of this run.
## Returns [code]null[/code] when no run is active.
func rng_for(stream_name: String) -> DeterministicRng:
	if _rng == null:
		Log.warn("RunState", "rng_for('%s') called outside a run" % stream_name)
		return null
	return _rng.derive(stream_name)


## Returns a generator scoped to one floor, so each floor of a run is
## independently reproducible.
func rng_for_floor(stream_name: String) -> DeterministicRng:
	return rng_for("floor:%d:%s" % [floor_number, stream_name])


## Records that the player picked up a dungeon key.
##
## Keys are run scoped: they are lost when the run ends, whether the player
## extracted or died. Nothing about a key survives into the stash.
func grant_key(id: StringName) -> void:
	if id == &"" or _keys_held.has(id):
		return
	_keys_held[id] = true
	Log.info("RunState", "picked up key %s" % id)
	key_gained.emit(id)


## Whether the player is carrying [param id].
func has_key(id: StringName) -> bool:
	return _keys_held.has(id)


## Every key carried, for the run readout.
func get_keys() -> Array:
	return _keys_held.keys()


## Advances to the next floor.
func descend() -> void:
	if phase != Phase.IN_RUN:
		Log.warn("RunState", "descend called outside a run")
		return
	floor_number += 1
	Log.info("RunState", "descended to floor %d" % floor_number)
	floor_changed.emit(floor_number)


## Ends the run. [param did_extract] records whether the player got out alive.
func end_run(did_extract: bool) -> void:
	if phase != Phase.IN_RUN:
		return
	extracted = did_extract
	phase = Phase.ENDED
	Log.info("RunState", "run ended, extracted=%s" % did_extract)
	run_ended.emit(did_extract)


## Clears run state back to idle.
func reset() -> void:
	phase = Phase.IDLE
	run_seed = 0
	floor_number = 0
	extracted = false
	run_id = ""
	carried = null
	_rng = null
	_keys_held.clear()


## Snapshot for save files and bug reports.
func to_dictionary() -> Dictionary:
	return {
		"phase": phase,
		"run_seed": run_seed,
		"floor_number": floor_number,
		"extracted": extracted,
	}
