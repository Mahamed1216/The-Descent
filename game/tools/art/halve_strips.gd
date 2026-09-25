extends SceneTree
## Halves every generated strip in a folder, for keeping in the repository.
##
## The image model returns strips at 2688 by 1520. The sheets are cut from them at a
## character's world height, some fifteen times smaller, so a strip at half that size
## makes a sheet nobody can tell apart and costs a third of the space in history. The
## full size strips are kept in `art_review/_fullres`, which git ignores; see decision
## 0017.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/halve_strips.gd -- \
##       --input=<folder of full size strips> --output=<folder to keep>


func _initialize() -> void:
	var input: String = ""
	var output: String = ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--input="):
			input = argument.trim_prefix("--input=")
		elif argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	if input == "" or output == "":
		push_error("usage: --input=<folder> --output=<folder>")
		quit(1)
		return
	input = _from_repository(input)
	output = _from_repository(output)

	DirAccess.make_dir_recursive_absolute(output)
	var halved: int = 0
	for name in DirAccess.get_files_at(input):
		if not name.ends_with(".png"):
			continue
		var image: Image = Image.load_from_file("%s/%s" % [input, name])
		if image == null or image.is_empty():
			push_error("could not read %s" % name)
			continue
		image.convert(Image.FORMAT_RGB8)
		image.resize(image.get_width() / 2, image.get_height() / 2, Image.INTERPOLATE_LANCZOS)
		image.save_png("%s/%s" % [output, name])
		halved += 1
	print("%d strips halved into %s" % [halved, output])
	# Nothing found is a wrong path, not a finished job.
	quit(0 if halved > 0 else 1)


## [param path] as given if it is absolute, and otherwise taken from the repository
## root, which is where the command is run from. Godot itself would take it from the
## project folder, one level down, and find nothing there.
func _from_repository(path: String) -> String:
	if path.is_absolute_path():
		return path
	var root: String = ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()
	return root.path_join(path.replace("\\", "/")).simplify_path()
