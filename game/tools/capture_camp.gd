extends Node
## Captures making a character in the camp (decision 0069): the classes offered on a first visit,
## each dressed on its own body and one in a look kept by name (decision 0072),
## the camp after a character fell, and the camp once one is made, its kit in the stash.
##
## Judged by eye: whether a card's numbers and kit fit it, whether the classes still to come read
## as coming, whether the line about the fallen is said. None of that fails a test.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_camp.tscn -- --output-dir=<folder>

const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const SETTLE_FRAMES: int = 10
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

var _output_dir: String = "user://camp_captures"


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	SceneRouter.enabled = false

	# A first visit: nobody yet.
	Profile.reset()
	var hub: HubScreen = await _open()
	await _capture("01_choose_a_class")
	var panel: CharacterPanel = hub.get_node("CharacterPanel")
	panel.step(1)
	await _capture("02_the_ranger_chosen")

	# Dressed on the class's own body (decision 0072): as painted, in a look, and one kept.
	for id: StringName in [&"mystic", &"assassin", &"knight"]:
		panel.step(1)
		panel.dress()
		await _capture("02_dress_%s" % id)
		panel.handle(_pressed(&"ui_cancel"))
	panel.step(-3)
	panel.dress()
	var stage: LookStage = panel.get_look_stage()
	stage.change(3)
	stage.step_row(1)
	stage.change(1)
	stage.step_row(1)
	stage.change(3)
	await _capture("02_ranger_in_a_look")
	await stage.save_as("Woad and Bronze")
	stage.step_row(LookStage.Row.SAVED - LookStage.Row.METAL)
	await _capture("02_a_look_kept")
	panel.handle(_pressed(&"ui_cancel"))
	hub.queue_free()

	# A character fell: the camp says so.
	Profile.reset()
	Profile.data.make_character(ClassRoster.shipped().find(&"knight"), 0)
	Profile.data.end_character(10)
	hub = await _open()
	await _capture("03_after_a_death")

	# Made: the kit in the stash, ready to pack.
	panel = hub.get_node("CharacterPanel")
	panel.make()
	await _capture("04_a_knight_made")
	hub.queue_free()

	Profile.reset()
	get_tree().quit(0)


func _open() -> HubScreen:
	var hub: HubScreen = load(HUB_SCENE).instantiate()
	add_child(hub)
	for _frame in SETTLE_FRAMES:
		await get_tree().process_frame
	return hub


static func _pressed(action: StringName) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _capture(label: String) -> void:
	for _frame in SETTLE_FRAMES:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
