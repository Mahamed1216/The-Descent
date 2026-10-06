extends Node
## Captures the hub screen as images.
##
## The project's second interface, at 480x270, with two grids and a safe box
## competing for the width. Cells drawn a pixel out, a stash taller than the
## screen, or a balance behind a grid would all pass every assertion in the
## suite and be obvious in a picture.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_hub.tscn -- --output-dir=<folder>

const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const RARITY_TABLE: String = "res://src/resources/items/catacombs_rarity_table.tres"
const SETTLE_FRAMES: int = 10
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

const STOCK: Array[String] = [
	"iron_sword",
	"bone_dagger",
	"rusted_axe",
	"iron_hammer",
	"knight_helm",
	"knight_cuirass",
	"assassin_hood",
	"assassin_jerkin",
	"pallbearers_cord",
	"bone_lantern",
]

var _output_dir: String = "user://hub_captures"
var _hub: HubScreen = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)

	Profile.reset()
	await _capture("01_empty_stash")

	# A stash worth looking at, in a spread of rarities so the colours can be
	# compared against each other rather than judged one at a time.
	for index in STOCK.size():
		Profile.data.deposit(_rolled(STOCK[index], index % 6))
	Profile.data.credit(1240)
	await _capture("02_stocked_stash")

	# Packed for a run: something in the bag, something banked.
	var entry: CarriedLoadout = _hub.get_entry_loadout()
	entry.bag.place_auto(_rolled("iron_sword", ItemRarity.Tier.RARE))
	entry.bag.place_auto(_rolled("knight_cuirass", ItemRarity.Tier.EPIC))
	entry.safe_box.place_auto(_rolled("pallbearers_cord", ItemRarity.Tier.LEGENDARY))
	await _capture("03_packed_for_a_run")

	# Overloaded, which the weight readout has to say in a colour that reads as
	# trouble rather than as decoration.
	for index in 6:
		entry.bag.place_auto(_rolled("iron_hammer", ItemRarity.Tier.WORN))
	await _capture("04_overpacked")

	# The two things that cost money, and what a refusal looks like.
	Profile.data.stash.clear()
	Profile.data.stash.place_auto(_rolled("pitch_torch", ItemRarity.Tier.COMMON))
	_hub.get_node("%StashView").cell_pressed.emit(Vector2i.ZERO)
	_hub.upgrade_held()
	await _capture("05_torch_upgraded")

	Profile.data.balance = 0
	_hub.insure_held()
	await _capture("06_cannot_afford_it")

	# The quartermaster, with gold to spend and a trophy in hand over the sell box.
	_hub._return_held()
	Profile.data.credit_gold(345)
	Profile.data.stash.clear()
	Profile.data.stash.place_auto(_rolled("rattler_skull", ItemRarity.Tier.COMMON))
	_hub.buy((load(HubScreen.STOCK) as StoreStock).offers[0])
	_hub.get_node("%StashView").cell_pressed.emit(Vector2i.ZERO)
	_hub.refresh()
	await _capture("07_quartermaster")

	# The dyer's tray over a bound, dyed blade in hand (decision 0040).
	_hub._return_held()
	Profile.data.stash.clear()
	var blade: ItemInstance = _rolled("blacksteel_longsword", ItemRarity.Tier.LEGENDARY)
	blade.bound = true
	blade.dye = &"blood_crimson"
	Profile.data.stash.place_auto(blade)
	var plain: ItemInstance = _rolled("iron_sword", ItemRarity.Tier.RARE)
	plain.dye = &"abyss_teal"
	Profile.data.stash.place_auto(plain)
	_hub.get_node("%StashView").cell_pressed.emit(Vector2i.ZERO)
	_hub.refresh()
	await _capture("08_bound_and_dyed")
	_hub.open_dyes()
	await _capture("09_the_dyer")

	# The re-roll bench over the same blade, before and after one re-roll (decision 0045), paid
	# from a balance the capture gives itself.
	_hub.get_node("%Dyes").close()
	Profile.data.credit(20000)
	_hub.open_rerolls()
	await _capture("10_the_reroll_bench")
	var bench: RerollPanel = _hub.get_node("%Rerolls")
	bench.press()
	await _capture("11_reroll_armed")
	bench.press()
	await _capture("12_rerolled")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


## A fully rolled item, so affixes and condition are exercised rather than a bare
## definition being drawn.
func _rolled(id: String, rarity: int) -> ItemInstance:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	return ItemFactory.roll(
		catalogue.find_definition(StringName(id)),
		rarity,
		2,
		catalogue.affixes,
		load(RARITY_TABLE),
		DeterministicRng.new(99).derive("%s:%d" % [id, rarity])
	)


func _capture(label: String) -> void:
	if _hub == null:
		_hub = load(HUB_SCENE).instantiate()
		add_child(_hub)

	_hub.refresh()
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
