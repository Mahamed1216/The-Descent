extends Node
## The game played against the authoritative server: signing in, and every call that decides
## what a player owns. Registered as the [code]Online[/code] autoload.
##
## Off unless a server is configured ([member GameApi.enabled]), so the game and the whole test
## suite run with no network, as `CLAUDE.md` requires. Signed in, the server is the truth about
## the stash, gold and every run: it decides what each container holds and what comes home,
## and this machine only shows it. See decision 0036.
##
## [b]What this keeps.[/b] A refresh token, in the user folder, which buys a new session on the
## next launch and nothing else. No key, no seed phrase, no secret of any kind.

## Emitted once signed in.
signal signed_in

## Where the refresh token is kept between launches.
const SESSION_PATH: String = "user://session.cfg"

## Where a test or a tool keeps its own, so that neither ever signs the player's game in as
## somebody else: a wallet sign-in in a smoke test would otherwise replace the player's session.
const TEST_SESSION_PATH: String = "user://test_saves/session.cfg"

## The biome every run starts in, as the server names it.
const FIRST_BIOME: String = "forgotten_catacombs"

## The run the server has open, while one is.
var run_id: String = ""

var _floor_depth: int = 0
var _signing_in: bool = false
## Titles of the contracts the last extraction finished, until the hub has said so.
var _finished_contracts: PackedStringArray = PackedStringArray()


func _ready() -> void:
	# Deferred, so GameApi has read its address first.
	if GameApi.enabled:
		ensure_signed_in.call_deferred()


## Signs in unless already signed in or signing in, and waits until it is settled either way.
## Whether the server is deciding.
func ensure_signed_in() -> bool:
	if is_online() or not GameApi.enabled:
		return is_online()
	if _signing_in:
		await signed_in
		return is_online()
	_signing_in = true
	var worked: bool = await sign_in()
	_signing_in = false
	if not worked:
		signed_in.emit()
	return worked


## Whether the server is deciding rather than this machine.
func is_online() -> bool:
	return GameApi.is_signed_in()


## Signs in, with the kept refresh token or as a new device, and hands spending to the server.
## Whether it worked; offline, nothing is tried.
func sign_in() -> bool:
	if not GameApi.enabled:
		return false
	var kept: String = _kept_refresh_token()
	var answer: GameApi.Response = null
	if not kept.is_empty():
		answer = await _refresh(kept)
		# Nothing arrived, so nothing was refused: registering now would strand everything
		# the kept account owns behind a new one. Stay offline and try again later.
		if answer.was_unreachable():
			Log.warn("Online", "the vault did not answer; the kept session waits")
			return false
	if answer == null or not answer.is_ok():
		answer = await GameApi.post("/v1/auth/device", {"user_agent": "The Descent (Godot)"})
	if not answer.is_ok():
		Log.warn("Online", "could not sign in (%d)" % answer.status)
		return false
	adopt_session(answer.body)
	return true


## Takes the session in [param answer] as this game's: keeps its refresh token for the next
## launch, signs in with its access token, and hands spending to the server. Used by a device
## signing in, and by a wallet sign-in once its player has confirmed the wallet (decision 0047).
func adopt_session(answer: Dictionary) -> void:
	_keep_refresh_token(str(answer.get("refresh_token", "")))
	GameApi.set_session(str(answer.get("access_token", "")), str(answer.get("account_id", "")))
	Economy.use(RemoteEconomyProvider.new(GameApi))
	Log.info("Online", "signed in as %s" % GameApi.account_id)
	signed_in.emit()


# --- The stash and gold ---------------------------------------------------------------------


## Replaces [param profile]'s stash and gold with the server's. Whether it was reached.
func pull_stash(profile: PlayerProfile) -> bool:
	var stash: GameApi.Response = await GameApi.get_json("/v1/stash")
	var gold: GameApi.Response = await GameApi.get_json("/v1/gold")
	if not stash.is_ok() or not gold.is_ok():
		return false
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	profile.stash.clear()
	for row: Variant in stash.body.get("items", []):
		var data: Dictionary = row as Dictionary
		var item: ItemInstance = item_from_server(data, catalogue)
		if item == null:
			continue
		var origin: Vector2i = Vector2i(int(data.get("x", 0)), int(data.get("y", 0)))
		if profile.stash.place(item, origin, bool(data.get("rotated", false))) < 0:
			profile.stash.place_auto(item)
	profile.gold = maxi(0, int(gold.body.get("gold", 0)))
	# The organ fitted to the player is in their body rather than the stash, and the server is
	# what knows it, so a new install of the game does too; decision 0044.
	var organ: Variant = stash.body.get("installed_organ", null)
	profile.installed_organ = (
		item_from_server(organ as Dictionary, catalogue) if organ is Dictionary else null
	)
	# The reagents at home, counted beside the stash; decision 0039.
	profile.satchel.replace(stash.body.get("reagents", {}) as Dictionary)
	profile.changed.emit()
	return true


## Tells the server where everything in [param stash] now lies.
func push_stash(stash: InventoryGrid) -> bool:
	var placements: Array = []
	for placement in stash.get_placements():
		if placement.item == null or placement.item.issued:
			continue
		(
			placements
			. append(
				{
					"itemId": placement.item.item_id,
					"x": placement.origin.x,
					"y": placement.origin.y,
					"rotated": placement.rotated,
				}
			)
		)
	var answer: GameApi.Response = await GameApi.put(
		"/v1/stash/placements", {"placements": placements}
	)
	return answer.is_ok()


# --- A run ------------------------------------------------------------------------------------


## Opens a run carrying [param carry] out of the stash. The layout seed the floors are built
## from, or -1 when the server refused.
func start_run(carry: Array[ItemInstance]) -> int:
	var ids: Array = []
	for item in carry:
		if item != null and not item.issued and not item.item_id.is_empty():
			ids.append(item.item_id)
	var answer: GameApi.Response = await GameApi.post(
		"/v1/runs", {"biome": FIRST_BIOME, "carry": ids}
	)
	if answer.status == 409 and answer.error_code() == "run_already_open":
		# One left open by a crash or a closed window: given up, then started again.
		var open: Dictionary = answer.body.get("run", {}) as Dictionary
		if not open.is_empty():
			await GameApi.post("/v1/runs/%s/abandon" % str(open.get("id", "")))
			answer = await GameApi.post("/v1/runs", {"biome": FIRST_BIOME, "carry": ids})
	if not answer.is_ok():
		Log.warn("Online", "the run was refused: %s" % answer.error_code())
		return -1
	var run: Dictionary = answer.body.get("run", {}) as Dictionary
	run_id = str(run.get("id", ""))
	_floor_depth = 0
	return str(run.get("layoutSeed", "0")).to_int()


## Puts [param items] in the safe box, by the server's ids.
func set_safe_box(items: Array[ItemInstance]) -> bool:
	var ids: Array = []
	for item in items:
		if item != null and not item.issued:
			ids.append(item.item_id)
	var answer: GameApi.Response = await GameApi.put(
		"/v1/runs/%s/safe-box" % run_id, {"items": ids}
	)
	return answer.is_ok()


## Says what is on the floor at [param depth]: each source as {kind, table | creature}.
func declare_floor(depth: int, sources: Array) -> bool:
	var path: String = "/v1/runs/%s/floor" % run_id
	var answer: GameApi.Response = await GameApi.post(path, {"sources": sources})
	# Declaring is kept once on the server, so asking again after silence is safe.
	if answer.was_unreachable():
		answer = await GameApi.post(path, {"sources": sources})
	if answer.is_ok():
		_floor_depth = depth
	else:
		Log.warn("Online", "the floor was refused: %s" % str(answer.body.get("reason", "")))
	return answer.is_ok()


## Whether the floor at [param depth] has been declared.
func is_floor_declared(depth: int) -> bool:
	return _floor_depth == depth


## Opens source [param index] of the floor: what it held, made by the server.
## {"ok": bool, "items": Array[ItemInstance], "gold": int}.
func claim(index: int) -> Dictionary:
	var answer: GameApi.Response = await GameApi.post(
		"/v1/runs/%s/claims" % run_id, {"index": index}
	)
	var items: Array[ItemInstance] = []
	if not answer.is_ok():
		return {"ok": false, "items": items, "gold": 0}
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	for row: Variant in answer.body.get("items", []):
		var item: ItemInstance = item_from_server(row as Dictionary, catalogue)
		if item != null:
			item.provenance.found_on_depth = RunState.floor_number
			items.append(item)
	# Reagents are counted on the server, not minted as items: shown here as one on the floor
	# for each, so picking them up looks like picking up anything else. Decision 0039.
	var reagents: Dictionary = answer.body.get("reagents", {}) as Dictionary
	for id: Variant in reagents.keys():
		var reagent: ItemDefinition = catalogue.find_definition(StringName(str(id)))
		if reagent == null:
			continue
		for unit in clampi(int(reagents[id]), 0, 9):
			items.append(
				ItemFactory.roll(reagent, 0, RunState.floor_number, [], null, _unit_rng(unit))
			)
	return {"ok": true, "items": items, "gold": int(answer.body.get("gold", 0))}


static func _unit_rng(unit: int) -> DeterministicRng:
	return DeterministicRng.new(unit + 1)


## Tells the server [param item] was used up, so it cannot come home.
func use_item(item: ItemInstance) -> void:
	if item == null or item.issued or item.item_id.is_empty() or run_id.is_empty():
		return
	await GameApi.post("/v1/runs/%s/use" % run_id, {"itemId": item.item_id})


## Goes a floor deeper.
func descend() -> bool:
	var answer: GameApi.Response = await GameApi.post("/v1/runs/%s/descend" % run_id)
	return answer.is_ok()


## Ends the run as [param outcome] (a [enum RunOutcome.Kind]). The server's settlement, or an
## empty dictionary when it could not be reached.
func settle(outcome: int) -> Dictionary:
	if run_id.is_empty():
		return {}
	var path: String = (
		"extract"
		if outcome == RunOutcome.Kind.EXTRACTED
		else "die" if outcome == RunOutcome.Kind.DIED else "abandon"
	)
	var answer: GameApi.Response = await GameApi.post("/v1/runs/%s/%s" % [run_id, path])
	run_id = ""
	_floor_depth = 0
	if not answer.is_ok():
		return {}
	var settlement: Dictionary = answer.body.get("settlement", {}) as Dictionary
	for moved: Variant in settlement.get("contracts", []):
		var row: Dictionary = moved as Dictionary
		if row != null and bool(row.get("completed", false)):
			_finished_contracts.append(str(row.get("title", "")))
	return answer.body


# --- Contracts ---------------------------------------------------------------------------------


## Asks the server for a seat in an instance, among others (decision 0054). Where to join and the
## ticket, as {"host", "port", "ticket"}; or {"error"} saying why not: needs_name, not_entitled,
## unavailable, unreachable or offline.
func play() -> Dictionary:
	if not is_online():
		return {"error": "offline"}
	var answer: GameApi.Response = await GameApi.post("/v1/play", {})
	if answer.status == 200:
		return {
			"host": str(answer.body.get("host", "")),
			"port": int(answer.body.get("port", 0)),
			"ticket": str(answer.body.get("ticket", "")),
		}
	if answer.status == 0:
		return {"error": "unreachable"}
	return {"error": str(answer.body.get("error", "unavailable"))}


## The contracts the last extraction finished, handed over once.
func take_finished_contracts() -> PackedStringArray:
	var finished: PackedStringArray = _finished_contracts
	_finished_contracts = PackedStringArray()
	return finished


# --- Items --------------------------------------------------------------------------------------


## An item as the server describes it, made into the game's own; null for an unknown base.
static func item_from_server(row: Dictionary, catalogue: ItemCatalogue) -> ItemInstance:
	return (
		ItemInstance
		. from_dictionary(
			{
				"item_id": str(row.get("id", "")),
				"definition": str(row.get("definition", "")),
				"rarity": int(row.get("rarity", ItemRarity.Tier.COMMON)),
				"quality": float(row.get("quality", 0.5)),
				"condition": float(row.get("condition", 1.0)),
				"affixes": row.get("affixes", []),
				"charges_remaining": int(row.get("charges", -1)),
				"reroll_count": int(row.get("rerolls", 0)),
				"serial": int(row.get("serial", 0)),
				"bound": bool(row.get("bound", false)),
				"dye": str(row.get("dye", "")),
				"provenance": {"crafted_from": str(row.get("craftedFrom", ""))},
			},
			catalogue
		)
	)


## Trades the kept refresh token for a session, asking twice if the first never arrived.
func _refresh(kept: String) -> GameApi.Response:
	var answer: GameApi.Response = await GameApi.post("/v1/auth/refresh", {"refresh_token": kept})
	if answer.was_unreachable():
		answer = await GameApi.post("/v1/auth/refresh", {"refresh_token": kept})
	return answer


func _kept_refresh_token() -> String:
	var config: ConfigFile = ConfigFile.new()
	if config.load(_session_path()) != OK:
		return ""
	return str(config.get_value("session", "refresh_token", ""))


func _keep_refresh_token(token: String) -> void:
	if token.is_empty():
		return
	var config: ConfigFile = ConfigFile.new()
	config.set_value("session", "refresh_token", token)
	DirAccess.make_dir_recursive_absolute(_session_path().get_base_dir())
	config.save(_session_path())


static func _session_path() -> String:
	return TEST_SESSION_PATH if SaveService.is_test_run() else SESSION_PATH
