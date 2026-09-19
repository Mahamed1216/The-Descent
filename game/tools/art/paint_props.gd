extends SceneTree
## Paints the catacomb props onto the locked palette.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_props.gd

const PALETTE: String = "res://assets/palette/descent.tres"
const OUTPUT: String = "res://assets/props/dungeon_props.png"

## Fixed, so repainting after a code change is the only thing that changes a prop.
const SEED: int = 2_000_003


func _initialize() -> void:
	var palette: Palette = load(PALETTE) as Palette
	if palette == null or palette.size() == 0:
		push_error("no palette at %s, run extract_palette.gd first" % PALETTE)
		quit(1)
		return

	var saved: Error = PropPainter.paint(palette, SEED).save_png(OUTPUT)
	if saved != OK:
		push_error("could not save the props: %d" % saved)
		quit(1)
		return
	print("props written to %s" % OUTPUT)
	quit(0)
