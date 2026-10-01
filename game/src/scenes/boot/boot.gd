extends Control
## Boot scene.
##
## Confirms the project is correctly configured and gives the build an entry
## point. It deliberately renders on a black background: darkness is the visual
## identity of the game, and nothing here should imply a globally lit scene.
##
## Later phases replace the placeholder action with the real main menu and run
## preparation screen.

## The generated dungeon floor entered from the boot screen. A real main menu
## and run preparation screen replace this later.
## Checked on the boot screen so a broken route is visible on launch rather than
## after the player has packed a bag.
const DUNGEON: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

@onready var _title_label: Label = %TitleLabel
@onready var _version_label: Label = %VersionLabel
@onready var _status_label: Label = %StatusLabel


func _ready() -> void:
	_title_label.text = "THE DESCENT"
	_version_label.text = (
		"build %s  |  save format v%d" % [GameVersion.BUILD, GameVersion.SAVE_FORMAT_VERSION]
	)
	_status_label.text = ("%s\n\npress any key" % _describe_boot_checks())
	Log.info("Boot", "boot scene ready, build %s" % GameVersion.BUILD)


func _unhandled_input(event: InputEvent) -> void:
	# Any key or button continues. The sandbox is a development scene; a real
	# main menu and run preparation screen replace this later.
	var pressed_key: bool = event is InputEventKey and event.is_pressed()
	var pressed_button: bool = event is InputEventMouseButton and event.is_pressed()
	if pressed_key or pressed_button:
		get_viewport().set_input_as_handled()
		SceneRouter.goto_main_menu()


## Reports the state of the foundation services so a broken autoload or missing
## project setting is visible on launch instead of failing later in a run.
func _describe_boot_checks() -> String:
	var lines: PackedStringArray = PackedStringArray()

	var filter: int = int(
		ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1)
	)
	lines.append(_check("nearest neighbour filtering", filter == 0))

	var scale_mode: String = str(
		ProjectSettings.get_setting("display/window/stretch/scale_mode", "")
	)
	lines.append(_check("integer scaling", scale_mode == "integer"))

	lines.append(_check("save service", SaveService != null))
	lines.append(_check("run state", RunState != null))
	lines.append(_check("audio service", AudioService != null))
	lines.append(_check("scene router", SceneRouter != null))
	lines.append(_check("dungeon floor scene", ResourceLoader.exists(DUNGEON)))

	return "\n".join(lines)


func _check(label: String, passed: bool) -> String:
	return "%s %s" % ["[ok]" if passed else "[!!]", label]
