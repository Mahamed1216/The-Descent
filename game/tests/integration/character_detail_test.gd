extends GdUnitTestSuite
## The detailed sheets the world draws its characters from: one beside every pixel sheet,
## exactly [constant CharacterArt.DETAIL] times its size, drawing the same poses with every
## figure on the same spot, and drawn smoothly in the pixel sheet's place.
##
## The pixel sheet is still what a character is measured from: where its hands are, which
## poses it has and how its body faces the light. All of that holds for the detailed sheet
## only while the two line up, which is what this holds them to.

const REMAKE: String = "cut it again with tools/art/process_sprite.gd and --detail=4"

## How far across a detailed figure may stand from its pixel figure, in pixel sheet pixels,
## measured by the middle of their painting. The pixel frame is cleaned up and outlined and
## the detailed one is not, which moves that middle by up to two; a figure put in the wrong
## place is out by far more.
const ACROSS: float = 2.5


func _read(path: String) -> Image:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if image != null:
		image.convert(Image.FORMAT_RGBA8)
	return image


func _pixel_path(id: StringName) -> String:
	return "%s/%s.png" % [CharacterArt.SHEET_DIR, id]


## Every character with a pixel sheet.
func _ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for path in ReliefMaps.character_sheets():
		ids.append(StringName(path.get_file().get_basename()))
	return ids


## Where a figure stands in [param area] of [param image]: the middle of its painting
## across, weighted by how solid each pixel is, and the row below its lowest solid pixel.
func _stance(image: Image, area: Rect2i) -> Vector2:
	var across: float = 0.0
	var weight: float = 0.0
	var feet: int = area.position.y
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var alpha: float = image.get_pixel(x, y).a
			across += float(x - area.position.x) * alpha
			weight += alpha
			if alpha >= 0.5:
				feet = y + 1
	return Vector2(across / maxf(weight, 0.001), float(feet - area.position.y))


func test_every_character_sheet_has_a_detailed_sheet_four_times_its_size() -> void:
	var ids: Array[StringName] = _ids()
	assert_array(ids).is_not_empty()
	for id in ids:
		var path: String = CharacterArt.detail_path_of(id)
		(
			assert_bool(FileAccess.file_exists(path))
			. override_failure_message("%s has no detailed sheet; %s" % [id, REMAKE])
			. is_true()
		)
		var size: Vector2i = _read(_pixel_path(id)).get_size()
		(
			assert_that(_read(path).get_size())
			. override_failure_message("%s's detailed sheet does not line up; %s" % [id, REMAKE])
			. is_equal(size * CharacterArt.DETAIL)
		)


func test_every_detailed_figure_stands_where_its_pixel_figure_stands() -> void:
	for id in _ids():
		var pixel: Image = _read(_pixel_path(id))
		var detailed: Image = _read(CharacterArt.detail_path_of(id))
		# Brought down to the pixel sheet's size, averaged rather than sampled.
		detailed.resize(pixel.get_width(), pixel.get_height(), Image.INTERPOLATE_TRILINEAR)
		var cell: Vector2i = CharacterFrames.cell_in(pixel.get_size())
		var astray: PackedStringArray = PackedStringArray()
		var exact: int = 0
		var drawn_cells: int = 0
		for row in CharacterFrames.rows():
			for column in CharacterFrames.COLUMNS:
				var area: Rect2i = Rect2i(Vector2i(column, row) * cell, cell)
				var drawn: bool = not pixel.get_region(area).is_invisible()
				if drawn != (not detailed.get_region(area).is_invisible()):
					astray.append("%d,%d is drawn on one sheet only" % [column, row])
					continue
				if not drawn:
					continue
				drawn_cells += 1
				var small: Vector2 = _stance(pixel, area)
				var large: Vector2 = _stance(detailed, area)
				# The pixel figure's lowest row is the outline drawn under its feet. Its
				# clean up can also trim the row above that, which leaves the detailed
				# figure's feet one pixel lower; never higher, and never further.
				var lower: float = large.y - (small.y - 1.0)
				if lower == 0.0:
					exact += 1
				if absf(large.x - small.x) > ACROSS or lower < 0.0 or lower > 1.0:
					astray.append("%d,%d stands at %s, not %s" % [column, row, large, small])
		(
			assert_array(astray)
			. override_failure_message("%s: %s; %s" % [id, ", ".join(astray), REMAKE])
			. is_empty()
		)
		# Most stand exactly on their pixel figure's feet. Cut a pixel off, every figure
		# would be one pixel out, which each one alone would pass.
		(
			assert_int(exact)
			. override_failure_message("%s's figures stand a pixel out; %s" % [id, REMAKE])
			. is_greater(drawn_cells / 2)
		)


func test_a_detailed_sheet_is_compressed_for_the_graphics_card_with_its_mipmaps() -> void:
	# Smooth at every distance and a byte a pixel on the card, rather than four.
	for id in _ids():
		var import: ConfigFile = ConfigFile.new()
		assert_int(import.load(CharacterArt.detail_path_of(id) + ".import")).is_equal(OK)
		assert_int(int(import.get_value("params", "compress/mode", 0))).is_equal(2)
		assert_bool(bool(import.get_value("params", "mipmaps/generate", false))).is_true()


func test_a_character_is_drawn_from_its_detailed_sheet_where_its_pixel_sheet_stood() -> void:
	var parent: Node2D = auto_free(Node2D.new())
	add_child(parent)
	var sprite: AnimatedSprite2D = CharacterArt.attach(parent, &"player")
	var cell: Vector2i = CharacterFrames.cell_in(CharacterArt.sheet_for(&"player").get_size())
	assert_bool(CharacterArt.is_detailed(sprite)).is_true()
	assert_vector(sprite.scale).is_equal(Vector2.ONE / float(CharacterArt.DETAIL))
	# Drawn a quarter the size from four times as far: the pixel sheet's own spot.
	assert_vector(sprite.offset * sprite.scale).is_equal(CharacterFrames.sprite_offset(cell))

	var frame: AtlasTexture = (
		sprite.sprite_frames.get_frame_texture(&"walk_east", 0) as AtlasTexture
	)
	assert_vector(frame.get_size()).is_equal(Vector2(cell * CharacterArt.DETAIL))
	# Lit through the pixel sheet's normal map, which lines up with it.
	var lit: CanvasTexture = frame.atlas as CanvasTexture
	assert_str(lit.diffuse_texture.resource_path).is_equal(CharacterArt.detail_path_of(&"player"))
	assert_str(lit.normal_texture.resource_path).is_equal(
		LitTexture.normal_path_of(_pixel_path(&"player"))
	)


func test_a_pose_nobody_drew_borrows_the_idle_on_the_detailed_sheet_too() -> void:
	# What is drawn is read from the pixel sheet, because the detailed one is compressed
	# for the graphics card and cannot be read back. The rattler never blocks.
	var frames: SpriteFrames = CharacterArt.frames_for(&"skeleton_rattler")
	var cell: Vector2i = CharacterFrames.cell_in(
		CharacterArt.sheet_for(&"skeleton_rattler").get_size()
	)
	var big: Vector2 = Vector2(cell * CharacterArt.DETAIL)
	var block: AtlasTexture = frames.get_frame_texture(&"block_east", 0) as AtlasTexture
	var idle: Vector2 = Vector2(CharacterFrames.cell_of(&"idle", &"east", 0)) * big
	assert_vector(block.region.position).is_equal(idle)
	var walk: AtlasTexture = frames.get_frame_texture(&"walk_east", 1) as AtlasTexture
	assert_vector(walk.region.position).is_equal(
		Vector2(CharacterFrames.cell_of(&"walk", &"east", 1)) * big
	)
