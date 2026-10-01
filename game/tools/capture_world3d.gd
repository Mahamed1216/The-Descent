extends Node
## Captures the 3D view of a generated floor at each of the darkness rules it must keep,
## and measures the one that matters most.
##
## The 3D picture is drawn from the game's rules but not by them, so a mistake in it can
## show what the rules hide while every rule test still passes. These images are the
## visual half of the evidence, as `capture_darkness` is for the 2D view, and the lit room
## behind a shut door is also measured: the screen where that room's brazier stands is read
## back with the door shut and again with it open.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_world3d.tscn -- --output-dir=<folder> --seed=1234

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const SETTLE_FRAMES: int = 24
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

## How far from a door the player stands when looking at it, in pixels.
const STAND_OFF: float = 150.0

## How far past a door the far room is measured, in pixels: clear of both wall bands.
const BEYOND: float = 128.0

var _output_dir: String = "user://world3d_captures"
var _seed: int = 1234
var _level: Node = null
var _player: Player = null
var _plan: FloorPlan = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--seed="):
			_seed = argument.trim_prefix("--seed=").to_int()
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	RunState.start_run(_seed)
	_level = load(FLOOR_SCENE).instantiate()
	add_child(_level)
	await _settle()
	_player = _level.get_node("Player")
	_plan = _level.get("_plan")
	if WorldView.find(_level) == null:
		push_error("the floor is not drawn in 3D; nothing to capture")
		get_tree().quit(1)
		return

	await _capture("01_entrance")
	await _lit_room_behind_a_door()
	await _pit()
	await _stand_at(_plan.extraction_position + Vector2(0.0, 120.0), Vector2.UP)
	await _capture("06_extraction")
	if _plan.descent_index != -1:
		# At the top step: from further off, the lip of the well keeps a torch off the steps.
		await _stand_at(_plan.descent_position + Vector2(0.0, 24.0), Vector2.UP)
		await _capture("07_descent")
	await _creature_in_torchlight()
	await _furniture()
	await _candles()
	await _shield()
	await _menu()
	await _modelled_furniture()
	get_tree().quit(0)


## The first of each piece of furniture modelled since the first set, standing back from it,
## and what hangs on the walls: a banner and a corridor's sconce.
func _modelled_furniture() -> void:
	var built: FloorBuilder.Built = _level.get("_built")
	if not _player.get_torch().lit:
		_player.toggle_torch()
	var shot: int = 18
	for id: StringName in [&"armour_stand", &"bone_shelf", &"weapon_table"]:
		for container in built.containers:
			if container.definition.id == id:
				await _stand_at(container.global_position + Vector2(0.0, 96.0), Vector2.UP)
				await _capture("%d_%s" % [shot, id])
				shot += 1
				break
	for prop in built.props:
		if prop.region_rect == Rect2(PropPainter.region_of(&"banner")):
			await _stand_at(prop.global_position + Vector2(0.0, 110.0), Vector2.UP)
			await _capture("%d_banner" % shot)
			shot += 1
			break
	for torch in built.torches:
		if torch is WallSconce:
			await _stand_at(torch.global_position + Vector2(0.0, 80.0), Vector2.UP)
			await _capture("%d_sconce" % shot)
			return


## The menu Escape opens, and the question abandoning asks.
func _menu() -> void:
	var menu: RunMenu = _level.get_node("RunMenuLayer/RunMenu")
	menu.open()
	await _settle()
	await _capture("16_run_menu")
	menu.choose(RunMenu.Entry.ABANDON)
	await _settle()
	await _capture("17_abandon_asks_first")
	menu.close()


## A shield in the off hand, carried and then raised to guard, with a lantern strapped on
## to see by: the torch has no hand to be held in beside a shield.
func _shield() -> void:
	var equipment: Equipment = _player.get_node("Equipment")
	var loadout: Loadout = equipment.get_loadout()
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var kept: ItemInstance = loadout.equip(
		ItemSlot.Slot.OFFHAND, ItemInstance.new(catalogue.find_definition(&"grave_shield"))
	)
	loadout.equip(ItemSlot.Slot.LIGHT, ItemInstance.new(catalogue.find_definition(&"bone_lantern")))
	equipment.refresh()
	if not _player.get_torch().lit:
		_player.toggle_torch()
	await _stand_at(_plan.entrance_position, Vector2.DOWN)
	await _capture("13_shield_carried")
	Input.action_press("block")
	await _settle()
	await _capture("14_shield_raised")
	_player.facing = Facing.Direction.EAST
	await _settle()
	await _capture("15_shield_raised_east")
	Input.action_release("block")
	loadout.unequip(ItemSlot.Slot.LIGHT)
	loadout.equip(ItemSlot.Slot.OFFHAND, kept)
	equipment.refresh()


## A piece of searchable furniture, before and after it is searched.
func _furniture() -> void:
	var built: FloorBuilder.Built = _level.get("_built")
	for container in built.containers:
		if container.definition.verb != "Search":
			continue
		await _stand_at(container.global_position + Vector2(0.0, 90.0), Vector2.UP)
		await _capture("09_%s_to_search" % container.definition.id)
		container.interact(_player)
		await _settle()
		await _capture("10_%s_searched" % container.definition.id)
		return


## Candles the player lights with their own flame: the first of each kind on the floor,
## a candelabrum and the candles standing on the flagstones.
func _candles() -> void:
	var built: FloorBuilder.Built = _level.get("_built")
	if built.lightables.is_empty():
		print("no candles on this floor")
		return
	var seen: Array[StringName] = []
	for candles in built.lightables:
		var kind: StringName = candles.definition.id
		if seen.has(kind):
			continue
		seen.append(kind)
		await _stand_at(candles.global_position + Vector2(0.0, 80.0), Vector2.UP)
		await _capture("11_%s_unlit" % kind)
		candles.interact(_player)
		_player.toggle_torch()
		await _settle()
		await _capture("12_%s_lit_torch_out" % kind)
		_player.toggle_torch()


## A shut door with a lit room behind it, then the same door open. The room must be black
## until the door opens, and is measured as well as captured: the screen is read back
## where the far room's floor shows, just past the doorway.
func _lit_room_behind_a_door() -> void:
	var built: FloorBuilder.Built = _level.get("_built")
	for index in _plan.doors.size():
		var opening: FloorPlan.Doorway = _plan.doors[index]
		if opening.locked or _plan.rooms[opening.room_b].lights.is_empty():
			continue
		var door: Door = built.doors[index]
		var into_far: Vector2 = Vector2(RoomSide.offset(opening.side_from_a))
		await _stand_at(door.global_position - into_far * STAND_OFF, into_far)
		var beyond: Vector2 = door.global_position + into_far * BEYOND
		var shut: float = _brightness_at(beyond)
		await _capture("02_lit_room_behind_a_shut_door")
		door.closed = false
		await _settle()
		var open: float = _brightness_at(beyond)
		await _capture("03_the_door_opened")
		print("the far room past the doorway: %.4f shut, %.4f open" % [shut, open])
		_player.toggle_torch()
		door.closed = true
		await _settle()
		await _capture("04_torch_out_door_shut")
		_player.toggle_torch()
		return
	print("no unlocked door onto a lit room on this floor")


func _pit() -> void:
	for room in _plan.rooms:
		if room.definition.pit_rects.is_empty():
			continue
		var pit: Rect2 = room.definition.pit_rects[0]
		var middle: Vector2 = _plan.cell_origin(room.cell) + pit.get_center()
		await _stand_at(middle + Vector2(0.0, pit.size.y * 0.5 + 64.0), Vector2.UP)
		await _capture("05_pit")
		return


func _creature_in_torchlight() -> void:
	var built: FloorBuilder.Built = _level.get("_built")
	if built.enemies.is_empty():
		return
	var enemy: Enemy = built.enemies[0]
	await _stand_at(enemy.global_position + Vector2(0.0, 110.0), Vector2.UP)
	# Wounded, so its bar shows over it.
	enemy.get_combatant().get_health().apply(DamagePacket.new(6.0, DamageType.Kind.SLASH))
	await _settle()
	await _capture("08_creature_in_torchlight")
	# Locked on to it and stepped back and aside: still facing it, with the brackets round
	# it. Not far aside: the corridor it stands in is narrow.
	var lock: LockOn = _player.get_node("LockOn")
	if lock.toggle():
		_player.global_position += Vector2(22.0, 46.0)
		await _settle()
		await _capture("08b_locked_on")
		lock.release()


func _stand_at(where: Vector2, facing: Vector2) -> void:
	_player.global_position = where
	_player.facing = Facing.from_vector(facing, _player.facing)
	await _settle()


## The mean brightness of the screen round where [param point] on the floor shows, from
## 0 for black to 1 for white.
func _brightness_at(point: Vector2) -> float:
	var screen: Vector2 = WorldView.to_screen(_level, point)
	var image: Image = get_viewport().get_texture().get_image()
	var scale: float = float(image.get_width()) / get_viewport().get_visible_rect().size.x
	var centre: Vector2i = Vector2i((screen * scale).round())
	var total: float = 0.0
	var counted: int = 0
	for y in range(-6, 7):
		for x in range(-6, 7):
			var at: Vector2i = centre + Vector2i(x, y)
			if at.x < 0 or at.y < 0 or at.x >= image.get_width() or at.y >= image.get_height():
				continue
			total += image.get_pixelv(at).get_luminance()
			counted += 1
	return total / float(maxi(1, counted))


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
