extends Node
## Central scene transitions.
##
## Registered as the [code]SceneRouter[/code] autoload.
##
## Scenes are swapped through this node rather than by calling
## [method SceneTree.change_scene_to_file] from gameplay code, so that entering
## and leaving a run has one place to hook loading screens, run teardown and,
## later, server handshakes.

## Emitted before the outgoing scene is freed.
signal scene_changing(to_path: String)
## Emitted once the new scene is the active scene.
signal scene_changed(to_path: String)

const BOOT: String = "res://src/scenes/boot/boot.tscn"
const MAIN_MENU: String = "res://src/scenes/ui/main_menu.tscn"
const HUB: String = "res://src/scenes/ui/hub_screen.tscn"
const CRUCIBLE: String = "res://src/scenes/ui/crucible_screen.tscn"
const MARKET: String = "res://src/scenes/ui/night_market_screen.tscn"
const DUNGEON: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

var current_path: String = ""

## Where the game last asked to go, whether or not the swap happened.
var last_requested_path: String = ""

## When false, a transition is recorded and announced but the scene is not
## actually swapped.
##
## Tests turn this off. Changing scene replaces the tree's current scene, which
## in a test is the runner itself, so a gameplay transition would tear the test
## out from under its own assertions. Recording the destination also makes a
## better assertion than the swap does: what matters is that reaching the gate
## sends you home, not that a particular node tree was rebuilt.
var enabled: bool = true


## Changes to the scene at [param path]. Returns [code]true[/code] when the
## change was accepted.
func goto(path: String) -> bool:
	if not ResourceLoader.exists(path):
		Log.error("SceneRouter", "no scene at %s" % path)
		return false

	last_requested_path = path
	scene_changing.emit(path)

	if not enabled:
		current_path = path
		_emit_when_ready(path)
		return true

	var result: Error = get_tree().change_scene_to_file(path)
	if result != OK:
		Log.error("SceneRouter", "failed to change to %s (error %d)" % [path, result])
		return false

	current_path = path
	# The swap happens at the end of the current frame, so report completion
	# only once the new scene is actually the active one.
	_emit_when_ready(path)
	return true


## Returns to the boot scene.
func goto_boot() -> bool:
	return goto(BOOT)


## Returns to the hub, which is where a finished run lands.
func goto_hub() -> bool:
	return goto(HUB)


## Goes to the crucible, where recipes are made. Decision 0039.
func goto_crucible() -> bool:
	return goto(CRUCIBLE)


## Goes to the Night Market, where players trade items for the token. Decision 0043.
func goto_market() -> bool:
	return goto(MARKET)


## Goes to the main menu, where the game starts and a player can always go back to.
func goto_main_menu() -> bool:
	return goto(MAIN_MENU)


func _emit_when_ready(path: String) -> void:
	await get_tree().process_frame
	scene_changed.emit(path)
