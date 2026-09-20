extends GdUnitTestSuite
## The animation contract every character is drawn to, and how a sheet is cut.


func test_the_poses_are_the_ones_the_art_direction_asks_for() -> void:
	# Few and short on purpose: what a creature is about to do has to read in a
	# torch's circle, at thirty two pixels.
	assert_int(CharacterFrames.frames_in(&"idle")).is_equal(2)
	assert_int(CharacterFrames.frames_in(&"walk")).is_equal(4)
	assert_int(CharacterFrames.frames_in(&"attack")).is_equal(3)
	assert_int(CharacterFrames.frames_in(&"block")).is_equal(1)
	assert_int(CharacterFrames.frames_in(&"hit")).is_equal(1)
	assert_int(CharacterFrames.frames_in(&"death")).is_equal(3)
	assert_int(CharacterFrames.frames_in(&"dance")).is_equal(0)


func test_three_facings_are_drawn_and_west_is_east_mirrored() -> void:
	assert_array(CharacterFrames.FACINGS).contains_exactly([&"north", &"east", &"south"])
	assert_bool(CharacterFrames.is_mirrored(&"west")).is_true()
	assert_bool(CharacterFrames.is_mirrored(&"east")).is_false()
	assert_that(CharacterFrames.name_of(&"walk", &"west")).is_equal(&"walk_east")
	assert_that(CharacterFrames.name_of(&"walk", &"north")).is_equal(&"walk_north")


func test_west_and_east_share_their_frames() -> void:
	assert_that(CharacterFrames.cell_of(&"attack", &"west", 1)).is_equal(
		CharacterFrames.cell_of(&"attack", &"east", 1)
	)


func test_every_pose_of_every_drawn_facing_has_a_row_of_its_own() -> void:
	var seen: Dictionary = {}
	for facing in CharacterFrames.FACINGS:
		for pose: StringName in CharacterFrames.POSES.keys():
			var row: int = CharacterFrames.cell_of(pose, facing, 0).y
			(
				assert_bool(seen.has(row))
				. override_failure_message(
					"%s %s shares a row with %s" % [pose, facing, seen.get(row, "")]
				)
				. is_false()
			)
			seen[row] = "%s %s" % [pose, facing]
	assert_int(seen.size()).is_equal(CharacterFrames.rows())


func test_a_frame_never_leaves_its_sheet() -> void:
	var cell: Vector2i = Vector2i(48, 44)
	var sheet: Vector2i = CharacterFrames.sheet_size(cell)
	for facing in CharacterFrames.FACINGS:
		for pose: StringName in CharacterFrames.POSES.keys():
			for frame in CharacterFrames.frames_in(pose):
				var at: Vector2i = CharacterFrames.cell_of(pose, facing, frame) * cell
				assert_bool(Rect2i(Vector2i.ZERO, sheet).encloses(Rect2i(at, cell))).is_true()


func test_a_sheet_says_how_it_is_cut() -> void:
	# The cell size is read back from the sheet rather than stored beside it, so
	# the two can never disagree.
	var cell: Vector2i = Vector2i(34, 40)
	assert_that(CharacterFrames.cell_in(CharacterFrames.sheet_size(cell))).is_equal(cell)


func test_a_sprite_is_hung_from_the_feet() -> void:
	var cell: Vector2i = Vector2i(40, 44)
	var offset: Vector2 = CharacterFrames.sprite_offset(cell)
	assert_float(offset.x).is_equal(-20.0)
	# The bottom of the cell is below the feet by the foot margin, so a body that
	# has fallen over has somewhere to lie without moving where anyone stands.
	assert_float(offset.y).is_equal(-float(cell.y - CharacterFrames.FOOT_MARGIN))


func test_built_frames_carry_every_animation_at_the_right_length() -> void:
	var cell: Vector2i = Vector2i(32, 36)
	var frames: SpriteFrames = CharacterFrames.build(_painted(cell), cell)

	assert_bool(frames.has_animation(&"default")).is_false()
	for name in CharacterFrames.animation_names():
		assert_bool(frames.has_animation(name)).is_true()
	for facing in CharacterFrames.FACINGS:
		for pose: StringName in CharacterFrames.POSES.keys():
			var name: StringName = CharacterFrames.name_of(pose, facing)
			assert_int(frames.get_frame_count(name)).is_equal(CharacterFrames.frames_in(pose))


func test_a_swing_and_a_death_play_once_and_walking_loops() -> void:
	var cell: Vector2i = Vector2i(16, 16)
	var frames: SpriteFrames = CharacterFrames.build(_painted(cell), cell)
	assert_bool(frames.get_animation_loop(&"walk_east")).is_true()
	assert_bool(frames.get_animation_loop(&"attack_east")).is_false()
	(
		assert_bool(frames.get_animation_loop(&"death_south"))
		. override_failure_message("a body gets up again")
		. is_false()
	)


## A sheet with only some of its poses painted, the state a character is in while
## its art is still being made.
func _half_filled(cell: Vector2i) -> ImageTexture:
	var size: Vector2i = CharacterFrames.sheet_size(cell)
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for facing in CharacterFrames.FACINGS:
		for pose: StringName in [&"idle", &"walk"]:
			for frame in CharacterFrames.frames_in(pose):
				var at: Vector2i = CharacterFrames.cell_of(pose, facing, frame) * cell
				image.fill_rect(Rect2i(at + Vector2i(2, 2), cell - Vector2i(4, 4)), Color.WHITE)
	return ImageTexture.create_from_image(image)


func test_a_pose_nobody_has_drawn_yet_borrows_its_idle() -> void:
	# Otherwise a character with half a sheet vanishes the moment it swings.
	var cell: Vector2i = Vector2i(20, 24)
	var frames: SpriteFrames = CharacterFrames.build(_half_filled(cell), cell)

	assert_int(frames.get_frame_count(&"walk_east")).is_equal(CharacterFrames.frames_in(&"walk"))
	(
		assert_int(frames.get_frame_count(&"attack_east"))
		. override_failure_message("an undrawn pose left the character with no frames at all")
		. is_equal(CharacterFrames.frames_in(&"idle"))
	)

	# And it is the idle's own art, from the same facing.
	var borrowed: AtlasTexture = frames.get_frame_texture(&"attack_east", 0) as AtlasTexture
	var idle: AtlasTexture = frames.get_frame_texture(&"idle_east", 0) as AtlasTexture
	assert_that(borrowed.region).is_equal(idle.region)


func test_a_finished_sheet_keeps_every_pose_of_its_own() -> void:
	var cell: Vector2i = Vector2i(20, 24)
	var size: Vector2i = CharacterFrames.sheet_size(cell)
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var frames: SpriteFrames = CharacterFrames.build(ImageTexture.create_from_image(image), cell)

	for facing in CharacterFrames.FACINGS:
		for pose: StringName in CharacterFrames.POSES.keys():
			var name: StringName = CharacterFrames.name_of(pose, facing)
			assert_int(frames.get_frame_count(name)).is_equal(CharacterFrames.frames_in(pose))
	var swing: AtlasTexture = frames.get_frame_texture(&"attack_south", 0) as AtlasTexture
	assert_that(swing.region.position).is_equal(
		Vector2(CharacterFrames.cell_of(&"attack", &"south", 0) * cell)
	)


## A sheet with every cell painted, which is what a finished character has.
func _painted(cell: Vector2i) -> ImageTexture:
	var size: Vector2i = CharacterFrames.sheet_size(cell)
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)


func test_a_pose_that_holds_says_so() -> void:
	# Read every frame by CharacterArt, because Godot reports a finished
	# animation as not playing and it would otherwise be started again.
	for pose in [&"attack", &"hit", &"death"]:
		(
			assert_bool(CharacterFrames.plays_once(pose))
			. override_failure_message("%s should hold rather than repeat" % pose)
			. is_true()
		)
	for pose in [&"idle", &"walk", &"block"]:
		assert_bool(CharacterFrames.plays_once(pose)).is_false()


func test_the_poses_that_hold_are_the_ones_that_do_not_loop() -> void:
	# Two lists of the same fact would drift. This is the one that would show it.
	var frames: SpriteFrames = CharacterFrames.build(null, Vector2i(64, 64))
	for facing in CharacterFrames.FACINGS:
		for pose: StringName in CharacterFrames.POSES.keys():
			var name: StringName = CharacterFrames.name_of(pose, facing)
			(
				assert_bool(frames.get_animation_loop(name))
				. override_failure_message("%s loops when plays_once says it holds" % name)
				. is_equal(not CharacterFrames.plays_once(pose))
			)
