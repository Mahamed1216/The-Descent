extends SceneTree
## Paints the doors, fires, urns, plates and gates onto the locked palette.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_fixtures.gd

const PALETTE: String = "res://assets/palette/descent.tres"
const OUTPUT: String = "res://assets/props/dungeon_fixtures.png"


func _initialize() -> void:
	var palette: Palette = load(PALETTE) as Palette
	if palette == null or palette.size() == 0:
		push_error("no palette at %s, run extract_palette.gd first" % PALETTE)
		quit(1)
		return

	var saved: Error = FixturePainter.paint(palette).save_png(OUTPUT)
	if saved != OK:
		push_error("could not save the fixtures: %d" % saved)
		quit(1)
		return
	print("fixtures written to %s" % OUTPUT)
	quit(0)
