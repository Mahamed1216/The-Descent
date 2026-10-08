class_name TelemetryLogger
extends Logger
## Hears each error the engine logs, from whichever thread logs it, and holds the newest few for
## [code]Telemetry[/code] to read on the main thread (decision 0063).
##
## Only errors, and script errors: warnings are the game talking to its developers. Nothing is
## sent from here, and nothing is kept past [constant HELD_MOST]; whether any of it leaves the
## machine is the player's answer, which [code]Telemetry[/code] holds.

## The most errors held between two readings.
const HELD_MOST: int = 100

var _mutex: Mutex = Mutex.new()
var _heard: Array[Array] = []


func _log_error(
	function: String,
	file: String,
	line: int,
	code: String,
	rationale: String,
	_editor_notify: bool,
	error_type: int,
	_script_backtraces: Array
) -> void:
	if error_type != ERROR_TYPE_ERROR and error_type != ERROR_TYPE_SCRIPT:
		return
	var said: String = rationale if not rationale.is_empty() else code
	var where: String = "%s:%d %s" % [file.get_file(), line, function]
	_mutex.lock()
	if _heard.size() < HELD_MOST:
		_heard.append([said, where])
	_mutex.unlock()


func _log_message(_message: String, _error: bool) -> void:
	pass


## Everything heard since the last reading, as [what was said, where], oldest first.
func take() -> Array[Array]:
	_mutex.lock()
	var heard: Array[Array] = _heard.duplicate()
	_heard.clear()
	_mutex.unlock()
	return heard
