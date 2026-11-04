extends Node
## Captures what the game says to the player: the prompt, the message line, the
## names over loot, the torch in the hand, the map, an item's description, and the
## first lessons told to a new player.
##
## Every one of these is judged by eye. A prompt can name the right action and sit
## under the health bar, a label can be correct and unreadable on lit stone, and a
## map can hold only what was seen and still be drawn a pixel wide. None of that
## fails a test.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_interface.tscn -- --output-dir=<folder> --seed=1234

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const GROUND_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const SETTLE_FRAMES: int = 20
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

## How many rooms along the way to the exit are walked through before the map is
## captured, so it shows a floor partly explored rather than one room.
const ROOMS_WALKED: int = 5

var _output_dir: String = "user://interface_captures"
var _seed: int = 1234
var _floor: Node = null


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
	_floor = load(FLOOR_SCENE).instantiate()
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame

	var player: Player = _floor.get_node("%Player")
	var plan: FloorPlan = _floor.get("_plan")
	var built: FloorBuilder.Built = _floor.get("_built")

	# The torch in the hand, from the front, from behind and side on both ways, the
	# last two because west is east mirrored and so are the fingers round the handle.
	player.facing = Facing.Direction.SOUTH
	await _capture("01_torch_in_hand")
	player.facing = Facing.Direction.NORTH
	await _capture("02_torch_facing_away")
	player.facing = Facing.Direction.EAST
	await _capture("02b_torch_facing_east")
	player.facing = Facing.Direction.WEST
	await _capture("02c_torch_facing_west")
	player.facing = Facing.Direction.SOUTH

	# A body's worth of loot a tile apart, so the names have to stack.
	var ring: Array[Vector2] = [Vector2(40, 8), Vector2(8, 40), Vector2(-36, 12)]
	var loot: Array[String] = [
		"res://src/resources/items/weapons/iron_sword.tres",
		"res://src/resources/items/armour/pallbearers_cord.tres",
		"res://src/resources/items/armour/knight_helm.tres",
	]
	var rarities: Array[int] = [ItemRarity.Tier.COMMON, ItemRarity.Tier.RARE, ItemRarity.Tier.EPIC]
	var drops: Array[GroundItem] = []
	for index in loot.size():
		var item: ItemInstance = ItemInstance.new(load(loot[index]))
		item.rarity = rarities[index]
		var ground: GroundItem = load(GROUND_SCENE).instantiate()
		ground.setup(item)
		_floor.get_node("%Geometry").add_child(ground)
		ground.global_position = player.global_position + ring[index]
		drops.append(ground)
	await _capture("03_loot_with_names")
	for ground in drops:
		ground.queue_free()

	# A door, and a locked one tried without its key.
	if not built.doors.is_empty():
		_face(player, built.doors[0])
		await _capture("04_prompt_at_a_door")
	for door in built.doors:
		if door.locked:
			_face(player, door)
			for _frame in 6:
				await get_tree().physics_frame
			player.interact()
			await _capture("05_locked_door_answers")
			break

	# Walk the route a little way so the map has something to show, then open it.
	var route: Array[int] = _route_towards_exit(plan)
	for index in mini(ROOMS_WALKED, route.size()):
		var room: FloorPlan.PlacedRoom = plan.rooms[route[index]]
		for door in built.doors:
			door.closed = false
		player.global_position = plan.cell_origin(room.cell) + Vector2(plan.cell_size) * 0.5
		for _frame in 6:
			await get_tree().process_frame
	var map: MapScreen = _floor.get_node("%Map")
	map.set_open(true)
	await _capture("06_map")
	map.set_open(false)

	# Gold and a crate beside the player, then the crate broken open, then a climb.
	player.global_position = plan.entrance_position
	player.facing = Facing.Direction.SOUTH
	var pile: GoldPile = load("res://src/scenes/items/gold_pile.tscn").instantiate()
	pile.setup(34)
	_floor.get_node("%Geometry").add_child(pile)
	pile.global_position = player.global_position + Vector2(-44.0, 30.0)
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = load("res://src/resources/props/crate.tres")
	placement.position = player.global_position + Vector2(64.0, 20.0)
	var crate: LootCrate = load("res://src/scenes/interactables/loot_crate.tscn").instantiate()
	crate.position = placement.position
	crate.setup(placement, LitTexture.load_from(PropPainter.ATLAS))
	_floor.get_node("%Geometry").add_child(crate)
	await _capture("08_gold_and_a_crate")
	crate.take_blow(DamagePacket.new(crate.definition.toughness, DamageType.Kind.BLUNT, 0.0))
	await _capture("09_crate_broken_open")

	var rope: ItemInstance = ItemInstance.new(
		load("res://src/resources/items/supplies/climbing_rope.tres")
	)
	player.get_node("Equipment").try_pick_up(rope)
	player.get_supplies().start_climbing()
	for _step in 150:
		player.get_supplies().process_climb(Vector2.ZERO, 1.0 / 60.0)
	await _capture("10_climbing_out")
	player.get_supplies().stop_climbing("")

	# An item's description in the pack.
	var screen: InventoryScreen = _floor.get_node("%InventoryScreen")
	var equipment: Equipment = player.get_node("Equipment")
	var cuirass: ItemInstance = ItemInstance.new(
		load("res://src/resources/items/armour/knight_cuirass.tres")
	)
	cuirass.rarity = ItemRarity.Tier.RARE
	cuirass.set_condition(0.82)
	equipment.get_inventory().get_grid().place(cuirass, Vector2i(3, 1))
	screen.set_open(true)
	var view: GridView = screen.get_node("%GridView")
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(3.5, 1.5) * float(GridView.CELL_SIZE)
	view._gui_input(motion)
	screen.set_process(false)
	screen._update_tooltip()
	await _capture("07_item_description")
	screen.set_process(true)
	screen.set_open(false)

	await _capture_lessons(player, built)
	await _capture_bow(player)
	await _capture_focus(player)
	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


## A bow in hand and arrows in the pack (decision 0070): the count beside the belt, and each
## bundle's count in its cell.
func _capture_bow(player: Player) -> void:
	var equipment: Equipment = player.get_node("Equipment")
	var bow: ItemInstance = ItemInstance.new(
		load("res://src/resources/items/weapons/hunting_bow.tres")
	)
	equipment.get_loadout().equip(ItemSlot.Slot.WEAPON, bow)
	var arrows: AmmoItem = load("res://src/resources/items/ammo/arrows.tres") as AmmoItem
	equipment.get_inventory().try_add(Quiver.fallen(arrows, 20))
	equipment.get_inventory().try_add(Quiver.fallen(arrows, 7))
	await _capture("13_a_bow_and_its_arrows")
	var screen: InventoryScreen = _floor.get_node("%InventoryScreen")
	screen.set_open(true)
	await _capture("14_arrows_in_the_pack")
	screen.set_open(false)


## A focus in hand (decision 0071): the mana bar under stamina, the spell chosen beside the belt,
## and a wisp of light thrown ahead.
func _capture_focus(player: Player) -> void:
	var equipment: Equipment = player.get_node("Equipment")
	var staff: ItemInstance = ItemInstance.new(
		load("res://src/resources/items/weapons/ash_staff.tres")
	)
	equipment.get_loadout().equip(ItemSlot.Slot.WEAPON, staff)
	# Drawn as the Mystic's own body, in a look (decision 0072): plum cloth, bronze metal.
	player.body = CharacterModels.body_of(&"mystic")
	player.look = CharacterLook.from_dictionary({"cloth": 7, "metal": 3})
	player.spellcasting.mana.set_capacity(100.0)
	player.spellcasting.mana.try_spend(35.0)
	await _capture("15_a_focus_and_its_mana")
	player.spellcasting.choose(1)
	player.spellcasting.begin()
	for frame in 12:
		await get_tree().physics_frame
	await _capture("16_casting")
	for frame in 38:
		await get_tree().physics_frame
	await _capture("16_wisp_light")


## The first lessons (decision 0060), as a new player meets them: the torch's on arriving, and a
## door's when the use key's prompt first names one. Told from a fresh book, whatever this
## machine's settings have told before.
func _capture_lessons(player: Player, built: FloorBuilder.Built) -> void:
	var hud: RunHud = _floor.get_node("%RunHud")
	var hints: HintWatch = _floor.get_node("Hints")
	hud.set("_banner_left", 0.0)
	hints.book = HintBook.new()
	player.global_position = (_floor.get("_plan") as FloorPlan).entrance_position
	player.facing = Facing.Direction.SOUTH
	hints.begin()
	await _capture("11_first_lesson_torch")
	if built.doors.is_empty():
		return
	hints.book = HintBook.new()
	_face(player, built.doors[0])
	for _frame in 30:
		await get_tree().physics_frame
	await _capture("12_first_lesson_door")


## Stands [param player] just inside the room in front of [param door], facing it.
func _face(player: Player, door: Door) -> void:
	var into: Vector2 = Vector2.RIGHT
	var facing: Facing.Direction = Facing.Direction.EAST
	match door.side:
		RoomSide.Side.NORTH:
			into = Vector2.UP
			facing = Facing.Direction.NORTH
		RoomSide.Side.SOUTH:
			into = Vector2.DOWN
			facing = Facing.Direction.SOUTH
		RoomSide.Side.WEST:
			into = Vector2.LEFT
			facing = Facing.Direction.WEST
	player.global_position = door.global_position - into * 76.0
	player.facing = facing


## Rooms from the entrance towards the exit, by breadth first search.
func _route_towards_exit(plan: FloorPlan) -> Array[int]:
	var previous: Dictionary = {plan.entrance_index: -1}
	var queue: Array[int] = [plan.entrance_index]
	while not queue.is_empty():
		var current: int = queue.pop_front()
		if current == plan.extraction_index:
			break
		for door in plan.doors_of(current):
			var next: int = door.other(current)
			if not previous.has(next):
				previous[next] = current
				queue.append(next)

	var route: Array[int] = []
	var step: int = plan.extraction_index
	while step != -1 and previous.has(step):
		route.push_front(step)
		step = previous[step]
	return route


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
