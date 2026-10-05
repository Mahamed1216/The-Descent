extends Node
## Captures the comparison of two items for the same part of the body, in the camp's stash:
## one held over the other, and the tooltip showing what changes.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_compare.tscn -- --output-dir=<folder>

const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const SETTLE_FRAMES: int = 10
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

## Each pair: the item lying in the stash, and the item picked up and held over it.
const PAIRS: Array[Array] = [
	["knight_helm", "candlewick_hood"],
	["iron_hammer", "cinder_maul"],
	["knight_cuirass", "sentinel_plate"],
]

var _output_dir: String = "user://compare_captures"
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
	_hub = load(HUB_SCENE).instantiate()
	add_child(_hub)
	for index in PAIRS.size():
		Profile.data.stash.clear()
		var lying: ItemInstance = _item(PAIRS[index][0], ItemRarity.Tier.RARE)
		var held: ItemInstance = _item(PAIRS[index][1], ItemRarity.Tier.EPIC)
		Profile.data.stash.place(lying, Vector2i(0, 0))
		Profile.data.stash.place(held, Vector2i(5, 0))
		_hub.refresh()
		var stash: GridView = _hub.get_node("%StashView")
		stash.cell_pressed.emit(Vector2i(5, 0))
		stash.call(&"_set_hovered", Vector2i(0, 0))
		await _capture("%02d_%s_over_%s" % [index + 1, PAIRS[index][1], PAIRS[index][0]])
		_hub.call(&"_return_held")
	get_tree().quit(0)


func _item(id: StringName, rarity: int) -> ItemInstance:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var item: ItemInstance = ItemFactory.roll(
		catalogue.find_definition(id), rarity, 5, [], null, DeterministicRng.new(7)
	)
	item.set_condition(0.9)
	return item


func _capture(label: String) -> void:
	for frame in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
