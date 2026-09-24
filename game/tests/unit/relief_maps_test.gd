extends GdUnitTestSuite
## The normal maps the game ships: one for every piece of painted art drawn in the
## world, each matching the art it was made from, and each facing the way its art
## stands.
##
## The same arrangement the painters have with their atlases. Repaint a tile or
## reprocess a character without remaking its normal map and this fails, rather than
## a wall being lit as if it were still the old one.

const REMAKE: String = "run tools/art/paint_relief.gd to remake the normal maps"

var _made: Dictionary = {}


func before() -> void:
	for path in ReliefMaps.sources():
		var albedo: Image = _read(path)
		if albedo != null:
			_made[path] = ReliefMaps.make(path, albedo)


func _read(path: String) -> Image:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if image != null:
		image.convert(Image.FORMAT_RGBA8)
	return image


func _mean_normal(map: Image, area: Rect2i) -> Vector3:
	var total: Vector3 = Vector3.ZERO
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			total += Relief.decode(map.get_pixel(x, y))
	return total / float(area.get_area())


func _cell(coords: Vector2i) -> Rect2i:
	return Rect2i(coords * TilePainter.TILE, Vector2i(TilePainter.TILE, TilePainter.TILE))


func test_the_world_s_art_all_has_normal_maps() -> void:
	var sources: PackedStringArray = ReliefMaps.sources()
	assert_bool(sources.has(FloorTiles.TILESET)).is_true()
	assert_bool(sources.has(FloorBuilder.PROP_ATLAS)).is_true()
	assert_bool(sources.has(FixtureArt.ATLAS)).is_true()
	# Every character that has a sheet.
	for id in [&"player", &"skeleton_rattler", &"skeleton_warrior", &"bone_hulk"]:
		assert_bool(sources.has("%s/%s.png" % [CharacterArt.SHEET_DIR, id])).is_true()


func test_every_normal_map_is_checked_in_beside_its_art_and_the_same_size() -> void:
	for path in ReliefMaps.sources():
		var normal_path: String = LitTexture.normal_path_of(path)
		(
			assert_bool(FileAccess.file_exists(normal_path))
			. override_failure_message("%s has no normal map; %s" % [path, REMAKE])
			. is_true()
		)
		var art: Image = _read(path)
		var normals: Image = _read(normal_path)
		assert_that(normals.get_size()).is_equal(art.get_size())


func test_every_checked_in_normal_map_matches_its_art() -> void:
	for path in ReliefMaps.sources():
		var shipped: Image = _read(LitTexture.normal_path_of(path))
		(
			assert_bool(shipped.get_data() == (_made[path] as Image).get_data())
			. override_failure_message("%s is out of date; %s" % [path, REMAKE])
			. is_true()
		)


func test_making_a_normal_map_twice_makes_the_same_one() -> void:
	var albedo: Image = _read(FloorBuilder.PROP_ATLAS)
	var again: Image = ReliefMaps.make(FloorBuilder.PROP_ATLAS, albedo)
	assert_bool(again.get_data() == (_made[FloorBuilder.PROP_ATLAS] as Image).get_data()).is_true()


func test_a_floor_slab_lies_flat_with_its_edges_bevelled() -> void:
	var map: Image = _made[FloorTiles.TILESET]
	var slab: Rect2i = _cell(TilePainter.floor_coords(0))
	assert_float(_mean_normal(map, slab).z).is_greater(0.9)
	# Its west edge leans west over the mortar of the slab beside it.
	var edge: Vector3 = Relief.decode(map.get_pixel(slab.position.x, slab.position.y + 16))
	assert_float(edge.x).is_less(-0.2)


func test_a_wall_face_faces_the_room_in_front_of_it() -> void:
	var map: Image = _made[FloorTiles.TILESET]
	for variant in TilePainter.WALL_VARIANTS:
		var lower: Vector3 = _mean_normal(map, _cell(TilePainter.face_lower_coords(variant)))
		(
			assert_float(lower.y)
			. override_failure_message("a wall face does not face south")
			. is_greater(0.4)
		)


func test_the_cap_stones_on_a_wall_face_are_seen_from_above() -> void:
	# The lip along the top of an upper face is the top of the wall and is not turned;
	# the brick below it is.
	var map: Image = _made[FloorTiles.TILESET]
	var cell: Rect2i = _cell(TilePainter.face_upper_coords(0))
	var lip: Rect2i = Rect2i(cell.position, Vector2i(cell.size.x, TileRelief.CAP_LIP_ROWS))
	var brick: Rect2i = Rect2i(
		cell.position + Vector2i(0, TileRelief.CAP_LIP_ROWS),
		Vector2i(cell.size.x, cell.size.y - TileRelief.CAP_LIP_ROWS)
	)
	assert_float(absf(_mean_normal(map, lip).y)).is_less(0.25)
	assert_float(_mean_normal(map, brick).y).is_greater(0.4)


func test_the_top_of_a_wall_faces_up() -> void:
	var map: Image = _made[FloorTiles.TILESET]
	for variant in TilePainter.WALL_VARIANTS:
		var top: Vector3 = _mean_normal(map, _cell(TilePainter.cap_coords(variant)))
		assert_float(absf(top.y)).is_less(0.25)
		assert_float(top.z).is_greater(0.8)


func test_no_two_neighbouring_slab_variants_lean_alike() -> void:
	# A floor laid from identical slabs reads as one sheet stamped with a grid.
	var map: Image = _made[FloorTiles.TILESET]
	var seen: Array[Vector3] = []
	for variant in TilePainter.FLOOR_VARIANTS:
		seen.append(_mean_normal(map, _cell(TilePainter.floor_coords(variant))))
	for index in range(1, seen.size()):
		assert_float(seen[index].distance_to(seen[index - 1])).is_greater(0.005)


func test_a_character_s_map_is_flat_wherever_the_sheet_is_clear() -> void:
	var path: String = "%s/player.png" % CharacterArt.SHEET_DIR
	var sheet: Image = _read(path)
	var map: Image = _made[path]
	var painted: int = 0
	var shaped: int = 0
	var stray: Array[Vector2i] = []
	for y in range(0, sheet.get_height(), 3):
		for x in range(0, sheet.get_width(), 3):
			if sheet.get_pixel(x, y).a <= 0.0:
				if not _faces_out(map.get_pixel(x, y)):
					stray.append(Vector2i(x, y))
			else:
				painted += 1
				if not _faces_out(map.get_pixel(x, y)):
					shaped += 1
	# Collected and asserted once: an assertion a pixel is tens of thousands of them.
	(
		assert_array(stray)
		. override_failure_message("relief where the sheet is clear: %s" % [stray.slice(0, 5)])
		. is_empty()
	)
	assert_int(painted).is_greater(0)
	# Most of a body is turned one way or another; a body lit as a flat card is the
	# thing this exists to stop.
	assert_float(float(shaped) / float(painted)).is_greater(0.5)


func test_the_art_drawn_in_the_world_carries_its_normal_map() -> void:
	var tiles: TileSetAtlasSource = FloorTiles.make_tile_set().get_source(0) as TileSetAtlasSource
	assert_bool(LitTexture.has_normals(tiles.texture)).is_true()
	assert_bool(LitTexture.has_normals(FixtureArt.texture())).is_true()
	assert_bool(LitTexture.has_normals(LitTexture.load_from(FloorBuilder.PROP_ATLAS))).is_true()

	var frames: SpriteFrames = CharacterArt.frames_for(&"player")
	var frame: AtlasTexture = frames.get_frame_texture(&"walk_east", 0) as AtlasTexture
	(
		assert_bool(LitTexture.has_normals(frame.atlas))
		. override_failure_message("a character's frames were cut from its bare sheet")
		. is_true()
	)


func test_art_without_a_normal_map_still_draws() -> void:
	# The game keeps running while maps are made; a picture with none comes back as it is.
	var bare: Texture2D = LitTexture.load_from("res://assets/palette/descent_swatch.png")
	assert_object(bare).is_not_null()
	assert_bool(LitTexture.has_normals(bare)).is_false()


func test_a_shape_drawn_in_code_is_lit_as_level_ground() -> void:
	var flat: Texture2D = LitTexture.flat()
	assert_bool(LitTexture.has_normals(flat)).is_true()
	var normal: Image = (flat as CanvasTexture).normal_texture.get_image()
	assert_float(Relief.decode(normal.get_pixel(0, 0)).z).is_greater(0.999)


## Whether a stored normal faces straight out of the screen. Eight bits a channel
## cannot hold the half way value exactly, so flat is within a step of it.
func _faces_out(colour: Color) -> bool:
	return Relief.decode(colour).distance_to(Vector3(0.0, 0.0, 1.0)) < 0.01
