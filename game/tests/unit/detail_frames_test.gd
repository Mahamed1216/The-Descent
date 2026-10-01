extends GdUnitTestSuite
## The frames of the detailed sheets: the figure as it was generated, scaled smoothly, with
## the white it was generated against taken back out of its edge.

const WHITE: Color = Color(1.0, 1.0, 1.0)
const CLOAK: Color = Color(0.25, 0.18, 0.12)


## A dark square on clear ground, ringed by a pixel that is half the square and half the
## white it was drawn on: a generated figure's edge, lifted off its background.
func _lifted_figure(size: int = 24, edge: int = 4) -> Image:
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var blend: Color = CLOAK.lerp(WHITE, 0.5)
	for y in range(edge, size - edge):
		for x in range(edge, size - edge):
			var rim: bool = x == edge or y == edge or x == size - edge - 1 or y == size - edge - 1
			image.set_pixel(x, y, blend if rim else CLOAK)
	return image


func test_the_white_is_taken_back_out_of_a_figure_s_edge() -> void:
	var made: Image = DetailFrames.unmatte(_lifted_figure(), WHITE)
	var rim: Color = made.get_pixel(4, 12)
	# Half the pixel was the cloak: it is the cloak, covering half of itself.
	assert_float(rim.a).is_equal_approx(0.5, 0.03)
	assert_float(rim.r).is_equal_approx(CLOAK.r, 0.02)
	assert_float(rim.g).is_equal_approx(CLOAK.g, 0.02)
	assert_float(rim.b).is_equal_approx(CLOAK.b, 0.02)


func test_the_inside_of_a_figure_is_left_alone() -> void:
	var figure: Image = _lifted_figure()
	var made: Image = DetailFrames.unmatte(figure, WHITE)
	for at in [Vector2i(12, 12), Vector2i(6, 6), Vector2i(5, 12)]:
		assert_that(made.get_pixel(at.x, at.y)).is_equal(figure.get_pixel(at.x, at.y))
	# And the ground round it stays clear.
	assert_float(made.get_pixel(1, 1).a).is_equal(0.0)


func test_nothing_is_taken_out_when_the_background_is_not_known() -> void:
	var figure: Image = _lifted_figure()
	var made: Image = DetailFrames.unmatte(figure, Color(0, 0, 0, 0))
	assert_bool(made.get_data() == figure.get_data()).is_true()


func test_a_strand_too_thin_to_have_an_inside_is_kept() -> void:
	# A cloak's tatter or a sword's tip: one pixel wide, all edge, and all figure.
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in range(2, 14):
		image.set_pixel(8, y, CLOAK)
	var made: Image = DetailFrames.unmatte(image, WHITE)
	assert_that(made.get_pixel(8, 8)).is_equal(image.get_pixel(8, 8))


func test_a_figure_as_pale_as_its_background_is_left_as_it_is() -> void:
	# Nothing tells a near-white bone from the white it was drawn on, so nothing is
	# taken out of it rather than half of it at random.
	var bone: Color = Color(0.94, 0.93, 0.9)
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(4, 4, 8, 8), bone)
	var made: Image = DetailFrames.unmatte(image, WHITE)
	assert_bool(made.get_data() == image.get_data()).is_true()


func test_frames_reach_the_asked_height_on_one_shared_scale() -> void:
	var tall: Image = Image.create(40, 80, false, Image.FORMAT_RGBA8)
	tall.fill(Color(0, 0, 0, 0))
	tall.fill_rect(Rect2i(10, 0, 20, 80), CLOAK)
	var short: Image = Image.create(40, 80, false, Image.FORMAT_RGBA8)
	short.fill(Color(0, 0, 0, 0))
	short.fill_rect(Rect2i(10, 40, 20, 40), CLOAK)
	var frames: Array[Image] = DetailFrames.frames([tall, short], 200, Vector2(0.0, 1.0))
	assert_int(frames[0].get_height()).is_equal(200)
	# The crouch is half the stand, not stretched to match it.
	assert_int(frames[1].get_height()).is_equal(100)
	assert_int(frames[0].get_width()).is_equal(50)


func test_frames_keep_their_colours_and_soft_edges() -> void:
	# No palette and no hardening: a smooth ramp stays a ramp, and the edge of a figure
	# fades rather than stepping from solid to clear. Round, so there is an edge left once
	# it is cropped to what is drawn.
	var ramp: Image = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	ramp.fill(Color(0, 0, 0, 0))
	for y in range(8, 56):
		for x in range(8, 56):
			if Vector2(x, y).distance_to(Vector2(31.5, 31.5)) <= 24.0:
				ramp.set_pixel(x, y, Color(float(x) / 64.0, 0.3, float(y) / 64.0))
	var frame: Image = DetailFrames.frames([ramp], 96, Vector2(0.0, 1.0), WHITE)[0]
	var colours: Dictionary = {}
	var soft: int = 0
	for y in frame.get_height():
		for x in frame.get_width():
			var pixel: Color = frame.get_pixel(x, y)
			colours[pixel.to_rgba32()] = true
			if pixel.a > 0.05 and pixel.a < 0.95:
				soft += 1
	assert_int(colours.size()).is_greater(SpritePipeline.SHADES * 4)
	assert_int(soft).is_greater(0)


func test_a_figure_lifted_off_white_has_no_pale_rim_once_scaled() -> void:
	var source: Image = Image.create(120, 120, false, Image.FORMAT_RGBA8)
	source.fill(WHITE)
	# Drawn on white, anti aliased into it, as a generated figure is.
	for y in range(20, 100):
		for x in range(20, 100):
			var edge: bool = x == 20 or y == 20 or x == 99 or y == 99
			source.set_pixel(x, y, CLOAK.lerp(WHITE, 0.6) if edge else CLOAK)
	var lifted: Image = SpritePipeline.cut_background(source)
	var frame: Image = DetailFrames.frames([lifted], 40, Vector2(0.0, 1.0), WHITE)[0]
	var inside: float = Palette.luminance(frame.get_pixel(20, 20))
	var palest: float = 0.0
	for y in frame.get_height():
		for x in frame.get_width():
			var pixel: Color = frame.get_pixel(x, y)
			if pixel.a > 0.1:
				palest = maxf(palest, Palette.luminance(pixel))
	# Left in, the blend is more than half white and comes out a pale line round the cloak.
	assert_float(palest).is_less(inside + 0.08)
