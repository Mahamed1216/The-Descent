extends GdUnitTestSuite
## The painted props: reproducible, on palette, laid out where the builder cuts
## them, and matching the copy checked in.

const PALETTE: String = "res://assets/palette/descent.tres"
const ATLAS: String = "res://assets/props/dungeon_props.png"
const PROPS_DIR: String = "res://src/resources/props"
const SEED: int = 2_000_003

var _palette: Palette
var _atlas: Image


func before() -> void:
	_palette = load(PALETTE) as Palette
	_atlas = PropPainter.paint(_palette, SEED)


func test_the_same_seed_paints_the_same_props() -> void:
	assert_bool(PropPainter.paint(_palette, SEED).get_data() == _atlas.get_data()).is_true()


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


func test_the_atlas_has_the_documented_size() -> void:
	assert_int(_atlas.get_width()).is_equal(PropPainter.ATLAS_SIZE.x)
	assert_int(_atlas.get_height()).is_equal(PropPainter.ATLAS_SIZE.y)


func test_regions_fit_the_atlas_and_never_overlap() -> void:
	var atlas_rect: Rect2i = Rect2i(Vector2i.ZERO, PropPainter.ATLAS_SIZE)
	var kinds: Array = PropPainter.LAYOUT.keys()
	for index in kinds.size():
		var region: Rect2i = PropPainter.LAYOUT[kinds[index]]
		assert_bool(atlas_rect.encloses(region)).is_true()
		for other in range(index + 1, kinds.size()):
			(
				assert_bool(region.intersects(PropPainter.LAYOUT[kinds[other]]))
				. override_failure_message("%s overlaps %s" % [kinds[index], kinds[other]])
				. is_false()
			)


func test_every_region_is_an_even_width() -> void:
	# The anchor is the exact centre, so a mirrored prop is drawn in the same place
	# and its footprint mirrors with it.
	for kind: StringName in PropPainter.LAYOUT.keys():
		assert_int(PropPainter.region_of(kind).size.x % 2).is_equal(0)


func test_every_prop_is_painted_and_outlined_all_the_way_round() -> void:
	# The outline pass darkens clear pixels beside the body, so a body painted up
	# to its region's edge would have no outline on that side. Nothing but clear
	# pixels and outline may lie on the border.
	var outline: Color = _palette.darkest()
	for kind: StringName in PropPainter.LAYOUT.keys():
		var image: Image = _atlas.get_region(PropPainter.region_of(kind))
		var width: int = image.get_width()
		var height: int = image.get_height()
		var opaque: int = 0
		var bare: Array[String] = []
		for y in height:
			for x in width:
				var pixel: Color = image.get_pixel(x, y)
				if pixel.a == 0.0:
					continue
				opaque += 1
				var border: bool = x == 0 or y == 0 or x == width - 1 or y == height - 1
				if border and pixel != outline:
					bare.append("%d,%d" % [x, y])
		assert_int(opaque).override_failure_message("%s is blank" % kind).is_greater(0)
		(
			assert_array(bare)
			. override_failure_message("%s is painted to its edge at %s" % [kind, bare.slice(0, 4)])
			. is_empty()
		)


func test_a_prop_meets_the_floor_or_hangs_from_the_wall_top() -> void:
	# A standing prop is placed by where it meets the floor, so its art reaches the
	# bottom of its region. A hung prop is placed on the foot of a two tile face and
	# hangs from the top of it, so its art reaches the top.
	for definition in _definitions():
		var region: Rect2i = PropPainter.region_of(definition.id)
		var image: Image = _atlas.get_region(region)
		var row: int = 1 if definition.mounted else image.get_height() - 2
		var touching: bool = false
		for x in image.get_width():
			if image.get_pixel(x, row).a > 0.0:
				touching = true
		assert_bool(touching).override_failure_message("%s floats" % definition.id).is_true()
		assert_that(PropPainter.anchor_of(definition.id)).is_equal(
			Vector2i(region.size.x / 2, region.size.y - 1)
		)


func _definitions() -> Array[PropDefinition]:
	var definitions: Array[PropDefinition] = []
	for file in DirAccess.get_files_at(PROPS_DIR):
		if file.ends_with(".tres"):
			definitions.append(load("%s/%s" % [PROPS_DIR, file]) as PropDefinition)
	return definitions


func test_an_unknown_kind_has_no_region() -> void:
	assert_bool(PropPainter.region_of(&"no_such_prop").has_area()).is_false()


func test_every_definition_has_art_and_every_painted_kind_a_definition() -> void:
	# A painted kind is either a prop of its own or what one looks like once it
	# has been emptied: a broken crate is not placed anywhere, it is what a crate
	# becomes.
	var defined: Dictionary = {}
	for definition in _definitions():
		assert_object(definition).is_not_null()
		assert_array(definition.describe_problems()).is_empty()
		defined[definition.id] = true
		if definition.spent_art != &"":
			defined[definition.spent_art] = true
	assert_int(defined.size()).is_equal(PropPainter.LAYOUT.size())
	for kind: StringName in PropPainter.LAYOUT.keys():
		(
			assert_bool(defined.has(kind))
			. override_failure_message("%s has no definition" % kind)
			. is_true()
		)


func test_a_footprint_lies_within_the_art_it_belongs_to() -> void:
	# A body stopped by empty air, or walking through painted stone, reads as a bug.
	for definition in _definitions():
		if not definition.blocks_movement():
			continue
		var size: Vector2 = Vector2(PropPainter.region_of(definition.id).size)
		var art: Rect2 = Rect2(Vector2(-size.x * 0.5, -size.y), size)
		assert_bool(art.encloses(definition.footprint)).is_true()


func test_a_mirrored_placement_mirrors_its_footprint_about_the_anchor() -> void:
	var definition: PropDefinition = PropDefinition.new()
	definition.id = &"sarcophagus"
	definition.footprint = Rect2(-20, -10, 30, 10)
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = definition
	placement.position = Vector2(100, 50)
	assert_that(placement.footprint()).is_equal(Rect2(80, 40, 30, 10))
	placement.flip = true
	assert_that(placement.footprint()).is_equal(Rect2(90, 40, 30, 10))
	# The art is centred, so mirroring leaves it where it was. Read from the
	# painter rather than written out, so the next change of scale moves it.
	var art: Vector2 = Vector2(PropPainter.region_of(&"sarcophagus").size)
	assert_that(placement.art_rect()).is_equal(
		Rect2(Vector2(100, 50) + Vector2(-art.x * 0.5, -art.y), art)
	)


func test_the_checked_in_atlas_matches_the_painter() -> void:
	var shipped: Image = Image.load_from_file(ProjectSettings.globalize_path(ATLAS))
	shipped.convert(Image.FORMAT_RGBA8)
	(
		assert_bool(shipped.get_data() == _atlas.get_data())
		. override_failure_message("run tools/art/paint_props.gd to repaint the props")
		. is_true()
	)
