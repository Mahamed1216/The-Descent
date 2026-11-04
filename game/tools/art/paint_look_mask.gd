extends SceneTree
## Makes a character's look mask from its own textures (decision 0072): which of its body is
## leather, metal and skin, in red, green and blue, and so which is cloth, whatever is left, for
## the 3D view to colour each by a look's choice. Opaque: an alpha channel would lose its colour
## wherever it was nought, to the importer and to anything else that reads it.
##
## Read from the body's own paint, so nothing is drawn twice: metal is where its metal map says
## metal; skin is a warm, pale-to-mid tone, lighter than leather; leather is a warm brown, darker
## and duller; everything else is cloth. Each part is soft at its edges, so a tint fades rather
## than stops. A body's mask is a judgement made once, and checked by eye in `capture_looks`.
##
## Run from the repository root after `build_character.gd`, then import:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_look_mask.gd -- --id=<character>

## How metal the metal map must say a pixel is to be metal, softly between the two.
const METAL_FROM: float = 0.3
const METAL_TO: float = 0.55


func _initialize() -> void:
	var id: String = ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--id="):
			id = argument.trim_prefix("--id=")
	if id.is_empty():
		push_error("say which character: --id=<character>")
		quit(1)
		return
	var albedo: Image = _image(id, "albedo")
	var packed: Image = _image(id, "metal_rough")
	if albedo == null:
		push_error("no albedo for %s" % id)
		quit(1)
		return
	var mask: Image = paint(albedo, packed)
	var path: String = CharacterModels.texture_path(StringName(id), "look_mask")
	var saved: Error = mask.save_png(path)
	if saved != OK:
		push_error("could not save %s: %d" % [path, saved])
		quit(1)
		return
	print("wrote %s" % path)
	quit(0)


## The mask of a body painted [param albedo], with [param packed] its metal (in blue) and
## roughness (in green), or null for none.
static func paint(albedo: Image, packed: Image) -> Image:
	var colour: Image = albedo.duplicate() as Image
	if colour.is_compressed():
		colour.decompress()
	colour.convert(Image.FORMAT_RGBA8)
	var metal: Image = null
	if packed != null:
		metal = packed.duplicate() as Image
		if metal.is_compressed():
			metal.decompress()
		metal.convert(Image.FORMAT_RGBA8)
		if metal.get_size() != colour.get_size():
			metal.resize(colour.get_width(), colour.get_height(), Image.INTERPOLATE_BILINEAR)
	var mask: Image = Image.create(
		colour.get_width(), colour.get_height(), false, Image.FORMAT_RGB8
	)
	for y in colour.get_height():
		for x in colour.get_width():
			var shown: Color = colour.get_pixel(x, y)
			var metallic: float = 0.0 if metal == null else metal.get_pixel(x, y).b
			mask.set_pixel(x, y, part_of(shown, metallic))
	return mask


## What part a pixel painted [param shown], [param metallic] metal, is, as weights in red
## (leather), green (metal) and blue (skin); cloth is what they leave of one.
static func part_of(shown: Color, metallic: float) -> Color:
	var metal: float = smoothstep(METAL_FROM, METAL_TO, metallic)
	var degrees: float = shown.h * 360.0
	if degrees > 300.0:
		degrees -= 360.0
	# Skin: warm, from rose to sand, light and only a little coloured.
	var skin: float = (
		_band(degrees, -5.0, 38.0)
		* smoothstep(0.12, 0.22, shown.s)
		* (1.0 - smoothstep(0.55, 0.7, shown.s))
		* smoothstep(0.38, 0.5, shown.v)
	)
	# Leather: brown, from tan to umber, darker and duller than skin. A red is cloth, as a
	# surcoat is, however dark.
	var leather: float = (
		_band(degrees, 16.0, 48.0)
		* smoothstep(0.16, 0.28, shown.s)
		* (1.0 - smoothstep(0.42, 0.52, shown.v))
	)
	skin *= 1.0 - metal
	leather *= (1.0 - metal) * (1.0 - skin)
	return Color(leather, metal, skin)


## How far [param degrees] of hue is inside the band from [param low] to [param high], softly at
## its edges.
static func _band(degrees: float, low: float, high: float) -> float:
	return (
		smoothstep(low - 8.0, low + 2.0, degrees)
		* (1.0 - smoothstep(high - 4.0, high + 8.0, degrees))
	)


static func _image(id: String, map: String) -> Image:
	var path: String = CharacterModels.texture_path(StringName(id), map)
	if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
		return null
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	return image
