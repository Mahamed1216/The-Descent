extends SceneTree
## Paints the item icon atlas and writes it to `assets/items`.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_items.gd
##
## Then rescan with `--import`. The atlas is a deterministic function of the locked
## palette, so running it twice gives the same file and a diff is a real change.

const PALETTE: String = "res://assets/palette/descent.tres"
const OUTPUT: String = "res://assets/items/item_icons.png"


func _initialize() -> void:
	var palette: Palette = load(PALETTE) as Palette
	if palette == null or palette.size() == 0:
		push_error("no palette at %s" % PALETTE)
		quit(1)
		return

	var atlas: Image = ItemPainter.paint(palette)
	DirAccess.make_dir_recursive_absolute(OUTPUT.get_base_dir())
	var saved: Error = atlas.save_png(OUTPUT)
	if saved != OK:
		push_error("could not save %s: %d" % [OUTPUT, saved])
		quit(1)
		return

	print(
		"%d icons, atlas %s, written to %s" % [ItemPainter.drawn().size(), atlas.get_size(), OUTPUT]
	)
	quit(0)
