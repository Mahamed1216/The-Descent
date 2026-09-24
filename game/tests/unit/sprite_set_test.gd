extends GdUnitTestSuite
## Frames of one character, handled as a set rather than one at a time.
##
## A strip arrives holding several figures and has to be found rather than
## measured, and once it is, three things have to be decided once for everything
## the character is drawn doing: how large they are, how brightly they are lit, and
## which few colours they are painted in. Decided a frame at a time, each of the
## three produces the same fault, which is a delver who changes as they move.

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


func test_frames_of_one_animation_share_a_scale() -> void:
	# A walk cycle is a character whose legs lift, so the frames with a raised knee
	# are shorter. Cleaned one at a time they would each be scaled up to the same
	# height, and the character would pulse as it walked.
	var palette: Palette = _palette()
	var tall: Image = Image.create(60, 240, false, Image.FORMAT_RGBA8)
	tall.fill(Color(0, 0, 0, 0))
	tall.fill_rect(Rect2i(10, 0, 40, 240), Color(0.55, 0.42, 0.3))
	var short: Image = Image.create(60, 240, false, Image.FORMAT_RGBA8)
	short.fill(Color(0, 0, 0, 0))
	short.fill_rect(Rect2i(10, 60, 40, 180), Color(0.55, 0.42, 0.3))

	var cleaned: Array[Image] = SpritePipeline.clean_frames([tall, short], palette, 32)
	assert_int(cleaned.size()).is_equal(2)
	assert_int(cleaned[0].get_height()).is_between(32, 34)
	(
		assert_int(cleaned[1].get_height())
		. override_failure_message("the shorter frame was stretched to match the taller one")
		. is_less(cleaned[0].get_height())
	)
	# Three quarters as tall before, three quarters as tall after.
	assert_float(float(cleaned[1].get_height()) / float(cleaned[0].get_height())).is_between(
		0.7, 0.85
	)


func test_cleaning_one_frame_is_the_same_as_cleaning_a_set_of_one() -> void:
	var palette: Palette = _palette()
	var alone: Image = SpritePipeline.clean(_generated(96), palette, 24)
	var together: Array[Image] = SpritePipeline.clean_frames([_generated(96)], palette, 24)
	assert_that(alone.get_data()).is_equal(together[0].get_data())


func test_frames_of_one_character_are_lit_and_coloured_as_one() -> void:
	# Two frames of the same body, one of which catches a highlight. Lit one at a
	# time, the frame without it is stretched further than the frame with it, and
	# the same leather comes out a different colour: a delver who changes colour as
	# they move.
	var palette: Palette = _palette()
	var leather: Color = Color(0.32, 0.24, 0.16)
	var plain: Image = Image.create(64, 128, false, Image.FORMAT_RGBA8)
	plain.fill(Color(0, 0, 0, 0))
	plain.fill_rect(Rect2i(8, 0, 48, 128), leather)
	var lit: Image = Image.create(64, 128, false, Image.FORMAT_RGBA8)
	lit.fill(Color(0, 0, 0, 0))
	lit.fill_rect(Rect2i(8, 0, 48, 128), leather)
	lit.fill_rect(Rect2i(8, 0, 48, 24), Color(0.9, 0.86, 0.8))

	var frames: Array[Image] = [plain, lit]
	var cleaned: Array[Image] = SpritePipeline.clean_frames(frames, palette, 32)
	var below: int = cleaned[0].get_height() - 6
	(
		assert_that(cleaned[0].get_pixel(cleaned[0].get_width() / 2, below))
		. override_failure_message("the same leather came out two colours")
		. is_equal(cleaned[1].get_pixel(cleaned[1].get_width() / 2, below))
	)


func test_one_stray_pixel_does_not_decide_how_a_character_is_lit() -> void:
	# Taken as the plain darkest and brightest, a single spark off a pauldron says
	# the character already fills the range and the stretch quietly does nothing.
	var image: Image = Image.create(10, 10, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.4, 0.4, 0.4))
	image.set_pixel(0, 0, Color(1, 1, 1))
	image.set_pixel(9, 9, Color(0, 0, 0))

	var frames: Array[Image] = [image]
	var trimmed: Vector2 = SpritePipeline.value_range(frames, 0.05)
	assert_float(trimmed.x).is_greater(0.1)
	assert_float(trimmed.y).is_less(0.9)

	var whole: Vector2 = SpritePipeline.value_range(frames, 0.0)
	assert_float(whole.x).is_less(0.05)
	assert_float(whole.y).is_greater(0.9)


func test_a_figure_is_measured_by_what_it_paints_rather_than_by_its_height() -> void:
	# A sword raised over the head makes a frame taller without making the delver
	# bigger. Sized by height, the character would shrink the moment they swung.
	var standing: Image = Image.create(64, 128, false, Image.FORMAT_RGBA8)
	standing.fill(Color(0, 0, 0, 0))
	standing.fill_rect(Rect2i(20, 60, 24, 60), Color(0.5, 0.4, 0.3))
	var swinging: Image = Image.create(64, 128, false, Image.FORMAT_RGBA8)
	swinging.fill(Color(0, 0, 0, 0))
	swinging.fill_rect(Rect2i(20, 60, 24, 60), Color(0.5, 0.4, 0.3))
	swinging.fill_rect(Rect2i(30, 8, 3, 52), Color(0.8, 0.8, 0.85))

	var still: Array[Image] = [standing]
	var swung: Array[Image] = [swinging]
	assert_int(SpritePipeline.group_height(swung)).is_greater(
		SpritePipeline.group_height(still) * 3 / 2
	)
	(
		assert_float(SpritePipeline.figure_measure(swung) / SpritePipeline.figure_measure(still))
		. override_failure_message("a raised sword was mistaken for a bigger character")
		. is_between(0.9, 1.1)
	)


func test_a_set_scaled_to_its_own_height_comes_back_the_size_it_went_in() -> void:
	# What [method group_height] reports is the height the cleanup scales from, so
	# a second measure of the same thing can never disagree with it.
	var palette: Palette = _palette()
	var tall: Image = Image.create(60, 240, false, Image.FORMAT_RGBA8)
	tall.fill(Color(0, 0, 0, 0))
	tall.fill_rect(Rect2i(10, 20, 40, 200), Color(0.55, 0.42, 0.3))

	var frames: Array[Image] = [tall]
	var height: int = SpritePipeline.group_height(frames)
	assert_int(height).is_equal(200)
	var cleaned: Array[Image] = SpritePipeline.clean_frames(frames, palette, height)
	# One pixel either side, which is the room the outline goes in.
	assert_int(cleaned[0].get_height()).is_equal(height + 2)


func test_a_strip_is_cut_where_it_is_empty_rather_than_into_equal_columns() -> void:
	# A generated strip never spaces its figures evenly, so equal columns cut a
	# cloak in half. Two figures here, one of them off centre.
	var strip: Image = Image.create(200, 60, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.1, 0.5, 0.7))
	strip.fill_rect(Rect2i(10, 8, 40, 48), Color(0.6, 0.45, 0.3))
	strip.fill_rect(Rect2i(120, 4, 30, 52), Color(0.6, 0.45, 0.3))

	var figures: Array[Image] = SpritePipeline.split_strip(strip)
	assert_int(figures.size()).is_equal(2)
	assert_int(figures[0].get_width()).is_equal(40)
	assert_int(figures[1].get_width()).is_equal(30)


func test_the_shades_kept_span_the_range_rather_than_crowding_its_middle() -> void:
	# The rule that made characters look like mud: a figure's shading extremes are
	# the least used parts of it, so keeping the most used colours keeps eight mid
	# tones and throws away exactly the contrast that makes a shape read. Here the
	# mid tone covers most of the picture and the light and dark are a few pixels
	# each, which is what a lit shoulder and a shadowed fold actually are.
	var palette: Palette = _palette()
	var image: Image = Image.create(20, 20, false, Image.FORMAT_RGBA8)
	image.fill(palette.nearest(Color("#5a463c")))
	for x in 20:
		image.set_pixel(x, 0, palette.nearest(Color("#eed5a0")))
		image.set_pixel(x, 19, palette.nearest(Color("#151512")))
	for y in range(1, 19):
		image.set_pixel(0, y, palette.nearest(Color("#8f6e4f")))

	var frames: Array[Image] = [image]
	var reduced: Array[Image] = SpritePipeline.finish_frames(frames, palette, Vector2(0.0, 1.0))
	var darkest: float = 1.0
	var brightest: float = 0.0
	for y in reduced[0].get_height():
		for x in reduced[0].get_width():
			var pixel: Color = reduced[0].get_pixel(x, y)
			# The outline is drawn darker than the body on purpose, so it is left out:
			# it would widen the range whatever the reduction had kept.
			if pixel.a <= 0.0 or _on_the_edge(reduced[0], x, y):
				continue
			darkest = minf(darkest, Palette.luminance(pixel))
			brightest = maxf(brightest, Palette.luminance(pixel))
	(
		assert_float(brightest - darkest)
		. override_failure_message("the reduction kept only the middle of the range")
		. is_greater(0.35)
	)


func test_no_light_is_painted_into_a_character() -> void:
	# A character is lit by the scene through its normal map. A rim lifted on the
	# upper left and dropped on the lower right, which the cleanup used to paint in,
	# would say the light was always up there whichever side the torch is on: a body
	# of one colour comes out of the cleanup as one colour, edge and middle alike.
	var palette: Palette = _palette()
	var leather: Color = palette.nearest(Color("#5a463c"))
	var body: Image = Image.create(12, 12, false, Image.FORMAT_RGBA8)
	body.fill(Color(0, 0, 0, 0))
	body.fill_rect(Rect2i(2, 2, 8, 8), leather)

	var frames: Array[Image] = [body]
	var finished: Image = SpritePipeline.finish_frames(frames, palette, Vector2(0.0, 1.0))[0]
	var inside: Rect2i = finished.get_used_rect().grow(-1)
	var first: Color = finished.get_pixelv(inside.position)
	for y in range(inside.position.y, inside.end.y):
		for x in range(inside.position.x, inside.end.x):
			(
				assert_that(finished.get_pixel(x, y))
				. override_failure_message("light was painted into the body at %d,%d" % [x, y])
				. is_equal(first)
			)


func test_a_pixel_hanging_off_a_body_by_one_neighbour_is_a_fray() -> void:
	var body: Image = Image.create(6, 6, false, Image.FORMAT_RGBA8)
	body.fill(Color(0, 0, 0, 0))
	body.fill_rect(Rect2i(1, 1, 3, 3), Color("#5a463c"))
	body.set_pixel(4, 2, Color("#5a463c"))

	var firmed: Image = SpritePipeline.unfray(body)
	(
		assert_float(firmed.get_pixel(4, 2).a)
		. override_failure_message("the silhouette kept a pixel hanging off it")
		. is_equal(0.0)
	)
	assert_float(firmed.get_pixel(2, 2).a).is_equal(1.0)


func test_a_kept_colour_is_never_trimmed_as_a_fray() -> void:
	# An eye can sit at the very edge of a face with one neighbour.
	var eye: Color = Color("#f2b85a")
	var body: Image = Image.create(6, 6, false, Image.FORMAT_RGBA8)
	body.fill(Color(0, 0, 0, 0))
	body.fill_rect(Rect2i(1, 1, 3, 3), Color("#5a463c"))
	body.set_pixel(4, 2, eye)

	var firmed: Image = SpritePipeline.unfray(body, PackedColorArray([eye]))
	assert_float(firmed.get_pixel(4, 2).a).is_equal(1.0)


func test_a_colour_too_rare_to_survive_can_be_kept_anyway() -> void:
	# A creature's eyes are two pixels out of hundreds, so they are never among the
	# most used colours and are the first thing the cut to a few shades loses. They
	# are also the one colour on a creature the game reads back: the glint an
	# alerted creature shows in the dark is drawn in exactly this colour.
	var palette: Palette = _palette()
	var body: Image = Image.create(40, 40, false, Image.FORMAT_RGBA8)
	body.fill(Color(0, 0, 0, 0))
	for y in 40:
		for x in 40:
			body.set_pixel(x, y, palette.colors[12 + (x + y) % 16])
	var amber: Color = Color(0.95, 0.72, 0.35)
	body.set_pixel(18, 8, amber)
	body.set_pixel(21, 8, amber)

	var frames: Array[Image] = [body]
	var kept: Array[Image] = SpritePipeline.finish_frames(
		frames, palette, Vector2(0.0, 1.0), PackedColorArray([amber])
	)

	# Exactly the palette's nearest to what the definition asks for, rather than
	# merely something of about that brightness: the glint drawn in the dark beside
	# it is that colour to the byte.
	var wanted: Color = palette.nearest(amber)
	(
		assert_bool(_holds(kept[0], wanted))
		. override_failure_message("the creature lost its eyes")
		. is_true()
	)
	# And kept through the clean up passes, which would otherwise take two pixels
	# that nothing beside them agrees with as dirt.
	assert_int(_count(kept[0], wanted)).is_greater_equal(2)


func test_a_kept_colour_is_put_on_the_palette_like_everything_else() -> void:
	# Keeping a colour is not a hole in the palette rule: what is kept is the
	# palette's nearest, so nothing on a sheet is ever off it.
	var palette: Palette = _palette()
	var body: Image = Image.create(20, 20, false, Image.FORMAT_RGBA8)
	for y in 20:
		for x in 20:
			body.set_pixel(x, y, palette.colors[(x + y) % palette.size()])
	var nowhere_near: Color = Color(0.13, 0.99, 0.51)

	var frames: Array[Image] = [body]
	var kept: Array[Image] = SpritePipeline.finish_frames(
		frames, palette, Vector2(0.0, 1.0), PackedColorArray([nowhere_near])
	)
	for y in kept[0].get_height():
		for x in kept[0].get_width():
			var pixel: Color = kept[0].get_pixel(x, y)
			if pixel.a > 0.0:
				assert_bool(palette.contains(pixel)).is_true()


## Whether a pixel touches a clear one or the frame's edge, which is where the outline
## is drawn.
func _on_the_edge(frame: Image, x: int, y: int) -> bool:
	for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var at: Vector2i = Vector2i(x, y) + step
		if at.x < 0 or at.y < 0 or at.x >= frame.get_width() or at.y >= frame.get_height():
			return true
		if frame.get_pixelv(at).a <= 0.0:
			return true
	return false


## How many pixels of a colour a frame holds.
func _count(frame: Image, colour: Color) -> int:
	var found: int = 0
	for y in frame.get_height():
		for x in frame.get_width():
			var pixel: Color = frame.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.is_equal_approx(colour):
				found += 1
	return found


## Whether a frame holds a colour anywhere.
func _holds(frame: Image, colour: Color) -> bool:
	for y in frame.get_height():
		for x in frame.get_width():
			var pixel: Color = frame.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.is_equal_approx(colour):
				return true
	return false


func test_a_blade_reaching_across_a_gap_does_not_weld_two_figures_together() -> void:
	# A sword held out at full extension crosses the space between two frames. Cut
	# on the columns that hold nothing at all, the two come out as one figure twice
	# as wide as the character.
	var strip: Image = Image.create(200, 60, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.1, 0.5, 0.7))
	strip.fill_rect(Rect2i(10, 8, 40, 48), Color(0.6, 0.45, 0.3))
	strip.fill_rect(Rect2i(120, 4, 30, 52), Color(0.6, 0.45, 0.3))
	strip.fill_rect(Rect2i(50, 30, 70, 2), Color(0.8, 0.8, 0.85))

	assert_int(SpritePipeline.split_strip(strip).size()).is_equal(1)
	(
		assert_int(SpritePipeline.split_strip(strip, SpritePipeline.NARROWEST, 0.1).size())
		. override_failure_message("the blade still held the two frames together")
		. is_equal(2)
	)


func test_a_piece_that_has_come_off_a_body_stays_with_it() -> void:
	# The case a dead creature makes: its skull rolls clear of the heap it came out
	# of, a hand's width away, and it is still that body. Cut on empty columns alone
	# it is a figure of its own, and the frame after it loses its head.
	var strip: Image = Image.create(300, 60, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.1, 0.5, 0.7))
	strip.fill_rect(Rect2i(10, 30, 60, 26), Color(0.7, 0.66, 0.5))
	strip.fill_rect(Rect2i(78, 40, 14, 14), Color(0.7, 0.66, 0.5))
	strip.fill_rect(Rect2i(200, 8, 40, 48), Color(0.7, 0.66, 0.5))

	assert_int(SpritePipeline.split_strip(strip).size()).is_equal(3)
	var whole: Array[Image] = SpritePipeline.split_strip(strip, SpritePipeline.NARROWEST, 0.0, 0.05)
	(
		assert_int(whole.size())
		. override_failure_message("the skull was cut off the body it belongs to")
		. is_equal(2)
	)
	# And the body it rejoined is as wide as the two pieces and the gap together.
	assert_int(whole[0].get_width()).is_equal(82)
	assert_int(whole[1].get_width()).is_equal(40)


func test_speckle_between_figures_is_not_mistaken_for_one() -> void:
	var strip: Image = Image.create(200, 60, false, Image.FORMAT_RGBA8)
	strip.fill(Color(0.1, 0.5, 0.7))
	strip.fill_rect(Rect2i(10, 8, 40, 48), Color(0.6, 0.45, 0.3))
	strip.set_pixel(90, 30, Color(0.2, 0.2, 0.2))
	assert_int(SpritePipeline.split_strip(strip).size()).is_equal(1)
