extends SceneTree
## Turns generated pictures of a character into a sheet this game can use.
##
## Reads one picture per pose, cuts it into frames, cleans them through
## [SpritePipeline], packs them onto a sheet in the layout [CharacterFrames]
## defines and writes it to `assets/characters`.
##
## A picture is named `<pose>_<facing>.png` and holds that pose's frames as figures
## in a row, found by where the picture is empty rather than by cutting it into
## equal columns, because nothing draws them evenly spaced. Short poses are cheaper
## to draw together than apart, so a name may hold more than one, joined by dashes
## and taking their frames in order: `block-hit_east.png` is a one frame guard
## followed by a one frame flinch. West is never drawn; it is east mirrored.
##
## Poses and facings are whatever [CharacterFrames] says. A pose nobody has drawn
## yet is reported and left clear rather than failing the run, so a character can
## be processed while its sheet is still being filled in, and the sheet falls back
## to that facing's idle in game.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/process_sprite.gd -- \
##       --input=<folder of pictures> --id=<character id> --height=<pixels> [--detail=4]
##
## The height is the character's own height in the world, as its definition gives
## it: a rattler is 26 pixels tall and a bone hulk 44.
##
## With `--detail`, a second sheet is cut from the same pictures for the world to be drawn
## from: in full colour, that many times the size, into `assets/characters/detail`. Its
## cells are exactly that many times the pixel sheet's and every figure stands on the same
## spot in them, so the pixel sheet still says where the hands and the feet are.

const PALETTE: String = "res://assets/palette/descent.tres"
const OUTPUT_DIR: String = "res://assets/characters"
const DETAIL_DIR: String = "res://assets/characters/detail"

## Room around the character in its cell, from the same contract the scenes read
## it back with.
const MARGIN: Vector2i = Vector2i(CharacterFrames.SIDE_MARGIN, CharacterFrames.FOOT_MARGIN)

## The pose every other picture is sized against, and the facing it is drawn from.
##
## A walk holds a character standing at their full height in every frame, so it is
## the honest place to say how tall this character is. Every other picture is
## matched to it by [method SpritePipeline.figure_measure] rather than by its own
## height, which a raised sword or a fallen body would lie about.
const REFERENCE: StringName = &"walk"

## How much of a column has to be painted before it counts as part of a figure,
## raised in turn until a picture comes apart into at least as many pieces as its
## poses ask for.
##
## Nothing draws its figures cleanly apart. A sword held out at full extension, a
## dropped cleaver lying flat, a row of skulls spilled across the ground: each of
## them bridges the space between two frames, and each is thin enough that a raised
## fill reads it as the space it crosses. Raising it far enough can also detach a
## piece from a figure, which is why coming apart is only half the job; see
## [method _closed_to] for the other half.
const SPLIT_FILLS: Array[float] = [0.005, 0.01, 0.02, 0.04, 0.08, 0.12, 0.16, 0.22, 0.30]

## Colours that must survive the cut to a few shades however little they are used.
##
## A creature's eyes are two pixels out of six hundred, so they are never among the
## most used colours and are always the first thing lost. They are also the one
## colour on a creature the game itself reads: `EnemyVisual` draws the glint an
## alerted creature shows in the dark in the definition's own `eye_colour`, so a
## rattler's amber has to be amber lit as well as unlit.
var _keep: PackedColorArray = PackedColorArray()

## How many times the pixel sheet's size the detailed sheet is cut at, or nought for none.
var _detail: int = 0

## Every strip with the height its frames were scaled to on the pixel sheet, and the range
## of light and dark the character was measured in, kept so the detailed sheet is cut on
## exactly the same scale.
var _scaled: Array[Array] = []
var _values: Vector2 = SpritePipeline.MEASURED


## One picture: which poses it holds, for which facing, and the frames cut from it.
class Strip:
	extends RefCounted

	var poses: Array[StringName] = []
	var facing: StringName = &""
	var figures: Array[Image] = []
	## The colour the picture was generated against, which the detailed frames take back
	## out of the edges of its figures.
	var background: Color = Color(0, 0, 0, 0)

	## How many figures this picture should hold for the poses it names.
	func wanted() -> int:
		var total: int = 0
		for pose in poses:
			total += CharacterFrames.frames_in(pose)
		return total

	func holds(pose: StringName) -> bool:
		return poses.has(pose)


func _initialize() -> void:
	var input: String = ""
	var id: String = ""
	var height: int = 32
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--input="):
			input = argument.trim_prefix("--input=")
		elif argument.begins_with("--id="):
			id = argument.trim_prefix("--id=")
		elif argument.begins_with("--height="):
			height = argument.trim_prefix("--height=").to_int()
		elif argument.begins_with("--keep="):
			for colour in argument.trim_prefix("--keep=").split(",", false):
				_keep.append(Color.from_string(colour, Color.MAGENTA))
		elif argument.begins_with("--detail="):
			_detail = argument.trim_prefix("--detail=").to_int()

	if input == "" or id == "":
		push_error("usage: --input=<folder> --id=<character> [--height=32] [--keep=#rrggbb]")
		quit(1)
		return

	var palette: Palette = load(PALETTE) as Palette
	if palette == null or palette.size() == 0:
		push_error("no palette at %s" % PALETTE)
		quit(1)
		return

	var strips: Array[Strip] = _read_strips(input)
	if strips.is_empty():
		push_error("no pictures found in %s" % input)
		quit(1)
		return

	_write_sheet(strips, id, height, palette)
	quit(0)


## Every `<pose>_<facing>.png` in the folder, cut into its figures.
func _read_strips(input: String) -> Array[Strip]:
	var strips: Array[Strip] = []
	var folder: DirAccess = DirAccess.open(input)
	if folder == null:
		push_error("cannot read %s" % input)
		return strips

	var names: PackedStringArray = folder.get_files()
	names.sort()
	for name in names:
		if not name.ends_with(".png"):
			continue
		var strip: Strip = _read_strip("%s/%s" % [input, name])
		if strip != null:
			strips.append(strip)
	return strips


func _read_strip(path: String) -> Strip:
	var stem: String = path.get_file().get_basename()
	var split: int = stem.rfind("_")
	if split <= 0:
		print("  skipped %s: not named <pose>_<facing>.png" % path.get_file())
		return null

	var strip: Strip = Strip.new()
	strip.facing = StringName(stem.substr(split + 1))
	if not CharacterFrames.FACINGS.has(strip.facing):
		print("  skipped %s: %s is not a drawn facing" % [path.get_file(), strip.facing])
		return null

	for part in stem.substr(0, split).split("-"):
		var pose: StringName = StringName(part)
		if CharacterFrames.frames_in(pose) == 0:
			print("  skipped %s: %s is not a pose" % [path.get_file(), pose])
			return null
		strip.poses.append(pose)

	var source: Image = Image.load_from_file(path)
	if source == null:
		print("  skipped %s: could not be read" % path.get_file())
		return null

	strip.background = SpritePipeline.background_of(source)
	strip.figures = _split(source, strip.wanted())
	if strip.figures.size() != strip.wanted():
		print(
			(
				"  %s comes apart into %d figures, %s needs %d"
				% [path.get_file(), strip.figures.size(), strip.poses, strip.wanted()]
			)
		)
	return strip


## The picture cut into [param wanted] figures, or into as few pieces as it will
## give if no threshold agrees with the poses.
func _split(source: Image, wanted: int) -> Array[Image]:
	# Read once, then searched. Every attempt differs only in where the cuts fall,
	# and that is decided from the column reading rather than from the picture.
	var cut: Image = SpritePipeline.cut_background(source)
	var filled: PackedInt32Array = SpritePipeline.column_fill(cut)

	var spans: Array[Vector2i] = SpritePipeline.spans_in(filled)
	for fill in SPLIT_FILLS:
		if spans.size() >= wanted:
			break
		spans = SpritePipeline.spans_in(filled, SpritePipeline.NARROWEST, fill)
	return SpritePipeline.cut_spans(cut, _closed_to(spans, wanted, filled))


## The pieces closed back up until there are only [param wanted] of them, taking the
## one with the least paint on it first and giving it to whichever neighbour is
## nearer.
##
## The other half of finding the figures. Once a picture has been made to come
## apart it has usually come apart too far: the threshold that separates two figures
## that touch will also detach a dropped blade, or a skull rolled clear of the heap
## it came out of. Those are wide enough not to be speckle, so the widths cannot
## tell them from figures, and a dropped cleaver can lie further from its body than
## two frames stand from each other, so the gaps cannot either. What does tell them
## apart is how much is drawn: a figure is most of a body and a piece is a piece.
func _closed_to(spans: Array[Vector2i], wanted: int, filled: PackedInt32Array) -> Array[Vector2i]:
	var closed: Array[Vector2i] = spans.duplicate()
	while closed.size() > wanted and closed.size() > 1:
		var piece: int = 0
		for index in closed.size():
			if _paint(filled, closed[index]) < _paint(filled, closed[piece]):
				piece = index

		# The left of the pair to join: the piece and whichever neighbour is nearer,
		# and the only neighbour it has when it is at one end.
		var left: int = piece - 1
		if piece == 0:
			left = 0
		elif piece < closed.size() - 1:
			var before: int = closed[piece].x - closed[piece - 1].y
			var after: int = closed[piece + 1].x - closed[piece].y
			left = piece - 1 if before <= after else piece

		closed[left] = Vector2i(closed[left].x, closed[left + 1].y)
		closed.remove_at(left + 1)
	return closed


## How much is painted inside a span.
func _paint(filled: PackedInt32Array, span: Vector2i) -> int:
	var total: int = 0
	for x in range(span.x, mini(span.y, filled.size())):
		total += filled[x]
	return total


func _write_sheet(strips: Array[Strip], id: String, height: int, palette: Palette) -> void:
	var cleaned: Dictionary = _clean(strips, height, palette)
	if cleaned.is_empty():
		push_error("nothing could be cleaned")
		return

	var widest: int = 1
	var tallest: int = height
	for at: Vector2i in cleaned.keys():
		var art: Image = cleaned[at]
		widest = maxi(widest, art.get_width())
		tallest = maxi(tallest, art.get_height())

	# The cell is as large as the largest frame needs, because a raised sword and a
	# body lying down both reach past the standing character the height names.
	var cell: Vector2i = Vector2i(widest, tallest) + MARGIN * 2
	var size: Vector2i = CharacterFrames.sheet_size(cell)
	var sheet: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))

	for at: Vector2i in cleaned.keys():
		var art: Image = cleaned[at]
		# Stood on the middle of the cell's bottom edge, minus the margin, so
		# every frame of every pose shares one pair of feet.
		var origin: Vector2i = Vector2i(
			at.x * cell.x + (cell.x - art.get_width()) / 2,
			at.y * cell.y + cell.y - MARGIN.y - art.get_height()
		)
		sheet.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), origin)

	DirAccess.make_dir_recursive_absolute(OUTPUT_DIR)
	var sheet_path: String = "%s/%s.png" % [OUTPUT_DIR, id]
	var saved: Error = sheet.save_png(sheet_path)
	if saved != OK:
		push_error("could not save %s: %d" % [sheet_path, saved])
		return

	print("%s: %d frames, cell %s, sheet %s" % [id, cleaned.size(), cell, sheet_path])
	_report_undrawn(cleaned)
	if _detail > 1:
		_write_detail_sheet(id, cell)
	print("  rescan with --import, then the character shows in game")


## The detailed sheet: every frame again in full colour at [member _detail] times the
## size, in cells that many times [param cell], stood on the same spot.
##
## A pixel frame carries a clear pixel of outline room round its figure, so its feet stand
## one pixel above the cell's margin; the detailed figure stands that same pixel up, at
## the detailed size.
func _write_detail_sheet(id: String, cell: Vector2i) -> void:
	var detail_cell: Vector2i = cell * _detail
	var size: Vector2i = CharacterFrames.sheet_size(detail_cell)
	var sheet: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	var feet: int = (MARGIN.y + 1) * _detail

	for pair in _scaled:
		var strip: Strip = pair[0]
		var frames: Array[Image] = DetailFrames.frames(
			strip.figures, int(pair[1]) * _detail, _values, strip.background
		)
		var taken: int = 0
		for pose in strip.poses:
			for frame in CharacterFrames.frames_in(pose):
				if taken >= frames.size():
					break
				var at: Vector2i = CharacterFrames.cell_of(pose, strip.facing, frame)
				var art: Image = frames[taken]
				var origin: Vector2i = Vector2i(
					at.x * detail_cell.x + (detail_cell.x - art.get_width()) / 2,
					at.y * detail_cell.y + detail_cell.y - feet - art.get_height()
				)
				sheet.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), origin)
				taken += 1

	DirAccess.make_dir_recursive_absolute(DETAIL_DIR)
	var path: String = "%s/%s.png" % [DETAIL_DIR, id]
	var saved: Error = sheet.save_png(path)
	if saved != OK:
		push_error("could not save %s: %d" % [path, saved])
		return
	print("%s: detailed sheet, cell %s, %s" % [id, detail_cell, path])


## Every strip cleaned onto one scale, keyed by the cell each frame belongs in.
func _clean(strips: Array[Strip], height: int, palette: Palette) -> Dictionary:
	var reference: Strip = _reference(strips)
	var measure: float = SpritePipeline.figure_measure(reference.figures)
	var scale: float = float(height) / float(SpritePipeline.group_height(reference.figures))
	print(
		(
			"sized against %s %s: %d source pixels tall, scale %.4f"
			% [
				reference.poses,
				reference.facing,
				SpritePipeline.group_height(reference.figures),
				scale
			]
		)
	)

	# Scaled first, all of it, and only then lit and put on the palette, because how
	# light the character is painted and which few colours they are painted in are
	# each one decision for the whole character. Decided a picture at a time, a pose
	# whose cloak happens to catch a highlight is lifted less than one whose does
	# not, and the delver changes colour when they draw their sword.
	var everything: Array[Image] = []
	var places: Array[Vector2i] = []
	for strip in strips:
		if strip.figures.is_empty():
			continue
		var own: float = SpritePipeline.figure_measure(strip.figures)
		var matched: float = scale * (measure / maxf(own, 0.001))
		var tallest: int = SpritePipeline.group_height(strip.figures)
		var scaled_to: int = maxi(1, int(round(float(tallest) * matched)))
		_scaled.append([strip, scaled_to])
		var resampled: Array[Image] = SpritePipeline.resample_frames(strip.figures, scaled_to)

		var taken: int = 0
		for pose in strip.poses:
			for frame in CharacterFrames.frames_in(pose):
				if taken >= resampled.size():
					break
				everything.append(resampled[taken])
				places.append(CharacterFrames.cell_of(pose, strip.facing, frame))
				taken += 1

	var values: Vector2 = SpritePipeline.value_range(everything)
	_values = values
	print(
		(
			"painted between %.2f and %.2f, lit and cut to %d shades as one character"
			% [values.x, values.y, SpritePipeline.SHADES]
		)
	)

	if not _keep.is_empty():
		var named: PackedStringArray = PackedStringArray()
		for colour in _keep:
			named.append(
				(
					"#%s on the palette as #%s"
					% [colour.to_html(false), palette.nearest(colour).to_html(false)]
				)
			)
		print("keeping %s" % ", ".join(named))

	var cleaned: Dictionary = {}
	var frames: Array[Image] = SpritePipeline.finish_frames(everything, palette, values, _keep)
	for index in frames.size():
		cleaned[places[index]] = frames[index]
	return cleaned


## The strip every other one is sized against: the reference pose from the drawn
## facing if it is there, from any facing if not, and failing both, the first strip
## there is, so a character with one picture still comes out at the asked for height.
func _reference(strips: Array[Strip]) -> Strip:
	for strip in strips:
		if strip.holds(REFERENCE) and strip.facing == CharacterFrames.MIRRORED:
			return strip
	for strip in strips:
		if strip.holds(REFERENCE):
			return strip
	return strips[0]


func _report_undrawn(cleaned: Dictionary) -> void:
	var undrawn: PackedStringArray = PackedStringArray()
	for facing in CharacterFrames.FACINGS:
		for pose: StringName in CharacterFrames.POSES.keys():
			if not cleaned.has(CharacterFrames.cell_of(pose, facing, 0)):
				undrawn.append("%s_%s" % [pose, facing])
	if undrawn.is_empty():
		print("  every pose of every drawn facing is painted")
		return
	print("  %d poses not drawn, falling back to idle: %s" % [undrawn.size(), ", ".join(undrawn)])
