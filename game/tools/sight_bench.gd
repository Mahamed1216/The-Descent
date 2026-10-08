extends Node
## How long a look takes on an instance server's floor, with nothing else running (decision 0059):
##   Godot --headless --path game res://tools/sight_bench.tscn -- [--players=18] [--rounds=60]
##
## Builds the first floor of the smoke's seed, lit, stands that many players about its entrances
## with their torches lit, and takes every player's look for so many rounds, walking each a little
## between rounds as the load test's players walk. Says how long a round took, on the main thread
## and on every core, and how long one look took on average.

var _players: int = 18
var _rounds: int = 60


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--players="):
			_players = maxi(1, argument.get_slice("=", 1).to_int())
		elif argument.begins_with("--rounds="):
			_rounds = maxi(1, argument.get_slice("=", 1).to_int())
	_run.call_deferred()


func _run() -> void:
	var built: InstanceFloor = InstanceFloor.new()
	add_child(built)
	var problem: String = built.build(4242, 1, 0, true, InstanceServer.ENTRANCES)
	if not problem.is_empty():
		printerr(problem)
		get_tree().quit(1)
		return
	var eyes: VisionProfile = load(InstanceServer.VISION) as VisionProfile
	var ledgers: Array[SightLedger] = []
	var places: Array[Vector2] = []
	var torches: Array[LightSource] = []
	for index in _players:
		ledgers.append(SightLedger.new())
		var gate: Vector2 = built.entrances[index % built.entrances.size()]
		places.append(gate + Vector2.from_angle(TAU * float(index) / 3.0) * 72.0)
		var torch: LightSource = LightSource.new(places[index], 230.0)
		torches.append(torch)
	var lights: Array[LightSource] = built.visibility.get_lights().duplicate()
	lights.append_array(torches)
	built.things.refresh()
	for threaded: bool in [false, true]:
		var began: int = Time.get_ticks_usec()
		for round in _rounds:
			_round(built, eyes, ledgers, places, torches, lights, round, threaded)
		var took: float = float(Time.get_ticks_usec() - began) / 1000.0
		print(
			(
				"SIGHT BENCH players=%d rounds=%d %s round_ms=%.2f look_ms=%.3f"
				% [
					_players,
					_rounds,
					"threaded" if threaded else "main",
					took / float(_rounds),
					took / float(_rounds * _players),
				]
			)
		)
	get_tree().quit(0)


func _round(
	built: InstanceFloor,
	eyes: VisionProfile,
	ledgers: Array[SightLedger],
	places: Array[Vector2],
	torches: Array[LightSource],
	lights: Array[LightSource],
	round: int,
	threaded: bool
) -> void:
	var glances: Array[SightLedger.Glance] = []
	for index in ledgers.size():
		# A step a round, round a small square, as the load test's players walk.
		places[index] += Vector2.from_angle(PI * 0.5 * float((round / 10) % 4)) * 8.0
		torches[index].position = places[index]
		var glance: SightLedger.Glance = SightLedger.Glance.new()
		glance.origin = places[index]
		glance.profile = eyes
		glance.segments = built.visibility.get_segments()
		glance.lights = lights
		glance.walls_version = built.visibility.get_walls_version()
		glance.ground = built.ground
		glance.things = built.things.things
		glance.remember = round % 4 == 0
		glances.append(glance)
	if not threaded:
		for index in ledgers.size():
			ledgers[index].look_with(glances[index])
		return
	var task: int = WorkerThreadPool.add_group_task(
		func(index: int) -> void: ledgers[index].look_with(glances[index]), ledgers.size()
	)
	WorkerThreadPool.wait_for_group_task_completion(task)
