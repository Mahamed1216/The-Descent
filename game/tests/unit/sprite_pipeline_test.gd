extends GdUnitTestSuite
## The cleanup every generated character frame goes through.
##
## Generated art is large, soft and painted from thousands of colours. What comes
## out the far end has to be indistinguishable from the tiles and props beside it:
## on the palette, hard edged, outlined, and at this game's scale. Each step is
## tested on a picture made here, so a failure says which step.

const PALETTE: String = "res://assets/palette/descent.tres"


func _palette() -> Palette:
	return load(PALETTE) as Palette


## A picture in the shape generated art arrives in: a figure on a flat background,
## with a soft edge around it.
func _generated(size: int = 64) -> Image:
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.18, 0.44, 0.62))

	var body: Rect2i = Rect2i(size / 4, size / 8, size / 2, size * 3 / 4)
	image.fill_rect(body, Color(0.62, 0.48, 0.3))
	# A soft edge, as an anti aliased render leaves.
	for x in range(body.position.x, body.end.x):
		image.set_pixel(x, body.position.y - 1, Color(0.4, 0.46, 0.46, 0.45))
	return image


func test_the_background_is_cut_and_the_figure_is_kept() -> void:
	var image: Image = SpritePipeline.cut_background(_generated())
	assert_float(image.get_pixel(0, 0).a).is_equal(0.0)
	assert_float(image.get_pixel(32, 40).a).is_equal(1.0)


func test_a_picture_with_no_background_of_its_own_is_left_alone() -> void:
	# Corners that disagree mean there is no background to cut, and cutting
	# anyway would eat a character standing against a wall.
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.6, 0.3, 0.2))
	image.set_pixel(0, 0, Color(0.1, 0.8, 0.2))
	var cut: Image = SpritePipeline.cut_background(image)
	assert_int(cut.get_used_rect().get_area()).is_equal(64)


func test_trimming_crops_to_what_is_drawn() -> void:
	var image: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(10, 4, 6, 20), Color.WHITE)
	var trimmed: Image = SpritePipeline.trim(image)
	assert_that(trimmed.get_size()).is_equal(Vector2i(6, 20))


func test_an_empty_picture_trims_to_nothing_rather_than_failing() -> void:
	var blank: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	blank.fill(Color(0, 0, 0, 0))
	assert_that(SpritePipeline.trim(blank).get_size()).is_equal(Vector2i(1, 1))


func test_resampling_reaches_the_asked_for_height_and_keeps_the_proportions() -> void:
	var image: Image = Image.create(120, 240, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var small: Image = SpritePipeline.resample(image, 32)
	assert_int(small.get_height()).is_equal(32)
	assert_int(small.get_width()).is_equal(16)


func test_resampling_takes_the_middle_of_a_block_rather_than_its_average() -> void:
	# The step that decides whether a character comes out defined or soft. A mean
	# over a block nineteen across is a blur, and at a boundary it invents a colour
	# belonging to neither side. Here a block is mostly dark with a bright corner:
	# the middle of it is the dark the block is actually made of, and an average
	# would be a grey that appears nowhere in the picture.
	var image: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.2, 0.2))
	image.fill_rect(Rect2i(0, 0, 64, 12), Color(0.9, 0.9, 0.9))

	var small: Image = SpritePipeline.resample(image, 8)
	var sampled: Color = small.get_pixel(4, 4)
	(
		assert_bool(is_equal_approx(sampled.r, 0.2) or is_equal_approx(sampled.r, 0.9))
		. override_failure_message("#%s is in neither part of the block" % sampled.to_html(false))
		. is_true()
	)
	assert_float(small.get_pixel(4, 4).r).is_equal_approx(0.2, 0.02)


func test_a_lone_pixel_is_dirt_rather_than_detail() -> void:
	# A buckle or a rivet survives the reduction as a single speckle that reads as
	# noise on cloth. A pixel artist would not place it and takes it out.
	var image: Image = Image.create(5, 5, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.4, 0.3, 0.2))
	image.set_pixel(2, 2, Color(0.9, 0.9, 0.9))
	image.set_pixel(0, 0, Color(0.9, 0.9, 0.9))
	image.set_pixel(1, 0, Color(0.9, 0.9, 0.9))

	var spark: Color = image.get_pixel(0, 0)
	var cleaned: Image = SpritePipeline.despeckle(image)
	assert_that(cleaned.get_pixel(2, 2)).is_equal(image.get_pixel(1, 1))
	# Two of a colour together are a deliberate mark at this size, and stay.
	assert_that(cleaned.get_pixel(0, 0)).is_equal(spark)
	assert_that(cleaned.get_pixel(1, 0)).is_equal(spark)


func test_a_colour_worth_keeping_is_never_speckle() -> void:
	# A creature's eyes are two pixels with nothing beside them that agrees, which
	# is exactly the shape despeckling removes. Cleaned off, the lit creature and
	# the glint it shows in the dark would stop being the same creature.
	var image: Image = Image.create(5, 5, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.4, 0.3, 0.2))
	image.set_pixel(1, 1, Color(0.95, 0.72, 0.35))
	image.set_pixel(3, 1, Color(0.95, 0.72, 0.35))
	var amber: Color = image.get_pixel(1, 1)

	assert_that(SpritePipeline.despeckle(image).get_pixel(1, 1)).is_not_equal(amber)
	(
		assert_that(SpritePipeline.despeckle(image, PackedColorArray([amber])).get_pixel(1, 1))
		. override_failure_message("the creature was cleaned of its eyes")
		. is_equal(amber)
	)


func test_quantising_puts_every_pixel_on_the_palette() -> void:
	var palette: Palette = _palette()
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			image.set_pixel(x, y, Color(float(x) / 16.0, float(y) / 16.0, 0.5))
	var snapped: Image = SpritePipeline.quantise(image, palette)
	for y in 16:
		for x in 16:
			assert_bool(palette.contains(snapped.get_pixel(x, y))).is_true()


func test_hardening_leaves_no_half_transparent_pixel() -> void:
	var image: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	# Either side of the halfway threshold, not on it: an eight bit image cannot
	# store exactly half, so a pixel written as 0.5 lands a step below it.
	image.set_pixel(0, 0, Color(1, 1, 1, 0.9))
	image.set_pixel(1, 0, Color(1, 1, 1, 0.6))
	image.set_pixel(2, 0, Color(1, 1, 1, 0.2))
	var hard: Image = SpritePipeline.harden(image)
	assert_float(hard.get_pixel(0, 0).a).is_equal(1.0)
	assert_float(hard.get_pixel(1, 0).a).is_equal(1.0)
	assert_float(hard.get_pixel(2, 0).a).is_equal(0.0)


func test_a_cleaned_frame_is_this_game_s_pixel_art() -> void:
	var palette: Palette = _palette()
	var art: Image = SpritePipeline.clean(_generated(256), palette, 32)

	assert_int(art.get_height()).is_between(32, 34)
	for y in art.get_height():
		for x in art.get_width():
			var pixel: Color = art.get_pixel(x, y)
			assert_bool(pixel.a == 0.0 or pixel.a == 1.0).is_true()
			if pixel.a > 0.0:
				(
					assert_bool(palette.contains(pixel))
					. override_failure_message("#%s is not on the palette" % pixel.to_html(false))
					. is_true()
				)


func test_a_cleaned_frame_is_outlined_in_a_darker_shade_of_itself() -> void:
	var palette: Palette = _palette()
	var art: Image = SpritePipeline.clean(_generated(128), palette, 32)
	# The outline pass runs last, so the figure's border is its own material in
	# shadow: darker than the body just inside it, and not the palette's black,
	# which is what a figure lit by the scene rather than by its own painting needs.
	var found: bool = false
	for x in art.get_width():
		var border: Color = art.get_pixel(x, 0)
		if border.a <= 0.0 or art.get_pixel(x, 1).a <= 0.0:
			continue
		found = true
		assert_bool(palette.contains(border)).is_true()
		(
			assert_float(Palette.luminance(border))
			. override_failure_message("the outline is no darker than what it outlines")
			. is_less(Palette.luminance(art.get_pixel(x, 1)))
		)
		assert_that(border).is_not_equal(palette.darkest())
	assert_bool(found).override_failure_message("nothing was drawn at all").is_true()


func test_an_outline_takes_the_colour_of_what_it_touches() -> void:
	# Dark grey round a helmet and dark brown round a cloak, rather than one line
	# drawn round everything alike.
	var palette: Palette = _palette()
	var art: Image = Image.create(12, 5, false, Image.FORMAT_RGBA8)
	art.fill(Color(0, 0, 0, 0))
	var steel: Color = palette.nearest(Color("#878586"))
	var leather: Color = palette.nearest(Color("#cb7e41"))
	art.fill_rect(Rect2i(1, 1, 3, 3), steel)
	art.fill_rect(Rect2i(8, 1, 3, 3), leather)

	SpritePipeline.outline_in_shade(art, palette)
	var round_steel: Color = art.get_pixel(0, 2)
	var round_leather: Color = art.get_pixel(11, 2)
	assert_float(round_steel.a).is_equal(1.0)
	assert_float(round_leather.a).is_equal(1.0)
	assert_that(round_steel).is_not_equal(round_leather)
	# The leather's outline is still warm, the steel's is not.
	assert_bool(round_leather.r > round_leather.b).is_true()
	assert_bool(round_steel.r - round_steel.b < round_leather.r - round_leather.b).is_true()


func test_stretching_pulls_a_flat_dark_picture_into_the_full_range() -> void:
	# Generated art is lit for a large picture and comes out sitting in the bottom
	# third of the range. Downscaled and snapped, that is mud: this is the step
	# that decides whether a character reads at thirty two pixels.
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var value: float = 0.10 + float(x) * 0.01
			image.set_pixel(x, y, Color(value, value * 0.8, value * 0.6))

	var before: float = Palette.luminance(image.get_pixel(7, 0))
	var art: Image = SpritePipeline.stretch(image)

	assert_float(Palette.luminance(art.get_pixel(7, 0))).is_greater(before)
	assert_float(Palette.luminance(art.get_pixel(7, 0))).is_greater(0.8)
	assert_float(Palette.luminance(art.get_pixel(0, 0))).is_less(0.2)
	# Warm stays warm: the values are scaled rather than added to.
	assert_bool(art.get_pixel(7, 0).r > art.get_pixel(7, 0).b).is_true()


func test_stretching_leaves_a_picture_of_one_value_alone() -> void:
	var flat: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	flat.fill(Color(0.3, 0.3, 0.3))
	# Compared against what the image actually stores, which is eight bits a
	# channel rather than the float it was written with.
	assert_that(SpritePipeline.stretch(flat).get_pixel(1, 1)).is_equal(flat.get_pixel(1, 1))


func test_a_frame_is_drawn_in_a_few_colours_rather_than_a_hundred() -> void:
	var palette: Palette = _palette()
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			image.set_pixel(x, y, palette.colors[(x + y * 16) % palette.size()])

	var reduced: Image = SpritePipeline.reduce(image, 4)
	var seen: Dictionary = {}
	for y in 16:
		for x in 16:
			seen[reduced.get_pixel(x, y).to_rgba32()] = true
	assert_int(seen.size()).is_less_equal(4)
	# And what survives is still palette colours, not averages of them.
	for colour: int in seen.keys():
		assert_bool(palette.contains(Color(colour))).is_true()


func test_a_frame_already_simple_enough_is_left_alone() -> void:
	var palette: Palette = _palette()
	var image: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(palette.colors[5])
	image.set_pixel(0, 0, palette.colors[20])
	var reduced: Image = SpritePipeline.reduce(image, 8)
	assert_that(reduced.get_pixel(0, 0)).is_equal(palette.colors[20])
	assert_that(reduced.get_pixel(2, 2)).is_equal(palette.colors[5])
