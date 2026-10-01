extends SceneTree
## Paints the surfaces of the 3D floor: every material [MaterialPainter] knows, as its
## colour, normal and roughness textures under `assets/materials`, and the stains
## [DecalPainter] lays over the floor.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_materials.gd [-- --only=flagstone]

const OUTPUT_DIR: String = "res://assets/materials"

## Fixed, so repainting after a code change is the only thing that changes a surface.
const SEED: int = 3_000_017


func _initialize() -> void:
	var only: String = ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")

	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	for kind: StringName in MaterialPainter.METRES.keys():
		if only != "" and String(kind) != only:
			continue
		var started: int = Time.get_ticks_msec()
		var painted: MaterialPainter.Painted = MaterialPainter.paint(kind, SEED)
		for part in [
			["albedo", painted.albedo], ["normal", painted.normal], ["rough", painted.roughness]
		]:
			var path: String = "%s/%s_%s.png" % [OUTPUT_DIR, kind, part[0]]
			var saved: Error = (part[1] as Image).save_png(path)
			if saved != OK:
				push_error("could not save %s: %d" % [path, saved])
				quit(1)
				return
		print("%s painted in %d ms" % [kind, Time.get_ticks_msec() - started])
	if only == "" or only == "stains":
		var stains: Error = DecalPainter.paint(SEED).save_png(DecalPainter.ATLAS)
		if stains != OK:
			push_error("could not save the stains: %d" % stains)
			quit(1)
			return
		print("stains painted")
	quit(0)
