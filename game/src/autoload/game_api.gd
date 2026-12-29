extends Node
## The one place the game talks to the authoritative server.
##
## Everything that leaves the client goes through here, so there is one place
## that holds the session, one place that sets headers, and one place to look
## when a request misbehaves.
##
## [b]What this never carries.[/b] No private key, no seed phrase, no signing
## secret, no treasury credential. `CLAUDE.md` is explicit and this is the file
## the rule is most likely to be broken in. What it holds is an opaque access
## token the server issued, which buys exactly one account's own actions and can
## be revoked by the server at any moment.
##
## [b]Off by default.[/b] [member enabled] starts false, so the game runs, and
## the whole test suite runs, with no server and no network — which `CLAUDE.md`
## requires of the vertical slice. Turning it on is a deliberate act by
## [Economy] when a base URL is configured.
##
## The house pattern for a fake, as [SceneRouter] does it: a real object with an
## `enabled` flag rather than a mocking library.

## Emitted when a request fails in a way the player should be told about.
signal unreachable(detail: String)

## Emitted when the session is refused, so screens can send the player back.
signal session_lost

## Emitted when the server will not serve this build (decision 0061): [param minimum] is the
## oldest build it serves, and [param download] where to get one, or empty.
signal outdated(minimum: String, download: String)

## Emitted when the beta's door turns a request away (decision 0064): [param reason] is
## terms_needed, not_invited or account_suspended.
signal door_refused(reason: String)

## How long to wait before giving up on one request.
const TIMEOUT_SECONDS: float = 10.0

## Where this install of the game keeps its id.
const INSTALL_PATH: String = "user://install.cfg"

## The project setting a build names its server in (decision 0061). The build script writes it
## into [code]override.cfg[/code] beside the exported game, which Godot reads at start, so a beta
## build finds its server with nothing set by hand, and the address can change without a rebuild.
const URL_SETTING: String = "descent/server/api_url"

## The header every request names this build in, so a server can refuse one older than it serves.
const BUILD_HEADER: String = "X-Descent-Build"

## What the beta's door may answer instead of what was asked (decision 0064).
const DOOR_REFUSALS: Array[String] = ["terms_needed", "not_invited", "account_suspended"]

## Where an instance server is handed its own credential (decision 0054). A process with one is an
## instance server: it reports to the service under that credential, through [InstanceReporter],
## and is nobody's player, so it never signs in as one. Each used to register a device account of
## its own as it started (decision 0062).
const INSTANCE_TOKEN_VARIABLE: String = "DESCENT_INSTANCE_TOKEN"

## Where the service lives. Empty means there is none and the game is offline.
##
## From the environment first, so a developer can point any build at a server of their own, then
## from the address the build was made with; see [method configured_url].
var base_url: String = ""

## The oldest build the server serves, once it has refused this one as older; empty until then.
var outdated_minimum: String = ""
## Until when the server says this account is suspended, once it has said so; empty until then,
## and "until it is lifted" for a suspension with no end (decision 0064).
var suspended_until: String = ""
## Where the server says a newer build is, when it has refused this one.
var outdated_download: String = ""

## Whether anything here actually reaches the network.
var enabled: bool = false

## The account this client is signed in as, for logs. Never sent in a request:
## the server takes the account from the session and never from the body.
var account_id: String = ""

var _access_token: String = ""
var _install_id: String = ""


## One answer from the service.
class Response:
	extends RefCounted

	## HTTP status, or 0 when the request never arrived.
	var status: int = 0

	## Parsed body. Empty when there was none or it was not JSON.
	var body: Dictionary = {}

	func is_ok() -> bool:
		return status >= 200 and status < 300

	## Whether the failure was the network rather than the server's answer.
	func was_unreachable() -> bool:
		return status == 0

	## What the server called the problem, or empty.
	func error_code() -> String:
		return str(body.get("error", ""))


func _ready() -> void:
	base_url = configured_url()
	enabled = not base_url.is_empty()
	if enabled:
		Log.info("Api", "talking to %s" % base_url)


## Where the service is: [code]DESCENT_API_URL[/code] in the environment, or else the address the
## build was made with, in [constant URL_SETTING]; with no trailing slash. Empty for neither, and
## the game plays offline; and empty in an instance server, which is no player.
static func configured_url() -> String:
	if not OS.get_environment(INSTANCE_TOKEN_VARIABLE).is_empty():
		return ""
	var named: String = OS.get_environment("DESCENT_API_URL").strip_edges()
	if named.is_empty():
		named = str(ProjectSettings.get_setting(URL_SETTING, "")).strip_edges()
	return named.trim_suffix("/")


## Signs this client in with an access token the server issued.
func set_session(token: String, account: String) -> void:
	_access_token = token
	account_id = account


## Whether there is a session to make requests with.
func is_signed_in() -> bool:
	return enabled and not _access_token.is_empty()


## Waits for [param http] to answer, for at most [param seconds] of real time.
## The request's [signal HTTPRequest.request_completed] arguments, or a timeout in their shape.
func _wait_for(http: HTTPRequest, seconds: float = TIMEOUT_SECONDS) -> Array:
	var outcome: Array = []
	http.request_completed.connect(
		func(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
			outcome.assign([result, code, headers, body]),
		CONNECT_ONE_SHOT
	)
	var started: int = Time.get_ticks_msec()
	while outcome.is_empty():
		if Time.get_ticks_msec() - started > int(seconds * 1000.0):
			http.cancel_request()
			return [HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray()]
		await get_tree().process_frame
	return outcome


## Sends one request and waits for the answer.
##
## [param idempotency_key] is set on anything that moves currency or items: only
## the client knows whether a call is a new act or a retry of one whose answer
## it never received, so only the client can say. The server scopes the key to
## the account, so it can collide with nothing but this player's own earlier
## requests. It waits at most [param seconds] of real time: longer only for a request the server
## is known to take its time over, as PLAY's launching an instance.
func request(
	method: int,
	path: String,
	payload: Dictionary = {},
	idempotency_key: String = "",
	seconds: float = TIMEOUT_SECONDS
) -> Response:
	var answer: Response = Response.new()
	if not enabled:
		return answer

	# No timeout on the node itself: its timer counts game time, so one long frame while a
	# floor loads would read as a dead network. The wait below counts the clock instead.
	var http: HTTPRequest = HTTPRequest.new()
	add_child(http)

	var headers: PackedStringArray = headers_for(idempotency_key)
	var body: String = (
		"" if payload.is_empty() and method == HTTPClient.METHOD_GET else (JSON.stringify(payload))
	)
	var sent: Error = http.request(base_url + path, headers, method, body)
	if sent != OK:
		http.queue_free()
		Log.error("Api", "could not send %s: %d" % [path, sent])
		unreachable.emit("could not send the request")
		return answer

	var outcome: Array = await _wait_for(http, seconds)
	http.queue_free()

	# [result, response_code, headers, body]
	var result: int = int(outcome[0])
	answer.status = int(outcome[1])
	if result != HTTPRequest.RESULT_SUCCESS:
		# A status of zero is the whole signal: nothing arrived, so nothing was
		# decided, and a caller must not read this as a refusal.
		answer.status = 0
		Log.error("Api", "%s did not arrive (%d)" % [path, result])
		unreachable.emit("could not reach the vault")
		return answer

	var text: String = (outcome[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		answer.body = parsed as Dictionary

	if answer.status == 401:
		# The session is gone rather than the request being wrong. Screens send
		# the player back rather than telling them their sword is invalid.
		Log.info("Api", "the session was refused")
		session_lost.emit()
	elif answer.status == 426 and answer.error_code() == "client_outdated":
		note_outdated(str(answer.body.get("minimum", "")), str(answer.body.get("download_url", "")))
	elif answer.status == 403 and answer.error_code() in DOOR_REFUSALS:
		if answer.error_code() == "account_suspended":
			var until: Variant = answer.body.get("until")
			suspended_until = str(until).left(10) if until is String else "it is lifted"
		door_refused.emit(answer.error_code())

	return answer


## The server will serve nothing to a build older than [param minimum]: remembered, said once, and
## shown wherever the player looks next. [param download] is where a newer build is, if anywhere.
func note_outdated(minimum: String, download: String) -> void:
	var first: bool = outdated_minimum.is_empty()
	outdated_minimum = minimum if not minimum.is_empty() else "a newer build"
	outdated_download = download if download.begins_with("https://") else ""
	if first:
		Log.warn("Api", "this build is older than the server serves (%s)" % outdated_minimum)
		outdated.emit(outdated_minimum, outdated_download)


## The headers a request carries: which build this is, the session, the key of an act that spends,
## and the install it comes from.
func headers_for(idempotency_key: String = "") -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray(["Content-Type: application/json"])
	headers.append("%s: %s" % [BUILD_HEADER, GameVersion.BUILD])
	if not _access_token.is_empty():
		headers.append("Authorization: Bearer %s" % _access_token)
	if not idempotency_key.is_empty():
		headers.append("Idempotency-Key: %s" % idempotency_key)
	headers.append("X-Install-Id: %s" % install_id())
	return headers


## This install of the game: a random id made the first time it is asked for and kept, the same
## for every account signed in from here. The server notes it, hashed, so a trade between two
## accounts from one install is refused (decision 0044). Random rather than anything read from
## the machine, so it says nothing about who the player is.
func install_id() -> String:
	if _install_id.is_empty():
		var kept: ConfigFile = ConfigFile.new()
		if kept.load(INSTALL_PATH) == OK:
			_install_id = str(kept.get_value("install", "id", ""))
		if not _is_install_id(_install_id):
			_install_id = Crypto.new().generate_random_bytes(16).hex_encode()
			kept.set_value("install", "id", _install_id)
			kept.save(INSTALL_PATH)
	return _install_id


## Acts as another install from now on, for a tool that plays two players on one machine.
func use_install_id(id: String) -> void:
	if _is_install_id(id):
		_install_id = id


## Whether [param id] is an install id as the server reads one: 32 lowercase hex digits.
static func _is_install_id(id: String) -> bool:
	return RegEx.create_from_string("^[0-9a-f]{32}$").search(id) != null


func get_json(path: String) -> Response:
	return await request(HTTPClient.METHOD_GET, path)


func post(
	path: String,
	payload: Dictionary = {},
	idempotency_key: String = "",
	seconds: float = TIMEOUT_SECONDS
) -> Response:
	return await request(HTTPClient.METHOD_POST, path, payload, idempotency_key, seconds)


func put(path: String, payload: Dictionary = {}) -> Response:
	return await request(HTTPClient.METHOD_PUT, path, payload)


## A fresh key for one act the player has just asked for.
##
## From [Crypto] rather than a counter or an object id: the game's own hub built
## these from [method Object.get_instance_id], which Godot recycles, so a brand
## new item could inherit a freed one's id and have a legitimate purchase
## refused as already applied.
##
## Shaped as a version 4 UUID, which is what the server's routes accept. It was plain hex
## once, which every spending route refuses as malformed: nobody noticed while the game only
## ever played offline.
static func new_key() -> String:
	var bytes: PackedByteArray = Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex: String = bytes.hex_encode()
	return (
		"%s-%s-%s-%s-%s"
		% [
			hex.substr(0, 8),
			hex.substr(8, 4),
			hex.substr(12, 4),
			hex.substr(16, 4),
			hex.substr(20, 12)
		]
	)
