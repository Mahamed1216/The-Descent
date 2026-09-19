extends SceneTree
## Paints the interface font and writes it to `assets/ui`.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_glyphs.gd
##
## Then rescan with `--import`. `glyph_painter_test.gd` compares the checked in PNG,
## so a letter redrawn and not repainted fails a test.

const OUTPUT: String = "res://assets/ui/glyphs.png"


func _initialize() -> void:
	var atlas: Image = GlyphPainter.paint()
	DirAccess.make_dir_recursive_absolute(OUTPUT.get_base_dir())
	var saved: Error = atlas.save_png(OUTPUT)
	if saved != OK:
		push_error("could not save %s: %d" % [OUTPUT, saved])
		quit(1)
		return

	print(
		(
			"%d glyphs, atlas %s, written to %s"
			% [GlyphPainter.ORDER.length(), atlas.get_size(), OUTPUT]
		)
	)
	quit(0)
