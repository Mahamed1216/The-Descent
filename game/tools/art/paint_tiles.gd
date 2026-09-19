extends SceneTree
## Paints the catacomb tileset onto the locked palette.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_tiles.gd

const PALETTE: String = "res://assets/palette/descent.tres"
const OUTPUT: String = "res://assets/tiles/catacomb_tiles.png"

## Fixed, so repainting after a code change is the only thing that changes a tile.
const SEED: int = 1_000_003


func _initialize() -> void:
	var palette: Palette = load(PALETTE) as Palette
	if palette == null or palette.size() == 0:
		push_error("no palette at %s, run extract_palette.gd first" % PALETTE)
		quit(1)
		return

	var atlas: Image = TilePainter.paint(palette, SEED)
	var saved: Error = atlas.save_png(OUTPUT)
	if saved != OK:
		push_error("could not save the tileset: %d" % saved)
		quit(1)
		return
	print("tileset written to %s" % OUTPUT)
	quit(0)
