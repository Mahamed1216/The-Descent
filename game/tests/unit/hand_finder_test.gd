extends GdUnitTestSuite
## Finding the hands a carried light goes in, on the real player sheet and on
## pictures drawn for the purpose.

const SHEET: String = "res://assets/characters/player.png"

var _sheet: Image
var _cell: Vector2i


func before() -> void:
	_sheet = Image.load_from_file(ProjectSettings.globalize_path(SHEET))
	_sheet.convert(Image.FORMAT_RGBA8)
	_cell = CharacterFrames.cell_in(_sheet.get_size())


func _hands(pose: StringName, facing: StringName, frame: int) -> Array[HandFinder.Hand]:
	var at: Rect2i = Rect2i(CharacterFrames.cell_of(pose, facing, frame) * _cell, _cell)
	return HandFinder.hands_in(_sheet, at)


## A dark figure with warm, bright patches at [param patches], each 3 by 3.
func _figure(patches: Array[Vector2i]) -> Image:
	var picture: Image = Image.create_empty(40, 60, false, Image.FORMAT_RGBA8)
	picture.fill_rect(Rect2i(10, 5, 20, 50), Color(0.25, 0.18, 0.12))
	for patch in patches:
		picture.fill_rect(Rect2i(patch, Vector2i(3, 3)), Color(0.86, 0.66, 0.48))
	return picture


func test_skin_is_warm_and_bright_and_leather_is_not() -> void:
	assert_bool(HandFinder.is_skin(Color(0.86, 0.66, 0.48))).is_true()
	# The hood: the same hue as skin, far darker.
	assert_bool(HandFinder.is_skin(Color(0.56, 0.42, 0.31))).is_false()
	# A glint on iron: bright, and grey.
	assert_bool(HandFinder.is_skin(Color(0.85, 0.85, 0.86))).is_false()
	assert_bool(HandFinder.is_skin(Color(0.86, 0.66, 0.48, 0.0))).is_false()


func test_both_hands_show_when_the_player_faces_the_viewer() -> void:
	var hands: Array[HandFinder.Hand] = _hands(&"idle", &"south", 0)
	assert_int(hands.size()).is_equal(2)
	# The light goes in the character's left, which is the right of the screen.
	var chosen: HandFinder.Hand = HandFinder.light_hand(hands, &"south")
	assert_float(chosen.grip.x).is_greater(float(_cell.x) * 0.5)


func test_side_on_the_light_goes_in_the_hand_out_in_front() -> void:
	for frame in CharacterFrames.frames_in(&"walk"):
		var hands: Array[HandFinder.Hand] = _hands(&"walk", &"east", frame)
		var chosen: HandFinder.Hand = HandFinder.light_hand(hands, &"east")
		if chosen == null:
			continue
		for hand in hands:
			assert_float(chosen.grip.x).is_greater_equal(hand.grip.x)


func test_every_walking_frame_seen_from_the_front_or_side_has_a_hand() -> void:
	# The frames a torch is carried through most of the time. A missing hand here
	# would leave the torch where the last frame put it, beside the arm.
	var missing: Array[String] = []
	for facing: StringName in [&"south", &"east"]:
		for pose: StringName in [&"idle", &"walk"]:
			for frame in CharacterFrames.frames_in(pose):
				if HandFinder.light_hand(_hands(pose, facing, frame), facing) == null:
					missing.append("%s %s %d" % [facing, pose, frame])
	(
		assert_array(missing)
		. override_failure_message("no hand found in %s" % ", ".join(missing))
		. is_empty()
	)


func test_a_face_seen_side_on_is_not_a_hand() -> void:
	# The face is warm and bright as well, and sits above the band hands hang in.
	var picture: Image = _figure([Vector2i(20, 8), Vector2i(26, 32)])
	var hands: Array[HandFinder.Hand] = HandFinder.hands_in(picture, Rect2i(0, 0, 40, 60))
	assert_int(hands.size()).is_equal(1)
	assert_vector(hands[0].grip).is_equal(Vector2(27.5, 33.5))
	assert_that(hands[0].bounds).is_equal(Rect2i(26, 32, 3, 3))


func test_a_lone_glint_is_not_a_hand() -> void:
	var picture: Image = _figure([])
	picture.set_pixel(20, 30, Color(0.86, 0.66, 0.48))
	assert_array(HandFinder.hands_in(picture, Rect2i(0, 0, 40, 60))).is_empty()


func test_nothing_painted_has_no_hands() -> void:
	var blank: Image = Image.create_empty(20, 20, false, Image.FORMAT_RGBA8)
	assert_array(HandFinder.hands_in(blank, Rect2i(0, 0, 20, 20))).is_empty()
	assert_object(HandFinder.light_hand([], &"south")).is_null()


func test_facing_away_the_light_goes_in_the_hand_on_the_left() -> void:
	var left: HandFinder.Hand = HandFinder.Hand.new(Vector2(10, 30), Rect2i(9, 29, 3, 3), 9)
	var right: HandFinder.Hand = HandFinder.Hand.new(Vector2(30, 30), Rect2i(29, 29, 3, 3), 9)
	assert_object(HandFinder.light_hand([left, right], &"north")).is_same(left)
	assert_object(HandFinder.light_hand([left, right], &"south")).is_same(right)
