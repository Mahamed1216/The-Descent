extends GdUnitTestSuite
## The locked palette, and the properties of the extracted one that the look
## depends on.

const SHIPPED: String = "res://assets/palette/descent.tres"


func _palette(colours: Array[Color]) -> Palette:
	var palette: Palette = Palette.new()
	palette.colors = PackedColorArray(colours)
	return palette


func test_nearest_returns_a_member_for_a_member() -> void:
	var palette: Palette = _palette([Color.BLACK, Color("#878586"), Color("#e1a752")])
	assert_that(palette.nearest(Color("#878586"))).is_equal(Color("#878586"))


func test_nearest_snaps_a_close_colour_to_its_family() -> void:
	var palette: Palette = _palette([Color.BLACK, Color("#878586"), Color("#e1a752")])
	assert_that(palette.nearest(Color("#8a8284"))).is_equal(Color("#878586"))
	assert_that(palette.nearest(Color("#d9a060"))).is_equal(Color("#e1a752"))
	assert_that(palette.nearest(Color("#0a0a0c"))).is_equal(Color.BLACK)


func test_contains_allows_only_eight_bit_rounding() -> void:
	var palette: Palette = _palette([Color("#878586")])
	assert_bool(palette.contains(Color8(0x88, 0x85, 0x86))).is_true()
	assert_bool(palette.contains(Color8(0x8a, 0x85, 0x86))).is_false()


func test_an_empty_palette_changes_nothing() -> void:
	var palette: Palette = Palette.new()
	assert_that(palette.nearest(Color.RED)).is_equal(Color.RED)
	assert_that(palette.darkest()).is_equal(Color.BLACK)


# --- The shipped palette -----------------------------------------------------


func test_the_shipped_palette_is_sorted_darkest_first() -> void:
	var palette: Palette = load(SHIPPED) as Palette
	# Thirty two from the whole collection, plus the four colour poison ramp taken
	# from the alchemy lab on its own.
	assert_int(palette.size()).is_equal(36)
	for index in range(1, palette.size()):
		assert_float(Palette.luminance(palette.colors[index])).is_greater_equal(
			Palette.luminance(palette.colors[index - 1])
		)


func test_the_shipped_palette_keeps_what_the_style_is_made_of() -> void:
	# The first extraction lost the near black entirely and its darkest colour was
	# a dull maroon. These are the colours without which it is not the references.
	var palette: Palette = load(SHIPPED) as Palette
	(
		assert_float(Palette.luminance(palette.darkest()))
		. override_failure_message("no near black for outlines and void")
		. is_less(0.05)
	)
	(
		assert_bool(_has(palette, func(c: Color) -> bool: return c.b > c.r + 0.2 and c.b > 0.5))
		. is_true()
	)
	(
		assert_bool(_has(palette, func(c: Color) -> bool: return c.r > c.b + 0.3 and c.g > 0.5))
		. is_true()
	)
	(
		assert_bool(_has(palette, func(c: Color) -> bool: return c.r > c.g * 2.0 and c.r > 0.3))
		. is_true()
	)


func test_the_shipped_palette_carries_the_poison_ramp() -> void:
	# The general cut has no green in it: green is a few thousand pixels of one
	# chamber. Without this ramp the Plague Warrens cannot be painted at all.
	var palette: Palette = load(SHIPPED) as Palette
	var greens: Array[Color] = []
	for colour in palette.colors:
		if colour.g > colour.r + 0.08 and colour.g > colour.b + 0.08:
			greens.append(colour)
	assert_int(greens.size()).is_greater_equal(4)

	# A ramp rather than one colour, so slime has a shadow and a highlight.
	var darkest: float = Palette.luminance(greens[0])
	var brightest: float = Palette.luminance(greens[greens.size() - 1])
	assert_float(brightest - darkest).is_greater(0.25)


func test_the_poison_ramp_left_the_rest_of_the_palette_alone() -> void:
	# Every colour the painters ask for is already a member, so adding the accent
	# cannot pull one of them onto a different shade. `tile_painter_test` and
	# `prop_painter_test` compare the checked in art, and would fail if it did.
	var palette: Palette = load(SHIPPED) as Palette
	for ink in ["#070708", "#25252f", "#3b3430", "#5b565b", "#878586", "#59281c", "#96834d"]:
		assert_that(palette.nearest(Color(ink))).is_equal(Color(ink))


func _has(palette: Palette, test: Callable) -> bool:
	for colour in palette.colors:
		if test.call(colour):
			return true
	return false
