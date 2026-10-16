class_name InstanceLoad
extends Node
## How hard an instance server is working (decision 0059), said every ten seconds on a line of its
## own for whoever runs it to read:
## - how many players it holds, and how many are connected;
## - how many network ticks it ran, of the thirty a second it should;
## - how long each pass through them took, on average and at worst, and how many passes took longer
##   than a tick has.
##
## A pass is all one tick loop does: Netfox's rollback and the delvers' steps, and telling every
## player what they see. Of that, the line says apart how long bringing what is seen up to date
## took, and every player's sight; and beside it, how long each frame's physics took, where the
## creatures run. Read by the load test ([code]tools/instance_load.mjs[/code]).

## How often the line is said, in seconds.
const EVERY_SECONDS: float = 10.0

var _server: InstanceServer = null
var _began_at: int = 0
var _passes: int = 0
var _total_usec: int = 0
var _worst_usec: int = 0
var _slow: int = 0
var _first_tick: int = -1
var _since: float = 0.0
## Looks taken for every player, and how long each part of them took, by part.
var _looks: int = 0
var _parts: Dictionary = {}
## How long Netfox's rollbacks took, and how many ticks they ran again, this period.
var _rollback_began: int = 0
var _rollback_usec: int = 0
var _rollback_ticks: int = 0


## Watches [param server]: called once its own handlers are connected, so a pass is measured to
## the end of all of them.
func setup(server: InstanceServer) -> void:
	_server = server
	NetworkTime.before_tick_loop.connect(_on_before)
	NetworkTime.after_tick_loop.connect(_on_after)
	NetworkRollback.before_loop.connect(func() -> void: _rollback_began = Time.get_ticks_usec())
	NetworkRollback.after_loop.connect(
		func() -> void: _rollback_usec += Time.get_ticks_usec() - _rollback_began
	)
	NetworkRollback.on_process_tick.connect(func(_tick: int) -> void: _rollback_ticks += 1)


## A look was taken for every player, its parts taking so long: {part: microseconds}. The
## parts: bringing what is seen up to date, gathering what each looks with, the looks, and
## telling each what they found.
func note_look(parts: Dictionary) -> void:
	_looks += 1
	for part: StringName in parts.keys():
		_parts[part] = int(_parts.get(part, 0)) + int(parts[part])


func _exit_tree() -> void:
	if NetworkTime.before_tick_loop.is_connected(_on_before):
		NetworkTime.before_tick_loop.disconnect(_on_before)
		NetworkTime.after_tick_loop.disconnect(_on_after)


func _on_before() -> void:
	_began_at = Time.get_ticks_usec()
	if _first_tick < 0:
		_first_tick = NetworkTime.tick


func _on_after() -> void:
	var took: int = Time.get_ticks_usec() - _began_at
	_passes += 1
	_total_usec += took
	_worst_usec = maxi(_worst_usec, took)
	if float(took) > NetworkTime.ticktime * 1_000_000.0:
		_slow += 1


func _process(delta: float) -> void:
	_since += delta
	if _since < EVERY_SECONDS or _server == null:
		return
	print(_line())
	_since = 0.0
	_passes = 0
	_total_usec = 0
	_worst_usec = 0
	_slow = 0
	_looks = 0
	_parts.clear()
	_rollback_usec = 0
	_rollback_ticks = 0
	_first_tick = NetworkTime.tick


## The line said, for the ten seconds now past.
func _line() -> String:
	var connected: int = 0
	var bots: int = 0
	for player: InstancePlayer in _server.players.values():
		if player.is_connected_now():
			connected += 1
		elif player.bot:
			bots += 1
	var looks: float = maxf(1.0, float(_looks))
	var fields: PackedStringArray = [
		"players=%d" % _server.players.size(),
		"connected=%d" % connected,
		"bots=%d" % bots,
		"seconds=%.1f" % _since,
		"ticks=%d" % (NetworkTime.tick - _first_tick if _first_tick >= 0 else 0),
		"passes=%d" % _passes,
		"pass_ms_mean=%.2f" % (float(_total_usec) / 1000.0 / maxf(1.0, float(_passes))),
		"pass_ms_worst=%.2f" % (float(_worst_usec) / 1000.0),
		"slow=%d" % _slow,
		"fps=%d" % Engine.get_frames_per_second(),
		"physics_ms=%.2f" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0),
		"process_ms=%.2f" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0),
		"rollback_ms=%.2f" % (float(_rollback_usec) / 1000.0 / maxf(1.0, float(_passes))),
		"rollback_ticks=%.1f" % (float(_rollback_ticks) / maxf(1.0, float(_passes))),
		# What it holds, for a long run to see whether it keeps growing.
		"memory_mb=%.1f" % (float(OS.get_static_memory_usage()) / 1048576.0),
		"nodes=%d" % int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	]
	for part: StringName in [&"refresh", &"gather", &"looks", &"tell"]:
		fields.append("%s_ms=%.2f" % [part, float(_parts.get(part, 0)) / 1000.0 / looks])
	return "INSTANCE LOAD " + " ".join(fields)
