extends SceneTree
## Makes the normal map for every piece of painted art that has one.
##
## Run after repainting the tiles, props or fixtures and after processing a character,
## and commit the result. `relief_maps_test.gd` fails while any normal map disagrees
## with the art it was made from. Rescan with `--import` afterwards if a map is new.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_relief.gd [-- --only=<path fragment>]


func _initialize() -> void:
	var only: String = ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")

	var failed: bool = false
	for path in ReliefMaps.sources():
		if only != "" and not path.contains(only):
			continue
		var started: int = Time.get_ticks_msec()
		var albedo: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
		if albedo == null:
			push_error("could not read %s" % path)
			failed = true
			continue
		var map: Image = ReliefMaps.make(path, albedo)
		var target: String = LitTexture.normal_path_of(path)
		var saved: Error = map.save_png(target)
		if saved != OK:
			push_error("could not save %s: %d" % [target, saved])
			failed = true
			continue
		print("%s  (%d ms)" % [target, Time.get_ticks_msec() - started])
	quit(1 if failed else 0)
