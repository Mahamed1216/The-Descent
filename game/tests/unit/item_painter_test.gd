extends GdUnitTestSuite
## The painted item icons: one for every item in the game, each exactly the size of
## the space it takes up in the pack, and none of them spilling into the next cell.

const PALETTE: String = "res://assets/palette/descent.tres"
const ATLAS: String = "res://assets/items/item_icons.png"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"

var _palette: Palette
var _atlas: Image
var _catalogue: ItemCatalogue


func before() -> void:
	_palette = load(PALETTE) as Palette
	_atlas = ItemPainter.paint(_palette)
	_catalogue = load(CATALOGUE) as ItemCatalogue


func test_the_palette_paints_the_same_icons_every_time() -> void:
	assert_bool(ItemPainter.paint(_palette).get_data() == _atlas.get_data()).is_true()


func test_every_item_in_the_game_has_an_icon() -> void:
	# The test that catches the real mistake: an item added to the catalogue and
	# never drawn, which would otherwise show up as a blank cell on somebody's
	# floor four.
	var undrawn: Array[String] = []
	for definition in _catalogue.definitions:
		if definition != null and not ItemArt.has_icon(definition.id):
			undrawn.append(String(definition.id))
	(
		assert_array(undrawn)
		. override_failure_message("no icon painted for: %s" % ", ".join(undrawn))
		. is_empty()
	)


func test_an_icon_is_exactly_the_space_the_item_takes_up() -> void:
	# Painted to the footprint rather than to a size of its own, so the art and the
	# cells it occupies can never disagree by a pixel.
	for definition in _catalogue.definitions:
		if definition == null:
			continue
		var wanted: Vector2i = definition.grid_size * ItemPainter.CELL
		# An item drawn as another's picture is held to that picture; see [ItemLooks].
		var drawn: StringName = ItemLooks.resolve(definition.id)
		(
			assert_that(ItemPainter.region_of(drawn).size)
			. override_failure_message(
				(
					"%s takes %s cells but its icon is %s"
					% [definition.id, definition.grid_size, ItemPainter.region_of(drawn).size]
				)
			)
			. is_equal(wanted)
		)
		assert_that(ItemPainter.cells_of(drawn)).is_equal(definition.grid_size)


func test_the_pack_draws_its_cells_at_the_size_the_icons_are_painted_at() -> void:
	# One measurement, read in both places. Two copies would drift, and the drift
	# would show as every icon a pixel out of its own cells.
	assert_int(GridView.CELL_SIZE).is_equal(ItemPainter.CELL)


func test_no_two_icons_share_a_pixel() -> void:
	var placed: Array[StringName] = ItemPainter.drawn()
	for first in placed.size():
		for second in range(first + 1, placed.size()):
			var a: Rect2i = ItemPainter.region_of(placed[first])
			var b: Rect2i = ItemPainter.region_of(placed[second])
			(
				assert_bool(a.intersects(b))
				. override_failure_message("%s overlaps %s" % [placed[first], placed[second]])
				. is_false()
			)


func test_every_icon_is_inside_the_atlas() -> void:
	var bounds: Rect2i = Rect2i(Vector2i.ZERO, ItemPainter.ATLAS_SIZE)
	for id in ItemPainter.drawn():
		(
			assert_bool(bounds.encloses(ItemPainter.region_of(id)))
			. override_failure_message("%s is painted off the atlas" % id)
			. is_true()
		)
	assert_that(_atlas.get_size()).is_equal(ItemPainter.ATLAS_SIZE)


func test_every_painted_pixel_is_on_the_palette() -> void:
	var strays: Array[String] = []
	for y in _atlas.get_height():
		for x in _atlas.get_width():
			var pixel: Color = _atlas.get_pixel(x, y)
			if pixel.a > 0.0 and not _palette.contains(pixel):
				strays.append("%d,%d #%s" % [x, y, pixel.to_html(false)])
	(
		assert_array(strays)
		. override_failure_message("off palette: %s" % ", ".join(strays.slice(0, 6)))
		. is_empty()
	)


func test_nothing_is_half_transparent() -> void:
	# The same rule the rest of the art keeps: an icon over a rarity colour would
	# blend into a colour the palette does not have.
	for y in _atlas.get_height():
		for x in _atlas.get_width():
			var alpha: float = _atlas.get_pixel(x, y).a
			assert_bool(alpha == 0.0 or alpha == 1.0).is_true()


func test_no_icon_touches_the_edge_of_its_own_cells() -> void:
	# The margin every painter keeps, and here it earns its keep twice: it is the
	# room the outline pass needs, and it is what stops a sword bleeding into the
	# cell beside it when two items are packed against each other.
	var spilled: Array[String] = []
	for id in ItemPainter.drawn():
		var region: Rect2i = ItemPainter.region_of(id)
		for x in region.size.x:
			if _is_body(region.position + Vector2i(x, 0)):
				spilled.append("%s at the top" % id)
			if _is_body(region.position + Vector2i(x, region.size.y - 1)):
				spilled.append("%s at the bottom" % id)
		for y in region.size.y:
			if _is_body(region.position + Vector2i(0, y)):
				spilled.append("%s at the left" % id)
			if _is_body(region.position + Vector2i(region.size.x - 1, y)):
				spilled.append("%s at the right" % id)
	(
		assert_array(spilled)
		. override_failure_message("past its own cells: %s" % ", ".join(spilled.slice(0, 6)))
		. is_empty()
	)


func test_every_icon_has_something_drawn_on_it() -> void:
	# An item whose painter was never written would pass everything above while
	# being an empty rectangle.
	var blank: Array[String] = []
	for id in ItemPainter.drawn():
		if _atlas.get_region(ItemPainter.region_of(id)).is_invisible():
			blank.append(String(id))
	(
		assert_array(blank)
		. override_failure_message("nothing painted for: %s" % ", ".join(blank))
		. is_empty()
	)


func test_a_set_is_told_from_another_by_colour_before_shape() -> void:
	# At eleven pixels a bracer and a wrap are the same handful of dots, so the two
	# sets have to differ in their colours or a mixed loadout is unreadable.
	var archer: Dictionary = _colours_in(&"archer_bracers")
	var assassin: Dictionary = _colours_in(&"assassin_wraps")
	var shared: int = 0
	for colour: int in archer.keys():
		if assassin.has(colour):
			shared += 1
	(
		assert_int(shared)
		. override_failure_message("the archer's leather and the assassin's cloth look alike")
		. is_less(archer.size())
	)


func test_the_checked_in_atlas_matches_the_painter() -> void:
	var shipped: Image = Image.load_from_file(ProjectSettings.globalize_path(ATLAS))
	shipped.convert(Image.FORMAT_RGBA8)
	(
		assert_bool(shipped.get_data() == _atlas.get_data())
		. override_failure_message("run tools/art/paint_items.gd to repaint the icons")
		. is_true()
	)


func test_an_item_nobody_has_drawn_is_reported_rather_than_drawn_blank() -> void:
	assert_bool(ItemArt.has_icon(&"no_such_item")).is_false()
	assert_bool(ItemPainter.region_of(&"no_such_item").has_area()).is_false()
	assert_that(ItemPainter.cells_of(&"no_such_item")).is_equal(Vector2i.ZERO)


## Whether the pixel at [param at] is painted and is not the outline.
func _is_body(at: Vector2i) -> bool:
	var pixel: Color = _atlas.get_pixelv(at)
	return pixel.a > 0.0 and not pixel.is_equal_approx(_palette.darkest())


## Every colour used in an icon, as a set.
func _colours_in(id: StringName) -> Dictionary:
	var icon: Image = _atlas.get_region(ItemPainter.region_of(id))
	var seen: Dictionary = {}
	for y in icon.get_height():
		for x in icon.get_width():
			var pixel: Color = icon.get_pixel(x, y)
			if pixel.a > 0.0:
				seen[pixel.to_rgba32()] = true
	return seen
