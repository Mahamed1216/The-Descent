class_name InstanceService
extends Node
## What an instance server asks of the service, under the instance's own credential (decision
## 0055): what a player brought, the floor as it was built, what a source held, what a player
## picked up or put down, and how a run ended. The service keeps every item, roll and purse; the
## instance server only ever reports what happened and is told what it means.
##
## The service's address and the credential come from the same environment as the reporter's
## ([InstanceReporter]). With either missing, as for an instance started by hand or by a test, it
## is not enabled, and the instance plays by itself with nothing kept.


## What came back: whether it worked, the status, and the body.
class Answer:
	extends RefCounted

	var ok: bool = false
	var status: int = 0
	var body: Dictionary = {}

	## The refusal's name, when it was refused.
	func error() -> String:
		return str(body.get("error", ""))


## How long one request may take, in seconds.
const TIMEOUT: float = 10.0
## How many times a settlement is tried before it is given up to the instance's end, which settles
## whatever is left open; and how long between tries, in seconds.
const SETTLE_TRIES: int = 8
const SETTLE_WAIT: float = 2.0

var _url: String = ""
var _token: String = ""
var _instance_id: String = ""


## Speaks for the instance [param instance_id], if the service and the credential are known.
func setup(instance_id: String) -> void:
	_instance_id = instance_id
	_url = OS.get_environment(InstanceReporter.URL_VARIABLE).strip_edges().trim_suffix("/")
	_token = OS.get_environment(InstanceReporter.TOKEN_VARIABLE).strip_edges()


## Whether there is a service to ask.
func is_enabled() -> bool:
	return not _url.is_empty() and not _token.is_empty() and not _instance_id.is_empty()


## What [param account] brought into the instance: their run, what it carries, their organ.
func loadout(account: String) -> Answer:
	return await _ask(HTTPClient.METHOD_GET, "/players/%s" % account, {})


## Keeps floor [param depth] as it was built: its sources, in order.
func declare_floor(depth: int, sources: Array) -> Answer:
	return await _ask(HTTPClient.METHOD_POST, "/floors", {"depth": depth, "sources": sources})


## [param account] opened source [param index] of floor [param depth].
func claim(account: String, depth: int, index: int) -> Answer:
	return await _ask(
		HTTPClient.METHOD_POST, "/claims", {"account_id": account, "depth": depth, "index": index}
	)


## [param account] picked up [param item_id]: into their bundle [param into] when it is arrows
## gathered into one carried with room for them (decision 0070), or as itself.
func pick_up(account: String, item_id: String, into: String = "") -> Answer:
	var body: Dictionary = {"account_id": account, "item_id": item_id}
	if not into.is_empty():
		body["into"] = into
	return await _ask(HTTPClient.METHOD_POST, "/pickups", body)


## The bundle of arrows [param item_id] that [param account] carries holds [param remaining] now:
## the rest were loosed. Decision 0070.
func spend_ammo(account: String, item_id: String, remaining: int) -> Answer:
	return await _ask(
		HTTPClient.METHOD_POST,
		"/ammo",
		{"account_id": account, "item_id": item_id, "remaining": remaining}
	)


## [param count] arrows of [param definition] that [param account] loosed fell whole: laid on the
## floor as a bundle of their own, or added to the bundle [param into] lying close by. The bundle,
## as {"item"}. Decision 0070.
func fallen_arrows(account: String, definition: String, count: int, into: String = "") -> Answer:
	var body: Dictionary = {"account_id": account, "definition": definition, "count": count}
	if not into.is_empty():
		body["into"] = into
	return await _ask(HTTPClient.METHOD_POST, "/fallen-arrows", body)


## [param account] picked up the gold tipped out as [param pile].
func pick_up_gold(account: String, pile: String) -> Answer:
	return await _ask(HTTPClient.METHOD_POST, "/gold", {"account_id": account, "pile": pile})


## [param account] put [param item_ids] down.
func drop(account: String, item_ids: Array) -> Answer:
	return await _ask(
		HTTPClient.METHOD_POST, "/drops", {"account_id": account, "item_ids": item_ids}
	)


## Something [param account] carried, [param item_id], was used up.
func use(account: String, item_id: String) -> Answer:
	return await _ask(HTTPClient.METHOD_POST, "/uses", {"account_id": account, "item_id": item_id})


## [param account] went a floor deeper.
func descend(account: String) -> Answer:
	return await _ask(HTTPClient.METHOD_POST, "/descents", {"account_id": account})


## The words chat hides (decision 0057): {"offensive", "offensive_whole"}, the slurs hidden from
## everybody, and {"strong", "strong_whole"}, the milder words a player may hide as well.
func chat_filter() -> Answer:
	return await _ask(HTTPClient.METHOD_GET, "/chat-filter", {})


## [param account] blocks [param blocked], met in the instance: for good.
func block(account: String, blocked: String) -> Answer:
	return await _ask(
		HTTPClient.METHOD_POST, "/blocks", {"account_id": account, "blocked": blocked}
	)


## [param account] reports [param reported], with the lines [param reported] said to them.
func report(account: String, reported: String, lines: Array) -> Answer:
	return await _ask(
		HTTPClient.METHOD_POST,
		"/reports",
		{"account_id": account, "reported": reported, "lines": lines},
	)


## [param account]'s run ended as [param ending] says ({"outcome", "safe_box", and for a death
## "killer" or "creature" and "cause"}). Tried again while the service does not answer, since a
## run left open is settled only when the instance ends, as abandoned.
func settle(account: String, ending: Dictionary) -> Answer:
	var body: Dictionary = ending.duplicate()
	body["account_id"] = account
	var answer: Answer = null
	for attempt in SETTLE_TRIES:
		answer = await _ask(HTTPClient.METHOD_POST, "/settlements", body)
		# Answered either way: a refusal is an answer, and asking again would change nothing.
		if answer.status != 0 and answer.status < 500:
			return answer
		if attempt < SETTLE_TRIES - 1:
			await get_tree().create_timer(SETTLE_WAIT).timeout
	Log.warn(
		"Instance", "the service never took the end of a run; the instance's end will settle it"
	)
	return answer


func _ask(method: int, path: String, body: Dictionary) -> Answer:
	var answer: Answer = Answer.new()
	if not is_enabled():
		return answer
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = TIMEOUT
	add_child(http)
	var headers: PackedStringArray = [
		"Content-Type: application/json", "Authorization: Bearer %s" % _token
	]
	var url: String = "%s/v1/instances/%s%s" % [_url, _instance_id, path]
	var payload: String = "" if method == HTTPClient.METHOD_GET else JSON.stringify(body)
	var error: int = http.request(url, headers, method, payload)
	if error == OK:
		var reply: Array = await http.request_completed
		if int(reply[0]) == HTTPRequest.RESULT_SUCCESS:
			answer.status = int(reply[1])
			var parsed: Variant = JSON.parse_string(
				(reply[3] as PackedByteArray).get_string_from_utf8()
			)
			answer.body = parsed if parsed is Dictionary else {}
			answer.ok = answer.status >= 200 and answer.status < 300
	http.queue_free()
	if not answer.ok and answer.status != 409 and answer.status != 404:
		Log.warn("Instance", "the service answered %s with %d" % [path, answer.status])
	return answer
