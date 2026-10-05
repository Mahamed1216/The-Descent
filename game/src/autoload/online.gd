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

## The biome every run starts in, as the server names it.
const FIRST_BIOME: String = "forgotten_catacombs"

## What the server says an attempt at the crucible came to.
const CRAFT_RESULTS: Dictionary = {
	"crafted": Crafting.Result.CRAFTED,
	"method_failed": Crafting.Result.METHOD_FAILED,
	"wrong_measure": Crafting.Result.WRONG_MEASURE,
	"nothing_stirs": Crafting.Result.NOTHING_STIRS,
}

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
	_keep_refresh_token(str(answer.body.get("refresh_token", "")))
	GameApi.set_session(
		str(answer.body.get("access_token", "")), str(answer.body.get("account_id", ""))
	)
	Economy.use(RemoteEconomyProvider.new(GameApi))
	Log.info("Online", "signed in as %s" % GameApi.account_id)
	signed_in.emit()
	return true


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


## Buys one of the quartermaster's offers into the stash. The new item, or null when refused.
func buy(definition: StringName) -> GameApi.Response:
	return await GameApi.post(
		"/v1/store/buy", {"definition": String(definition)}, GameApi.new_key()
	)


## Sells an item from the stash. The answer carries the price.
func sell(item: ItemInstance) -> GameApi.Response:
	return await GameApi.post("/v1/store/sell", {"itemId": item.item_id}, GameApi.new_key())


## Throws an item in the stash away for good.
func discard(item: ItemInstance) -> bool:
	var answer: GameApi.Response = await GameApi.post("/v1/stash/discard", {"itemId": item.item_id})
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


## Makes one attempt at the crucible on the server, which rolls it, burns its fee and puts what
## it made in the stash. {"ok", "result" as [enum Crafting.Result], "items", "words"}. Decision
## 0039.
func craft(mixture: Dictionary) -> Dictionary:
	var lines: Array = []
	for id: Variant in mixture.keys():
		lines.append({"ingredient": String(id), "quantity": int(mixture[id])})
	var answer: GameApi.Response = await GameApi.post(
		"/v1/crafting/attempt", {"mixture": lines}, GameApi.new_key()
	)
	if not answer.is_ok():
		return {"ok": false, "words": _craft_refusal(answer)}
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var items: Array[ItemInstance] = []
	for row: Variant in answer.body.get("items", []):
		var item: ItemInstance = item_from_server(row as Dictionary, catalogue)
		if item != null:
			items.append(item)
	return {
		"ok": true,
		"result":
		CRAFT_RESULTS.get(str(answer.body.get("result", "")), Crafting.Result.NOTHING_STIRS),
		"items": items,
	}


static func _craft_refusal(answer: GameApi.Response) -> String:
	if answer.was_unreachable():
		return "Could not reach the vault; try again."
	var words: Dictionary = {
		"too_poor": "Not enough coin for the fee.",
		"not_enough": "You do not have that much of it.",
		"no_room": "Make room in the stash first: two cells wide and three tall.",
		"made_out": "That has been made as many times as it ever will be.",
		"invalid_mixture": "The crucible will not take that.",
	}
	return str(words.get(answer.error_code(), "The crucible would not take it."))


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


## The board: today's contracts, this week's, what earlier boards still owe, and what the
## treasury's caps allow. Empty when the vault did not answer.
func fetch_contracts() -> Dictionary:
	var answer: GameApi.Response = await GameApi.get_json("/v1/contracts")
	return answer.body if answer.is_ok() else {}


## Collects a finished contract. The server pays it once, however often it is asked.
func collect_contract(contract_id: String, period: String) -> GameApi.Response:
	return await GameApi.post("/v1/contracts/collect", {"contract": contract_id, "period": period})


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
	if config.load(SESSION_PATH) != OK:
		return ""
	return str(config.get_value("session", "refresh_token", ""))


func _keep_refresh_token(token: String) -> void:
	if token.is_empty():
		return
	var config: ConfigFile = ConfigFile.new()
	config.set_value("session", "refresh_token", token)
	config.save(SESSION_PATH)
