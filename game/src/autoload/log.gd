extends Node
## Minimal logging autoload.
##
## Registered as the [code]Log[/code] autoload. Gameplay code should use this
## rather than bare [method @GlobalScope.print] so verbosity, and later file or
## remote reporting, can be controlled in one place.
##
## Never log secrets, wallet private material, session tokens or raw ledger
## signing payloads.

enum Level { DEBUG, INFO, WARN, ERROR }

## Messages below this level are dropped.
var min_level: Level = Level.DEBUG

var _level_names: Dictionary = {
	Level.DEBUG: "DEBUG",
	Level.INFO: "INFO",
	Level.WARN: "WARN",
	Level.ERROR: "ERROR",
}


func _ready() -> void:
	if not OS.is_debug_build():
		min_level = Level.INFO


func debug(context: String, message: String) -> void:
	_write(Level.DEBUG, context, message)


func info(context: String, message: String) -> void:
	_write(Level.INFO, context, message)


func warn(context: String, message: String) -> void:
	_write(Level.WARN, context, message)


func error(context: String, message: String) -> void:
	_write(Level.ERROR, context, message)


func _write(level: Level, context: String, message: String) -> void:
	if level < min_level:
		return
	var line: String = "[%s] %s: %s" % [_level_names[level], context, message]
	if level >= Level.WARN:
		printerr(line)
	else:
		print(line)
