extends Node
## The game played against the authoritative server: signing in, and every call that decides
## what a player owns. Registered as the [code]Online[/code] autoload.
##
## Online, every run is played in an instance (decision 0055): the instance server runs the floor
## and reports it to the service under its own credential, so nothing here declares a floor, opens
## a source or settles a run any more. A run starts with [method play].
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
## How long PLAY is waited for, in seconds of real time: past the service's own thirty-second wait
## for a new instance to start listening.
const PLAY_SECONDS: float = 45.0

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


# --- The beta's door (decision 0064) ----------------------------------------------------------


## What this account still needs before it may play, from the server: {"terms_needed",
## "terms_version", "invite_only", "invited", "minimum_age", "terms_url", "privacy_url"}; or empty
## when it cannot be asked, offline or unreached.
func door_status() -> Dictionary:
	if not is_online():
		return {}
	var answer: GameApi.Response = await GameApi.get_json("/v1/beta/status")
	return answer.body if answer.is_ok() else {}


## Accepts the terms [param version], as a player who said they are old enough. Empty when it
## worked, or why not: terms_changed, too_young, unreachable or refused.
func accept_terms(version: String) -> String:
	var answer: GameApi.Response = await GameApi.post(
		"/v1/beta/terms", {"version": version, "adult": true}
	)
	return "" if answer.is_ok() else _refusal_of(answer)


## Redeems the invite [param code] for this account. Empty when it worked, or why not: invalid_code,
## unreachable or refused.
func redeem_invite(code: String) -> String:
	var answer: GameApi.Response = await GameApi.post("/v1/beta/redeem", {"code": code.left(40)})
	return "" if answer.is_ok() else _refusal_of(answer)


## Whether the door still stands in the way, by what [param status] says it needs.
static func door_needs(status: Dictionary) -> PackedStringArray:
	var needs: PackedStringArray = PackedStringArray()
	if bool(status.get("terms_needed", false)):
		needs.append("terms")
	if bool(status.get("invite_only", false)) and not bool(status.get("invited", true)):
		needs.append("invite")
	return needs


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
	# The living character, which the server keeps and ends; decision 0069.
	_mirror_character(profile, stash.body)
	profile.changed.emit()
	return true


## Makes [param profile]'s character the one in [param body], the server's answer: the living
## character or none, and the fallen.
func _mirror_character(profile: PlayerProfile, body: Dictionary) -> void:
	var living: Variant = body.get("character", null)
	profile.character = (
		Character.from_dictionary(_character_row(living as Dictionary), ClassRoster.shipped())
		if living is Dictionary
		else null
	)
	var fallen: Array[Dictionary] = []
	for row: Variant in body.get("fallen", []):
		if row is Dictionary:
			var entry: Dictionary = _character_row(row as Dictionary)
			entry["died_at"] = int((row as Dictionary).get("diedAt", 0))
			fallen.append(entry)
	profile.fallen = fallen


## A character as the server describes one, in the shape [method Character.from_dictionary] reads.
static func _character_row(row: Dictionary) -> Dictionary:
	return {
		"character_id": str(row.get("id", "")),
		"class_id": str(row.get("classId", "")),
		"made_at": int(row.get("madeAt", 0)),
		"look": row.get("look", {}),
	}


## Asks the server to make a character of [param class_id], worn in [param look] (its body's own
## when null; decision 0072), with its kit in the stash. Empty on success, when the stash is pulled
## again; otherwise why not: already_living, unknown_class, not_playable, no_room, bad_look,
## unreachable or offline.
func make_character(
	class_id: StringName, profile: PlayerProfile, look: CharacterLook = null
) -> String:
	if not is_online():
		return "offline"
	var asked: Dictionary = {"classId": String(class_id)}
	if look != null:
		asked["look"] = look.to_dictionary()
	var answer: GameApi.Response = await GameApi.post("/v1/characters", asked)
	if answer.status == 0:
		return "unreachable"
	if not answer.is_ok():
		return str(answer.body.get("error", "unavailable"))
	await pull_stash(profile)
	return ""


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


## Asks the server for a seat in an instance, among others (decisions 0054 and 0055), carrying
## [param carry] out of the stash, [param safe_box] of it in the safe box: a player already in an
## instance is given it back, carrying nothing new. Where to join and the ticket, as
## {"host", "port", "ticket"}; or {"error"} saying why not: needs_name, not_entitled,
## cannot_carry, safe_box_too_full, unavailable, unreachable or offline.
func play(carry: Array[ItemInstance] = [], safe_box: Array[ItemInstance] = []) -> Dictionary:
	if not is_online():
		return {"error": "offline"}
	# Longer than the service waits for a new instance to start (its launcher's thirty seconds):
	# the first player in starts one, and a shorter wait gave up on a seat the service had kept.
	var answer: GameApi.Response = await GameApi.post(
		"/v1/play", {"carry": _ids_of(carry), "safe_box": _ids_of(safe_box)}, "", PLAY_SECONDS
	)
	if answer.status == 200:
		return {
			"host": str(answer.body.get("host", "")),
			"port": int(answer.body.get("port", 0)),
			"ticket": str(answer.body.get("ticket", "")),
		}
	if answer.status == 0:
		return {"error": "unreachable"}
	return {"error": str(answer.body.get("error", "unavailable"))}


## The service's ids of [param items], leaving out what was issued and so is nobody's.
static func _ids_of(items: Array[ItemInstance]) -> Array:
	var ids: Array = []
	for item in items:
		if item != null and not item.issued and not item.item_id.is_empty():
			ids.append(item.item_id)
	return ids


# --- Parties ----------------------------------------------------------------------------------


## The player's party and the invitations waiting for them (decision 0056):
## {"party": {"id", "leader", "members": [...]} or null, "invitations": [...]}, or nothing when the
## vault did not answer.
func party_state() -> Dictionary:
	if not is_online():
		return {}
	var answer: GameApi.Response = await GameApi.get_json("/v1/party")
	return answer.body if answer.is_ok() else {}


## Invites the player called [param username] to the party. Why not, or nothing.
func invite_to_party(username: String) -> String:
	var answer: GameApi.Response = await GameApi.post("/v1/party/invites", {"username": username})
	return _refusal_of(answer)


## Answers invitation [param invite_id]. Why not, or nothing.
func answer_party_invite(invite_id: String, accepted: bool) -> String:
	var path: String = (
		"/v1/party/invites/%s/%s" % [invite_id.uri_encode(), "accept" if accepted else "decline"]
	)
	var answer: GameApi.Response = await GameApi.post(path, {})
	return _refusal_of(answer)


## Leaves the party. Why not, or nothing.
func leave_party() -> String:
	var answer: GameApi.Response = await GameApi.post("/v1/party/leave", {})
	return _refusal_of(answer)


## Whom the player has blocked (decision 0057): [{"account_id", "username"}], or nothing offline
## or unanswered.
func blocked_players() -> Array:
	if not is_online():
		return []
	var answer: GameApi.Response = await GameApi.get_json("/v1/blocks")
	var blocked: Variant = answer.body.get("blocked", []) if answer.is_ok() else []
	return blocked if blocked is Array else []


## Stops blocking [param account_id]. Why not, or nothing.
func unblock(account_id: String) -> String:
	var answer: GameApi.Response = await GameApi.post(
		"/v1/blocks/%s/unblock" % account_id.uri_encode(), {}
	)
	return _refusal_of(answer)


static func _refusal_of(answer: GameApi.Response) -> String:
	if answer.is_ok():
		return ""
	if answer.status == 0:
		return "unreachable"
	return answer.error_code()


# --- Contracts ---------------------------------------------------------------------------------


## Notes the contracts [param settlement] says a run finished, for the camp to say so.
func note_contracts(settlement: Dictionary) -> void:
	for moved: Variant in settlement.get("contracts", []):
		var row: Dictionary = moved as Dictionary
		if row != null and bool(row.get("completed", false)):
			_finished_contracts.append(str(row.get("title", "")))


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
				"kit_of": str(row.get("kitOf", "")),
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
