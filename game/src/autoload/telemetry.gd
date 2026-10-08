extends Node
## Crash reports and play statistics, sent to our own service and only with the player's yes
## (decision 0063). Registered as the [code]Telemetry[/code] autoload.
##
## [b]What is sent, once the player says yes.[/b]
## - A session: which system, what kind of graphics, the quality and view chosen, the window size.
## - Each run's end: how it ended, how deep, which biome, how long the floor took, online or not.
## - Every minute: how fast the game was drawn, and how much memory it held.
## - Errors the game logged, each once, with a count.
## - After a session that never closed cleanly: what went wrong, and the end of its log, with
##   folders under a person's name, addresses and anything key-shaped taken out first.
##
## All of it goes under a random id this game made for telemetry alone: not the account, not the
## install id, and with no session, so nothing sent says who a player is. Nothing at all is sent
## until the player answers yes, and the moment they say no, what was waiting is let go.
## [method forget_sent] asks the service to forget everything sent under the id, and starts a new
## one.
##
## Only a build with a server sends anything: never the editor offline, a test or a tool.

## Where this game keeps its telemetry id, the mark of a session still open, and a crash report
## waiting for the player's answer.
const ID_PATH: String = "user://telemetry.cfg"
const OPEN_PATH: String = "user://telemetry_open"
const CRASH_PATH: String = "user://telemetry_crash.json"
const LOG_DIR: String = "user://logs"

## How often what waits is sent, and how often how the game runs is sampled, in seconds. The first
## batch goes soon after starting, so even a short session is heard of.
const FIRST_SEND_AFTER: float = 15.0
const SEND_EVERY: float = 120.0
const SAMPLE_EVERY: float = 60.0
## How long a request may take before it is given up on, in seconds of real time.
const TIMEOUT_SECONDS: float = 10.0

const YES: GameSettings.TelemetryConsent = GameSettings.TelemetryConsent.YES
const NO: GameSettings.TelemetryConsent = GameSettings.TelemetryConsent.NO

## Whether this game sends anything at all: a build with a server, and never a test or a tool.
var available: bool = false
## How a batch or a report reaches the service: [code](path, payload) -> bool[/code], awaited.
## A test hands over its own.
var sender: Callable = Callable()

var _queue: TelemetryQueue = TelemetryQueue.new()
var _logger: TelemetryLogger = null
var _id: String = ""
var _session_noted: bool = false
var _sending: bool = false
var _send_left: float = FIRST_SEND_AFTER
var _sample_left: float = SAMPLE_EVERY
var _second_left: float = 1.0
var _fps_sum: float = 0.0
var _fps_low: float = INF
var _fps_count: int = 0


func _ready() -> void:
	available = GameApi.enabled and not SaveService.is_test_run()
	if not available:
		return
	sender = _post
	_id = _load_id()
	_notice_last_crash()
	_mark_open()
	_logger = TelemetryLogger.new()
	OS.add_logger(_logger)
	apply_consent()


func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)
	if available:
		# Closed cleanly: the next start finds no mark, and so no crash to report.
		DirAccess.remove_absolute(ProjectSettings.globalize_path(OPEN_PATH))


## Whether the player has answered, yes or no.
func is_asked() -> bool:
	return Settings.data.telemetry_consent != GameSettings.TelemetryConsent.UNASKED


## Whether the player said yes.
func is_consented() -> bool:
	return Settings.data.telemetry_consent == YES


## The player's answer. Yes: what waits is sent. No: everything waiting is let go, a crash report
## included, and nothing more is kept.
func answer(yes: bool) -> void:
	var changed: GameSettings = GameSettings.from_dictionary(Settings.data.to_dictionary())
	changed.telemetry_consent = YES if yes else NO
	Settings.change(changed)
	apply_consent()


## Makes the answer in the settings true: keeping and sending, or neither.
func apply_consent() -> void:
	_queue.consented = available and is_consented()
	if not _queue.consented:
		_queue.clear()
		if Settings.data.telemetry_consent == NO:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(CRASH_PATH))
		return
	if not _session_noted:
		_session_noted = _queue.add("session", session_facts())
	_send_waiting_crash()


## How a run ended, for the statistics, if the player said yes: [param outcome] is extracted, died
## or abandoned.
func note_run(outcome: String, depth: int, biome: String, seconds: int, online: bool) -> void:
	if not _queue.consented:
		return
	(
		_queue
		. add(
			"run",
			{
				"outcome": outcome,
				"depth": clampi(depth, 1, 99),
				"biome": TelemetryScrub.printable(biome, 40),
				"seconds": clampi(seconds, 0, 86_400),
				"online": online,
			}
		)
	)
	send_now()


## Sends what waits now rather than at the next turn. Whether it all arrived.
func send_now() -> bool:
	if _sending or _queue.size() == 0 or not sender.is_valid():
		return _queue.size() == 0
	_sending = true
	var batch: Array[Dictionary] = _queue.next_batch()
	var arrived: bool = await sender.call(
		"/v1/telemetry", {"install": _telemetry_id(), "build": GameVersion.BUILD, "events": batch}
	)
	if arrived:
		_queue.sent(batch.size())
	_sending = false
	return arrived


## Asks the service to forget everything this game sent, and starts again under a new id. Whether
## the service said it was done.
func forget_sent() -> bool:
	if not available:
		return false
	var http: HTTPRequest = HTTPRequest.new()
	add_child(http)
	var sent: Error = http.request(
		GameApi.base_url + "/v1/telemetry/" + _telemetry_id(), _headers(), HTTPClient.METHOD_DELETE
	)
	var answer: Array = [HTTPRequest.RESULT_CANT_CONNECT, 0]
	if sent == OK:
		answer = await _wait_for(http)
	http.queue_free()
	if int(answer[0]) != HTTPRequest.RESULT_SUCCESS or int(answer[1]) != 204:
		return false
	_queue.clear()
	_id = _new_id()
	_session_noted = false
	apply_consent()
	return true


## The facts a session is sent with: nothing a person could be found by.
static func session_facts() -> Dictionary:
	var graphics: Array[String] = ["other", "integrated", "discrete", "virtual", "cpu"]
	var adapter: int = RenderingServer.get_video_adapter_type()
	var window: Vector2i = DisplayServer.window_get_size()
	return {
		"os": platform_name(),
		"graphics": graphics[adapter] if adapter >= 0 and adapter < graphics.size() else "other",
		"quality": ["low", "medium", "high"][clampi(int(Settings.data.quality), 0, 2)],
		"view": "3d" if Settings.data.view_3d else "2d",
		"screen": "%dx%d" % [clampi(window.x, 0, 99999), clampi(window.y, 0, 99999)],
	}


## The system as the service names it: windows, linux, macos or other.
static func platform_name() -> String:
	match OS.get_name():
		"Windows":
			return "windows"
		"Linux", "FreeBSD", "NetBSD", "OpenBSD", "BSD":
			return "linux"
		"macOS":
			return "macos"
	return "other"


## A crash report built from the end of [param log_text], the log of a session that never closed:
## what went wrong, as near as the log says, with everything personal taken out.
static func crash_from_log(log_text: String) -> Dictionary:
	var tail: String = TelemetryScrub.scrub(TelemetryScrub.tail(log_text))
	var summary: String = "The game did not close cleanly."
	for line in tail.split("\n", false):
		var plain: String = line.strip_edges()
		if plain.begins_with("ERROR") or plain.contains("crashed") or plain.begins_with("SCRIPT"):
			summary = plain
	return {
		"build": GameVersion.BUILD,
		"platform": platform_name(),
		"at": Time.get_datetime_string_from_system(true) + "Z",
		"summary": TelemetryScrub.printable(summary, 500),
		"log_tail": tail.left(TelemetryScrub.LOG_MOST),
	}


func _process(delta: float) -> void:
	if not available:
		return
	var heard: Array[Array] = []
	if _logger != null:
		heard = _logger.take()
	if not _queue.consented:
		return
	for error in heard:
		_queue.add_error(str(error[0]), str(error[1]))
	_sample(delta)
	_send_left -= delta
	if _send_left <= 0.0:
		_send_left = SEND_EVERY
		send_now()


## How fast the game is drawn, each second, and every minute a sample of it.
func _sample(delta: float) -> void:
	_second_left -= delta
	if _second_left <= 0.0:
		_second_left = 1.0
		var fps: float = Engine.get_frames_per_second()
		_fps_sum += fps
		_fps_low = minf(_fps_low, fps)
		_fps_count += 1
	_sample_left -= delta
	if _sample_left > 0.0 or _fps_count == 0:
		return
	_sample_left = SAMPLE_EVERY
	(
		_queue
		. add(
			"performance",
			{
				"scene": _scene_kind(),
				"fps_mean": snappedf(clampf(_fps_sum / float(_fps_count), 0.0, 1000.0), 0.1),
				"fps_low": snappedf(clampf(_fps_low, 0.0, 1000.0), 0.1),
				"memory_mb": clampi(int(OS.get_static_memory_usage() / 1_048_576), 0, 262_144),
			}
		)
	)
	_fps_sum = 0.0
	_fps_low = INF
	_fps_count = 0


func _scene_kind() -> String:
	var scene: Node = get_tree().current_scene
	var path: String = scene.scene_file_path if scene != null else ""
	if path.ends_with("main_menu.tscn"):
		return "menu"
	if path.ends_with("hub_screen.tscn"):
		return "camp"
	if path.ends_with("dungeon_floor.tscn"):
		return "floor"
	if path.ends_with("online_floor.tscn"):
		return "online"
	return "other"


## A session that was still marked open when this one started never closed cleanly: a report is
## made from its log and kept until the player's answer says what becomes of it.
func _notice_last_crash() -> void:
	if not FileAccess.file_exists(OPEN_PATH):
		return
	var log_text: String = _previous_log()
	var report: Dictionary = crash_from_log(log_text)
	var file: FileAccess = FileAccess.open(CRASH_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report))


## The log of the session before this one: the newest of the logs Godot set aside on starting.
func _previous_log() -> String:
	var newest: String = ""
	var newest_time: int = -1
	for name in DirAccess.get_files_at(LOG_DIR):
		if not name.begins_with("godot") or not name.ends_with(".log") or name == "godot.log":
			continue
		var path: String = LOG_DIR.path_join(name)
		var modified: int = FileAccess.get_modified_time(path)
		if modified > newest_time:
			newest_time = modified
			newest = path
	return FileAccess.get_file_as_string(newest) if not newest.is_empty() else ""


func _send_waiting_crash() -> void:
	if not FileAccess.file_exists(CRASH_PATH) or not sender.is_valid():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CRASH_PATH))
	if not parsed is Dictionary:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CRASH_PATH))
		return
	var report: Dictionary = parsed
	report["install"] = _telemetry_id()
	if await sender.call("/v1/telemetry/crash", report):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CRASH_PATH))


func _mark_open() -> void:
	var file: FileAccess = FileAccess.open(OPEN_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(Time.get_datetime_string_from_system(true))


## This game's telemetry id, read or made the first time it is wanted.
func _telemetry_id() -> String:
	if _id.is_empty():
		_id = _load_id()
	return _id


func _load_id() -> String:
	var kept: ConfigFile = ConfigFile.new()
	if kept.load(ID_PATH) == OK:
		var id: String = str(kept.get_value("telemetry", "id", ""))
		if RegEx.create_from_string("^[0-9a-f]{32}$").search(id) != null:
			return id
	return _new_id()


func _new_id() -> String:
	var id: String = Crypto.new().generate_random_bytes(16).hex_encode()
	var kept: ConfigFile = ConfigFile.new()
	kept.set_value("telemetry", "id", id)
	kept.save(ID_PATH)
	return id


func _headers() -> PackedStringArray:
	return PackedStringArray(
		["Content-Type: application/json", "%s: %s" % [GameApi.BUILD_HEADER, GameVersion.BUILD]]
	)


## Sends [param payload] to [param path], with no session: whether the service took it.
func _post(path: String, payload: Dictionary) -> bool:
	var http: HTTPRequest = HTTPRequest.new()
	add_child(http)
	var sent: Error = http.request(
		GameApi.base_url + path, _headers(), HTTPClient.METHOD_POST, JSON.stringify(payload)
	)
	var answer: Array = [HTTPRequest.RESULT_CANT_CONNECT, 0]
	if sent == OK:
		answer = await _wait_for(http)
	http.queue_free()
	return int(answer[0]) == HTTPRequest.RESULT_SUCCESS and int(answer[1]) == 204


## [result, status] once [param http] answers, or a timeout after [constant TIMEOUT_SECONDS] of real
## time.
func _wait_for(http: HTTPRequest) -> Array:
	var outcome: Array = []
	http.request_completed.connect(
		func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
			outcome.assign([result, code]),
		CONNECT_ONE_SHOT
	)
	var started: int = Time.get_ticks_msec()
	while outcome.is_empty():
		if Time.get_ticks_msec() - started > int(TIMEOUT_SECONDS * 1000.0):
			http.cancel_request()
			return [HTTPRequest.RESULT_TIMEOUT, 0]
		await get_tree().process_frame
	return outcome
