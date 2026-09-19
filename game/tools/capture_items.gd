extends Node
## Captures the bag screen and loot on the floor as images.
##
## Following the Phase 2, 3 and 4 precedent, and more necessary here than in any
## of them: this is the project's first interface, and a screen that draws its
## cells one pixel out, writes white text on a light grid or puts the worn column
## off the right edge will pass every assertion in the suite. None of that is
## visible to a test and all of it is obvious in a picture.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_items.tscn -- --output-dir=<folder>

const SANDBOX: String = "res://src/scenes/sandbox/sandbox.tscn"
const SCREEN_SCENE: String = "res://src/scenes/ui/inventory_screen.tscn"
const GROUND_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const URN_SCENE: String = "res://src/scenes/interactables/loot_urn.tscn"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const RARITY_TABLE: String = "res://src/resources/items/catacombs_rarity_table.tres"

const SETTLE_FRAMES: int = 12
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

const WEAPONS: Array[String] = [
	"res://src/resources/items/weapons/iron_sword.tres",
	"res://src/resources/items/weapons/bone_dagger.tres",
	"res://src/resources/items/weapons/rusted_axe.tres",
	"res://src/resources/items/weapons/iron_hammer.tres",
]

const KNIGHT: Array[String] = [
	"res://src/resources/items/armour/knight_helm.tres",
	"res://src/resources/items/armour/knight_cuirass.tres",
	"res://src/resources/items/armour/knight_gauntlets.tres",
	"res://src/resources/items/armour/knight_greaves.tres",
	"res://src/resources/items/armour/knight_sabatons.tres",
	"res://src/resources/items/armour/knight_mantle.tres",
]

var _output_dir: String = "user://item_captures"
var _sandbox: Node = null
var _player: Player = null
var _screen: InventoryScreen = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)

	RunState.start_run(5150)
	_sandbox = load(SANDBOX).instantiate()
	add_child(_sandbox)
	await get_tree().process_frame
	await get_tree().process_frame

	_player = _sandbox.get_node("Player")
	_player.global_position = Vector2(-240.0, 80.0)

	await _capture_world()
	await _capture_screen()

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


## Loot as it is met: on the floor, in the dark, and coming out of an urn.
func _capture_world() -> void:
	var urn: LootUrn = load(URN_SCENE).instantiate()
	_sandbox.add_child(urn)
	urn.global_position = _player.global_position + Vector2(120.0, 0.0)

	# One of every rarity, so the floor colours can be compared against each
	# other rather than judged one at a time.
	for rarity in 6:
		var ground: GroundItem = load(GROUND_SCENE).instantiate()
		ground.setup(_rolled(WEAPONS[rarity % WEAPONS.size()], rarity))
		_sandbox.add_child(ground)
		ground.global_position = (
			_player.global_position + Vector2(-160.0 + float(rarity) * 56.0, 104.0)
		)

	await _capture("01_loot_on_the_floor")

	# The darkness rule applies to loot like anything else: an item in an unlit
	# room has to be found, not spotted across a black screen.
	var torch: Torch = _player.get_node("CarriedTorch")
	torch.lit = false
	await _capture("02_loot_in_the_dark")
	torch.lit = true

	urn.interact(_player)
	await _capture("03_urn_searched_and_scattered")


## The bag itself, in the three states worth looking at.
func _capture_screen() -> void:
	var equipment: Equipment = _player.get_node("Equipment")
	var grid: InventoryGrid = equipment.get_inventory().get_grid()

	_screen = load(SCREEN_SCENE).instantiate()
	add_child(_screen)
	_screen.bind(equipment)
	# The floor does this for real, on toggled. Done by hand here so the captures
	# show the pack rather than the sandbox readout underneath it.
	_screen.toggled.connect(func(open: bool) -> void: _sandbox.get_node("Hud").visible = not open)

	for index in WEAPONS.size():
		grid.place_auto(_rolled(WEAPONS[index], ItemRarity.Tier.UNCOMMON + index))
	_screen.set_open(true)
	await _capture("04_bag_with_a_few_things_in_it")

	# Worn pieces, a set bonus and the weight readout all at once.
	for path in KNIGHT:
		var piece: ItemInstance = _rolled(path, ItemRarity.Tier.RARE)
		equipment.get_loadout().equip(piece.get_slot(), piece)
	equipment.refresh()
	await _capture("05_worn_column_and_set_bonus")

	# Overloaded, which the readout has to say in a colour that reads as trouble.
	for index in 8:
		grid.place_auto(_rolled(KNIGHT[index % KNIGHT.size()], ItemRarity.Tier.WORN))
	equipment.refresh()
	await _capture("06_overloaded")

	_screen.set_open(false)
	await _capture("07_screen_closed_again")


## A fully rolled item, so affixes and condition are exercised rather than a
## bare definition being drawn.
func _rolled(path: String, rarity: int) -> ItemInstance:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	return ItemFactory.roll(
		load(path),
		rarity,
		2,
		catalogue.affixes,
		load(RARITY_TABLE),
		DeterministicRng.new(RunState.run_seed).derive("%s:%d" % [path, rarity])
	)


func _capture(label: String, settle: int = SETTLE_FRAMES) -> void:
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
