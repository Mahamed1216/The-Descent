extends Node
## Plays a run against a real server, through the game's own code, to prove the wiring end to
## end: signing in, starting a run, a floor declaring itself, urns and gold opened through the
## server, extracting, and the stash and gold read back. Decision 0036.
##
## Needs a server and its database running (services/game-api) and DESCENT_API_URL set. The
## server's entry rule needs a recorded holding for the account, so it runs in two phases with
## the holding recorded between them:
##   DESCENT_API_URL=http://127.0.0.1:8080 Godot --headless --path game \
##       res://tools/online_smoke.tscn -- --phase=register
##   (record a holding for the printed account)
##   DESCENT_API_URL=http://127.0.0.1:8080 Godot --headless --path game \
##       res://tools/online_smoke.tscn -- --phase=run

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const URNS_OPENED: int = 12

var _phase: String = "register"


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--phase="):
			_phase = argument.trim_prefix("--phase=")
	_run()


func _run() -> void:
	if not await Online.ensure_signed_in():
		_fail("could not sign in")
		return
	print("ACCOUNT=%s" % GameApi.account_id)
	if _phase == "register":
		get_tree().quit(0)
		return
	var failure: String = await _play()
	if failure.is_empty():
		failure = await _check_contracts()
	if not failure.is_empty():
		_fail(failure)
		return
	print("SMOKE PASS")
	get_tree().quit(0)


## Plays one run and checks what came home, answering why it failed, or nothing.
func _play() -> String:
	if not await Online.pull_stash(Profile.data):
		return "could not read the stash"
	var stash_before: int = Profile.data.stash.get_count()
	var gold_before: int = Profile.data.gold
	print("stash before: %d items, %d gold" % [stash_before, gold_before])

	var seed_value: int = await Online.start_run([])
	if seed_value < 0:
		return "the server refused the run"
	RunState.start_run(seed_value)
	print("run %s, layout seed %d" % [Online.run_id, seed_value])

	var level: Node2D = (load(FLOOR_SCENE) as PackedScene).instantiate()
	add_child(level)
	for frame in 600:
		if Online.is_floor_declared(1):
			break
		await get_tree().process_frame
	if not Online.is_floor_declared(1):
		return "the floor was never declared"
	print("floor declared")

	var player: Node = level.get_node("Player")
	var built: FloorBuilder.Built = level.get("_built")
	var found: int = await _open_urns(level, player, built)
	var gold_taken: int = await _take_gold(player, built)

	await level.call(&"_settle", RunOutcome.Kind.EXTRACTED)
	return await _check_home(stash_before, gold_before, found, gold_taken)


## Reads the stash back after extracting and checks the run's takings arrived.
func _check_home(stash_before: int, gold_before: int, found: int, gold_taken: int) -> String:
	if not await Online.pull_stash(Profile.data):
		return "could not read the stash after extracting"
	var stash_after: int = Profile.data.stash.get_count()
	print("stash after: %d items, %d gold" % [stash_after, Profile.data.gold])
	if stash_after - stash_before != found:
		return "%d items came home but %d were found" % [stash_after - stash_before, found]
	# The server banks every coin a claim yielded, the gold an urn scattered as well as the
	# piles taken, as it banks every item a claim made: what was claimed was carried.
	if Profile.data.gold - gold_before < gold_taken:
		return "%d gold came home but %d was taken" % [Profile.data.gold - gold_before, gold_taken]
	return ""


## Reads the contract board after the run, and collects whatever the run finished.
func _check_contracts() -> String:
	var body: Dictionary = await Online.fetch_contracts()
	if body.is_empty():
		return "could not read the contract board"
	var entries: Array[ContractEntry] = ContractEntry.list_from(body.get("daily", {}))
	entries.append_array(ContractEntry.list_from(body.get("weekly", {})))
	if entries.size() != 8:
		return "the board showed %d contracts, not 8" % entries.size()
	for entry in entries:
		print("  %-22s %-8s %s" % [entry.title, entry.progress_text(), entry.reward_text()])
		if entry.is_collectable():
			var paid: GameApi.Response = await Online.collect_contract(entry.id, entry.period)
			print("    collected: %d %s" % [paid.status, paid.error_code()])
	print("tokens: %s" % str(body.get("tokens", {})))
	return ""


func _open_urns(level: Node, player: Node, built: FloorBuilder.Built) -> int:
	var opened: int = 0
	for urn in built.urns.slice(0, URNS_OPENED):
		urn.interact(player)
		for frame in 120:
			if urn.is_searched():
				break
			await get_tree().process_frame
		opened += 1
	await _settle_frames()
	var found: int = 0
	for child in level.get_node("Geometry").get_children():
		if child is GroundItem:
			found += 1
	print("opened %d urns through the server, %d items on the floor" % [opened, found])
	return found


func _take_gold(player: Node, built: FloorBuilder.Built) -> int:
	var gold_taken: int = 0
	for pile in built.gold_piles.slice(0, 2):
		var before: int = RunState.carried.gold
		pile.interact(player)
		for frame in 120:
			if RunState.carried.gold != before:
				break
			await get_tree().process_frame
		gold_taken += RunState.carried.gold - before
	print("took %d gold from piles" % gold_taken)
	return gold_taken


func _settle_frames() -> void:
	for frame in 30:
		await get_tree().process_frame


func _fail(why: String) -> void:
	print("SMOKE FAIL: %s" % why)
	get_tree().quit(1)
