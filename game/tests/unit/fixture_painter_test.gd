extends GdUnitTestSuite
## The painted fixtures: reproducible, on palette, and matching the copy checked in.
##
## Fire gets its own rule. Every fixture that burns has a flame painted as a
## separate region, because the scene draws it only while the fire is lit, and a
## flame painted into a brazier could not be taken away.

const PALETTE: String = "res://assets/palette/descent.tres"
const ATLAS: String = "res://assets/props/dungeon_fixtures.png"

var _palette: Palette
var _atlas: Image


func before() -> void:
	_palette = load(PALETTE) as Palette
	_atlas = FixturePainter.paint(_palette)


func test_the_palette_paints_the_same_fixtures_every_time() -> void:
	assert_bool(FixturePainter.paint(_palette).get_data() == _atlas.get_data()).is_true()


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
	for y in _atlas.get_height():
		for x in _atlas.get_width():
			var alpha: float = _atlas.get_pixel(x, y).a
			assert_bool(alpha == 0.0 or alpha == 1.0).is_true()


func test_regions_fit_the_atlas_and_never_overlap() -> void:
	var atlas_rect: Rect2i = Rect2i(Vector2i.ZERO, FixturePainter.ATLAS_SIZE)
	var kinds: Array = FixturePainter.LAYOUT.keys()
	for index in kinds.size():
		var region: Rect2i = FixturePainter.LAYOUT[kinds[index]]
		assert_bool(atlas_rect.encloses(region)).is_true()
		for other in range(index + 1, kinds.size()):
			(
				assert_bool(region.intersects(FixturePainter.LAYOUT[kinds[other]]))
				. override_failure_message("%s overlaps %s" % [kinds[index], kinds[other]])
				. is_false()
			)


func test_every_fixture_is_painted_and_placed() -> void:
	for kind: StringName in FixturePainter.LAYOUT.keys():
		var image: Image = _atlas.get_region(FixturePainter.region_of(kind))
		assert_bool(image.is_invisible()).override_failure_message("%s is blank" % kind).is_false()
		(
			assert_bool(FixturePainter.OFFSETS.has(kind))
			. override_failure_message("%s has art but nowhere to draw it" % kind)
			. is_true()
		)
		assert_that(FixturePainter.rect_of(kind).size).is_equal(
			Vector2(FixturePainter.region_of(kind).size)
		)


func test_an_unknown_fixture_has_no_region_and_no_flame() -> void:
	assert_bool(FixturePainter.region_of(&"no_such_fixture").has_area()).is_false()
	assert_that(FixturePainter.flame_of(&"no_such_fixture")).is_equal(&"")


func test_fire_is_painted_apart_from_the_thing_that_holds_it() -> void:
	# The rule this whole atlas is arranged around: a brazier and a sconce are
	# painted cold, and their fire is a region of its own that the scene draws only
	# while it burns.
	for holder: StringName in [&"brazier", &"sconce"]:
		var flame: StringName = FixturePainter.flame_of(holder)
		assert_bool(FixturePainter.region_of(flame).has_area()).is_true()

		var cold: Image = _atlas.get_region(FixturePainter.region_of(holder))
		(
			assert_int(_flame_pixels(cold))
			. override_failure_message("%s is painted with a fire it cannot put out" % holder)
			. is_equal(0)
		)
		assert_int(_flame_pixels(_atlas.get_region(FixturePainter.region_of(flame)))).is_greater(20)

		# And the flame sits above what holds it.
		assert_float(FixturePainter.rect_of(flame).end.y).is_less(
			FixturePainter.rect_of(holder).end.y
		)


func test_a_door_covers_its_whole_passage_and_an_open_one_leaves_it_clear() -> void:
	for kind: StringName in [&"door_shut_h", &"door_shut_v", &"door_open_h", &"door_open_v"]:
		assert_that(FixturePainter.region_of(kind).size).is_equal(Vector2i(128, 128))

	# Shut, the middle of the passage is solid; open, it is clear, so the floor
	# laid through the doorway shows between the folded leaves.
	var shut: Image = _atlas.get_region(FixturePainter.region_of(&"door_shut_h"))
	var open: Image = _atlas.get_region(FixturePainter.region_of(&"door_open_h"))
	assert_float(shut.get_pixel(64, 64).a).is_equal(1.0)
	assert_float(open.get_pixel(64, 64).a).is_equal(0.0)


func test_the_gate_and_its_veil_are_painted_apart() -> void:
	# Same rule as fire: a spent gate must be able to show no way out.
	var arch: Image = _atlas.get_region(FixturePainter.region_of(&"portal"))
	var veil: Image = _atlas.get_region(FixturePainter.region_of(&"portal_veil"))
	assert_int(_blue_pixels(veil)).is_greater(800)
	# The arch carries only its runes.
	assert_int(_blue_pixels(arch)).is_less(240)
	(
		assert_bool(
			FixturePainter.rect_of(&"portal").encloses(FixturePainter.rect_of(&"portal_veil"))
		)
		. is_true()
	)


func test_the_checked_in_atlas_matches_the_painter() -> void:
	var shipped: Image = Image.load_from_file(ProjectSettings.globalize_path(ATLAS))
	shipped.convert(Image.FORMAT_RGBA8)
	(
		assert_bool(shipped.get_data() == _atlas.get_data())
		. override_failure_message("run tools/art/paint_fixtures.gd to repaint the fixtures")
		. is_true()
	)


## Pixels of the colours only fire is painted in.
func _flame_pixels(image: Image) -> int:
	var inks: FixturePainter.Inks = FixturePainter.Inks.new(_palette)
	var count: int = 0
	for y in image.get_height():
		for x in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel == inks.flame or pixel == inks.flame_core:
				count += 1
	return count


func _blue_pixels(image: Image) -> int:
	var count: int = 0
	for y in image.get_height():
		for x in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.b > pixel.r + 0.1:
				count += 1
	return count
