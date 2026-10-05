extends Node
## Captures the crucible screen as images (decision 0039): empty, a recipe chosen from its book,
## one known only from pages, an experiment, and what a craft leaves behind.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_crucible.tscn -- --output-dir=<folder>

const SCENE: String = "res://src/scenes/ui/crucible_screen.tscn"
const SETTLE_FRAMES: int = 10
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

var _output_dir: String = "user://crucible_captures"
var _screen: CrucibleScreen = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	Profile.reset()
	Profile.data.balance = 2500
	await _capture("01_nothing_yet")

	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var library: RecipeLibrary = catalogue.library
	for id in [&"blacksteel", &"field_dressing", &"the_gilded_edge"]:
		_give(library.book_for(library.find_recipe(id)))
	for page in [1, 3]:
		_give(library.page_for(library.find_recipe(&"the_hex"), page))
	_give(library.page_for(library.find_recipe(&"kingsbane"), 2))
	for id: StringName in [
		&"blacksteel_shavings",
		&"iron_filings",
		&"whetstone_grit",
		&"saltpetre",
		&"rift_ichor",
		&"witch_hair",
		&"corpse_moss",
		&"tallow_stub",
		&"grave_dust",
		&"sunstone",
		&"star_glass",
	]:
		Profile.data.satchel.add(id, 4)
	_give(catalogue.find_definition(&"void_shard"))
	_give(catalogue.find_definition(&"royal_insignia"))
	_screen.choose_recipe(library.find_recipe(&"blacksteel"))
	await _capture("02_from_the_book")

	_screen.choose_recipe(library.find_recipe(&"the_hex"))
	await _capture("03_from_two_pages")

	_screen.choose_recipe(null)
	_screen.add_ingredient(&"grave_dust")
	_screen.add_ingredient(&"grave_dust")
	_screen.add_ingredient(&"sunstone")
	await _capture("04_an_experiment")

	_screen.choose_recipe(library.find_recipe(&"blacksteel"))
	await _screen.craft()
	await _capture("05_crafted")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


func _give(definition: ItemDefinition) -> void:
	Profile.data.stash.place_auto(ItemInstance.new(definition))


func _capture(label: String) -> void:
	if _screen == null:
		_screen = load(SCENE).instantiate()
		add_child(_screen)
	_screen.queue_redraw()
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
