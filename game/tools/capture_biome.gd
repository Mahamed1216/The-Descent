extends Node
## Captures a biome in 3D: a floor of it, its creatures built in code standing, walking and
## dead in torchlight, its own trap before and after it fires, and the loot its creatures give
## up lying on the floor. Everything is read from the biome's own config, so any biome on the
## ladder can be captured.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_biome.tscn -- --output-dir=<folder> --floor=4 --seed=1234

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const GROUND_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const SETTLE_FRAMES: int = 24
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

## Where each of the biome's creatures stands from the player, in its order on the config.
const PLACES: Array[Vector2] = [
	Vector2(-170.0, -60.0), Vector2(-50.0, -100.0), Vector2(110.0, -70.0)
]

## How many kinds of loot are laid out.
const LOOT_SHOWN: int = 5

var _output_dir: String = "user://biome_captures"
var _seed: int = 1234
var _floor: int = 4
var _level: Node = null
var _player: Player = null
var _plan: FloorPlan = null
var _shown: Array[Enemy] = []


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--seed="):
			_seed = argument.trim_prefix("--seed=").to_int()
		elif argument.begins_with("--floor="):
			_floor = maxi(1, argument.trim_prefix("--floor=").to_int())
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	RunState.start_run(_seed)
	for floor in _floor - 1:
		RunState.descend()
	_level = load(FLOOR_SCENE).instantiate()
	add_child(_level)
	await _settle()
	_player = _level.get_node("Player")
	_plan = _level.get("_plan")
	var config: FloorConfig = _level.get("config")
	if WorldView.find(_level) == null:
		push_error("the floor is not drawn in 3D; nothing to capture")
		get_tree().quit(1)
		return
	# Nothing of the floor's own may wander in front of the camera.
	var built: FloorBuilder.Built = _level.get("_built")
	for enemy in built.enemies:
		enemy.queue_free()
	await _settle()
	await _capture("01_arriving")

	var at: Vector2 = _plan.entrance_position
	for index in mini(config.creatures.size(), PLACES.size()):
		var creature: EnemyDefinition = config.creatures[index]
		_shown.append_array(_spawn(creature, at + PLACES[index], creature.pack_size))
	await _stand_at(at, Vector2.UP)
	await _capture("02_creatures")
	await _capture_close("02b_close", at + Vector2(-30.0, -70.0))
	# Walking towards the player, so the legs are seen moving; a creature on the ceiling
	# stays there.
	for enemy in _shown:
		if enemy.is_hanging():
			continue
		enemy.state = Enemy.State.CHASE
		enemy.velocity = Vector2(0.0, 90.0)
		enemy.set_facing(Vector2.DOWN)
	for frame in 9:
		await _settle()
	await _capture("03_walking")
	await _capture_close("03b_close", at + Vector2(-30.0, -70.0))
	for enemy in _shown:
		enemy.lift = 0.0
		enemy.state = Enemy.State.DEAD
		enemy.velocity = Vector2.ZERO
	await _settle()
	await _settle()
	await _capture("04_dead")
	await _capture_close("04b_close", at + Vector2(-30.0, -70.0))
	for enemy in _shown:
		enemy.queue_free()
	_shown.clear()

	await _trap_and_loot(config, at)
	await _bolt_in_flight(config, at)
	await _aftermath()
	await _climb()
	get_tree().quit(0)


## Whatever fire was left burning on the floor, a moment after it was left.
func _aftermath() -> void:
	for frame in 30:
		await get_tree().physics_frame
	if _player.get_parent().find_children("*", "FirePatch", false, false).is_empty():
		return
	await _capture("08_fire_left_burning")


## The floor's first way to climb, if it has one: its near end, and a delver half way along it.
func _climb() -> void:
	var built: FloorBuilder.Built = _level.get("_built")
	if built.climbs.is_empty():
		return
	var near: ClimbEnd = built.climbs[0]
	var toward: Vector2 = (near.other_end - near.global_position).normalized()
	await _stand_at(near.global_position - toward * 40.0, toward)
	await _capture("09_a_way_to_climb")
	near.interact(_player)
	var half: float = Crossing.seconds_for(near.global_position, near.other_end) * 0.5
	for frame in int(half * 60.0):
		await get_tree().physics_frame
	await _capture("10_climbing")
	await _capture_close("10b_close", _player.global_position)


## A bolt crossing in front of the player, for a biome with a creature that shoots.
func _bolt_in_flight(config: FloorConfig, at: Vector2) -> void:
	for creature in config.creatures:
		if creature.attack == null or not creature.attack.is_loosed():
			continue
		var packet: DamagePacket = creature.attack.make_packet(at)
		Bolt.loose(
			_player.get_parent(),
			at + Vector2(-260.0, -60.0),
			Vector2(1.0, 0.15),
			700.0,
			600.0,
			packet,
			creature.attack.projectile_look
		)
		# Caught about a third of the way across, before it reaches the player.
		await get_tree().physics_frame
		await get_tree().physics_frame
		for frame in 6:
			await get_tree().physics_frame
		await _capture("07_bolt_in_flight")
		await _capture_close("07b_close", at + Vector2(-160.0, -50.0))
		return


## Lays the biome's own trap and the loot of its creatures out beside the player, and fires
## the trap.
func _trap_and_loot(config: FloorConfig, at: Vector2) -> void:
	var trap: Trap = null
	if not config.traps.is_empty():
		trap = config.traps[0].instantiate()
		_player.get_parent().add_child(trap)
		trap.global_position = at + Vector2(-110.0, -90.0)
	var laid: Array[StringName] = []
	for creature in config.creatures:
		if creature.loot_table == null:
			continue
		for entry in creature.loot_table.entries:
			if laid.size() >= LOOT_SHOWN or entry == null or entry.definition == null:
				continue
			if laid.has(entry.definition.id):
				continue
			var item: GroundItem = load(GROUND_SCENE).instantiate()
			item.setup(ItemInstance.new(entry.definition))
			_player.get_parent().add_child(item)
			item.global_position = at + Vector2(40.0 + 44.0 * float(laid.size()), -80.0)
			laid.append(entry.definition.id)
	await _stand_at(at, Vector2.UP)
	await _capture("05_trap_ready_and_loot")
	await _capture_close("05b_close", at + Vector2(0.0, -85.0))
	if trap != null:
		trap.spring(null)
		await _settle()
		await _capture("06_trap_fired")


## Spawns [param count] of [param creature] round [param where], standing still.
func _spawn(creature: EnemyDefinition, where: Vector2, count: int) -> Array[Enemy]:
	var made: Array[Enemy] = []
	var parent: Node = _player.get_parent()
	for index in count:
		var enemy: Enemy = load(ENEMY_SCENE).instantiate()
		enemy.definition = creature
		parent.add_child(enemy)
		enemy.global_position = where + FloorBuilder._pack_offset(index, count) * 1.6
		enemy.set_facing(Vector2.DOWN)
		enemy.set_physics_process(false)
		made.append(enemy)
	return made


func _stand_at(where: Vector2, facing: Vector2) -> void:
	_player.global_position = where
	_player.facing = Facing.from_vector(facing, _player.facing)
	await _settle()


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)


## Saves the screen round where [param point] on the floor shows, twice as large.
func _capture_close(label: String, point: Vector2) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var scale: float = float(image.get_width()) / get_viewport().get_visible_rect().size.x
	var centre: Vector2i = Vector2i((WorldView.to_screen(_level, point) * scale).round())
	var size: Vector2i = Vector2i(640, 360)
	var corner: Vector2i = (centre - size / 2).clamp(Vector2i.ZERO, image.get_size() - size)
	var close: Image = image.get_region(Rect2i(corner, size))
	close.resize(size.x * 2, size.y * 2, Image.INTERPOLATE_NEAREST)
	close.save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
