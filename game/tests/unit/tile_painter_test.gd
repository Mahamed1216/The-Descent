extends GdUnitTestSuite
## The painted tileset: reproducible, on palette, laid out where the renderer
## expects, and matching the copy checked in.

const PALETTE: String = "res://assets/palette/descent.tres"
const TILESET: String = "res://assets/tiles/catacomb_tiles.png"
const SEED: int = 1_000_003

var _palette: Palette
var _atlas: Image


func before() -> void:
	_palette = load(PALETTE) as Palette
	_atlas = TilePainter.paint(_palette, SEED)


func test_the_same_seed_paints_the_same_tiles() -> void:
	var again: Image = TilePainter.paint(_palette, SEED)
	assert_that(again.get_data()).is_equal(_atlas.get_data())


func test_a_different_seed_paints_different_tiles() -> void:
	var other: Image = TilePainter.paint(_palette, SEED + 1)
	assert_bool(other.get_data() == _atlas.get_data()).is_false()


func test_every_painted_pixel_is_on_the_palette() -> void:
	var strays: Array[String] = []
	for y in _atlas.get_height():
		for x in _atlas.get_width():
			var pixel: Color = _atlas.get_pixel(x, y)
			if pixel.a > 0.0 and not _palette.contains(pixel):
				strays.append("%d,%d #%s" % [x, y, pixel.to_html(false)])
	(
		assert_array(strays)
		. override_failure_message("off palette: %s" % [strays.slice(0, 5)])
		. is_empty()
	)


func test_alpha_is_either_solid_or_clear() -> void:
	# Pixel art has no soft edges. A half transparent pixel over a lit floor would
	# blend into a colour the palette does not have.
	for y in _atlas.get_height():
		for x in _atlas.get_width():
			var alpha: float = _atlas.get_pixel(x, y).a
			assert_bool(alpha == 0.0 or alpha == 1.0).is_true()


func test_the_atlas_has_the_documented_size() -> void:
	assert_int(_atlas.get_width()).is_equal(TilePainter.COLUMNS * TilePainter.TILE)
	assert_int(_atlas.get_height()).is_equal(TilePainter.ROWS * TilePainter.TILE)


func test_floor_and_wall_tiles_are_fully_opaque() -> void:
	var cells: Array[Vector2i] = []
	for variant in TilePainter.FLOOR_VARIANTS:
		cells.append(TilePainter.floor_coords(variant))
	for variant in TilePainter.WALL_VARIANTS:
		cells.append(TilePainter.face_lower_coords(variant))
		cells.append(TilePainter.face_upper_coords(variant))
		cells.append(TilePainter.cap_coords(variant))
	for cell in cells:
		assert_bool(_tile(cell).is_invisible()).is_false()
		assert_int(_opaque_count(_tile(cell))).is_equal(TilePainter.TILE * TilePainter.TILE)


func test_an_edge_tile_draws_only_the_sides_it_is_open_on() -> void:
	assert_int(_opaque_count(_tile(TilePainter.edge_coords(0)))).is_equal(0)

	var north: Image = _tile(TilePainter.edge_coords(TilePainter.OPEN_NORTH))
	assert_float(north.get_pixel(8, 0).a).is_equal(1.0)
	assert_float(north.get_pixel(8, TilePainter.TILE - 1).a).is_equal(0.0)
	assert_float(north.get_pixel(8, 8).a).is_equal(0.0)


func test_a_lower_face_meets_the_floor_with_a_dark_line() -> void:
	var face: Image = _tile(TilePainter.face_lower_coords(0))
	for x in TilePainter.TILE:
		assert_that(face.get_pixel(x, TilePainter.TILE - 1)).is_equal(_palette.darkest())


func test_pit_tiles_are_solid_and_black_at_the_bottom() -> void:
	# A pit covers the floor completely; a clear pixel would show a slab through
	# the hole. Its lip falls away into the same black as its depths.
	var lip: Image = _tile(TilePainter.pit_lip_coords())
	var depths: Image = _tile(TilePainter.pit_coords())
	assert_int(_opaque_count(lip)).is_equal(TilePainter.TILE * TilePainter.TILE)
	assert_int(_opaque_count(depths)).is_equal(TilePainter.TILE * TilePainter.TILE)
	assert_that(lip.get_pixel(8, TilePainter.TILE - 1)).is_equal(_palette.darkest())
	assert_that(depths.get_pixel(0, 0)).is_equal(_palette.darkest())


func test_decals_are_partly_clear_so_the_slab_shows_through() -> void:
	var decals: Array[Vector2i] = []
	for variant in TilePainter.BLOOD_VARIANTS:
		decals.append(TilePainter.blood_coords(variant))
	for variant in TilePainter.GRIME_VARIANTS:
		decals.append(TilePainter.grime_coords(variant))
	for cell in decals:
		var count: int = _opaque_count(_tile(cell))
		assert_int(count).is_greater(0)
		assert_int(count).is_less(TilePainter.TILE * TilePainter.TILE / 2)


func test_slime_is_partly_clear_and_painted_in_the_poison_ramp() -> void:
	# The poison ramp is the accent added for the Plague Warrens. Slime painted in
	# the stone colours would read as grime and the biome would lose its identity.
	for variant in TilePainter.SLIME_VARIANTS:
		var tile: Image = _tile(TilePainter.slime_coords(variant))
		var count: int = _opaque_count(tile)
		assert_int(count).is_greater(0)
		assert_int(count).is_less(TilePainter.TILE * TilePainter.TILE)
		var green: int = 0
		for y in TilePainter.TILE:
			for x in TilePainter.TILE:
				var pixel: Color = tile.get_pixel(x, y)
				if pixel.a > 0.0 and pixel.g > pixel.r + 0.08 and pixel.g > pixel.b + 0.08:
					green += 1
		assert_int(green).is_equal(count)


func test_bridge_planks_are_solid_and_laid_across_the_crossing() -> void:
	# A bridge is what a body stands on, so nothing shows through it. Its boards run
	# across the way you walk, which is the difference between the two directions.
	var east_west: Image = _tile(TilePainter.plank_coords(true, TilePainter.PLANK_PLAIN))
	var north_south: Image = _tile(TilePainter.plank_coords(false, TilePainter.PLANK_PLAIN))
	for tile in [east_west, north_south]:
		assert_int(_opaque_count(tile)).is_equal(TilePainter.TILE * TilePainter.TILE)
	assert_bool(east_west.get_data() == north_south.get_data()).is_false()

	# Seams every four pixels across the boards, and none along them.
	assert_that(east_west.get_pixel(0, 4)).is_equal(east_west.get_pixel(0, 12))
	assert_that(north_south.get_pixel(4, 0)).is_equal(north_south.get_pixel(12, 0))


func test_a_railed_plank_differs_from_a_plain_one_only_along_its_outer_edge() -> void:
	var plain: Image = _tile(TilePainter.plank_coords(true, TilePainter.PLANK_PLAIN))
	var low: Image = _tile(TilePainter.plank_coords(true, TilePainter.PLANK_RAIL_LOW))
	var high: Image = _tile(TilePainter.plank_coords(true, TilePainter.PLANK_RAIL_HIGH))
	for x in TilePainter.TILE:
		assert_bool(low.get_pixel(x, 1) != plain.get_pixel(x, 1)).is_true()
		assert_that(low.get_pixel(x, 8)).is_equal(plain.get_pixel(x, 8))
		assert_bool(high.get_pixel(x, TilePainter.TILE - 2) != plain.get_pixel(x, 8)).is_true()


func test_plank_coordinates_cover_both_directions_and_every_rail() -> void:
	var seen: Dictionary = {}
	for east_west in [true, false]:
		for rail in [
			TilePainter.PLANK_PLAIN, TilePainter.PLANK_RAIL_LOW, TilePainter.PLANK_RAIL_HIGH
		]:
			var cell: Vector2i = TilePainter.plank_coords(east_west, rail)
			assert_int(cell.y).is_equal(TilePainter.PIT_ROW)
			seen[cell] = true
	assert_int(seen.size()).is_equal(6)


func test_decal_coordinates_stay_in_their_own_cells() -> void:
	var seen: Dictionary = {}
	for variant in range(-7, 8):
		seen[TilePainter.blood_coords(variant)] = true
		seen[TilePainter.grime_coords(variant)] = true
	assert_int(seen.size()).is_equal(TilePainter.BLOOD_VARIANTS + TilePainter.GRIME_VARIANTS)
	for cell: Vector2i in seen.keys():
		assert_int(cell.y).is_equal(TilePainter.PIT_ROW)
		assert_int(cell.x).is_between(TilePainter.DECAL, TilePainter.COLUMNS - 1)


func test_coordinates_wrap_any_variant_number() -> void:
	# Callers pass hashes, which can be large or negative.
	assert_that(TilePainter.floor_coords(-13)).is_equal(Vector2i(5, TilePainter.FLOOR_ROW))
	assert_int(TilePainter.cap_coords(1_000_001).x).is_between(
		TilePainter.CAP, TilePainter.CAP + TilePainter.WALL_VARIANTS - 1
	)


func test_the_checked_in_tileset_matches_the_painter() -> void:
	# A painter change without a repaint would ship tiles nobody can reproduce.
	var shipped: Image = Image.load_from_file(ProjectSettings.globalize_path(TILESET))
	shipped.convert(Image.FORMAT_RGBA8)
	(
		assert_bool(shipped.get_data() == _atlas.get_data())
		. override_failure_message("run tools/art/paint_tiles.gd to repaint the tileset")
		. is_true()
	)


func _tile(cell: Vector2i) -> Image:
	var size: int = TilePainter.TILE
	return _atlas.get_region(Rect2i(cell * size, Vector2i(size, size)))


func _opaque_count(tile: Image) -> int:
	var count: int = 0
	for y in tile.get_height():
		for x in tile.get_width():
			if tile.get_pixel(x, y).a > 0.0:
				count += 1
	return count
