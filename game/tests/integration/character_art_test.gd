extends GdUnitTestSuite
## How a character is drawn while its sheet does not exist yet, and how it is drawn
## once it does.
##
## Sheets arrive one character at a time, each approved before the next is made, so
## "not there yet" is a state the game spends this whole pass in. It has to stay
## playable and reviewable throughout: a character with no sheet keeps the
## placeholder silhouette that Phase 1 shipped.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const RATTLER: String = "res://src/resources/enemies/skeleton_rattler.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(77)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


## A sheet made here rather than loaded, so the wiring can be tested without
## shipping art that nobody approved.
func _sheet(cell: Vector2i) -> ImageTexture:
	var size: Vector2i = CharacterFrames.sheet_size(cell)
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.6, 0.5, 0.4))
	return ImageTexture.create_from_image(image)


func _sprite(cell: Vector2i) -> AnimatedSprite2D:
	var sprite: AnimatedSprite2D = auto_free(AnimatedSprite2D.new())
	sprite.sprite_frames = CharacterFrames.build(_sheet(cell), cell)
	_root.add_child(sprite)
	return sprite


func test_a_character_with_no_sheet_keeps_its_placeholder() -> void:
	assert_object(CharacterArt.sheet_for(&"no_such_character")).is_null()
	assert_object(CharacterArt.frames_for(&"no_such_character")).is_null()
	assert_object(CharacterArt.frames_for(&"")).is_null()


func test_the_player_draws_itself_until_it_has_a_sheet() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	await get_tree().process_frame

	var visual: Node2D = player.get_node("Visual")
	var sheeted: bool = CharacterArt.sheet_for(&"player") != null
	(
		assert_bool(visual.get_node_or_null("Sheet") != null)
		. override_failure_message("the player's art and its sheet disagree")
		. is_equal(sheeted)
	)
	assert_bool(visual.visible).is_true()


func test_a_creature_draws_itself_until_it_has_a_sheet() -> void:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(RATTLER) as EnemyDefinition
	_root.add_child(enemy)
	await get_tree().process_frame

	var visual: Node2D = enemy.get_node("Visual")
	var sheeted: bool = CharacterArt.sheet_for(enemy.definition.id) != null
	assert_bool(visual.get_node_or_null("Sheet") != null).is_equal(sheeted)


func test_a_sheet_is_hung_from_the_feet_and_drawn_like_the_rest_of_the_world() -> void:
	# No material and no canvas layer: a character is covered by darkness and by
	# the shadow overlay exactly as the floor it stands on is.
	var cell: Vector2i = Vector2i(40, 44)
	var sprite: AnimatedSprite2D = _sprite(cell)
	sprite.offset = CharacterFrames.sprite_offset(cell)

	assert_object(sprite.material).is_null()
	assert_float(sprite.offset.y).is_less(0.0)
	assert_float(sprite.offset.x).is_equal(-float(cell.x) * 0.5)


func test_playing_a_pose_picks_its_animation_and_mirrors_the_west() -> void:
	var sprite: AnimatedSprite2D = _sprite(Vector2i(24, 28))

	CharacterArt.play(sprite, &"walk", &"east")
	assert_str(String(sprite.animation)).is_equal("walk_east")
	assert_bool(sprite.flip_h).is_false()

	CharacterArt.play(sprite, &"walk", &"west")
	(
		assert_str(String(sprite.animation))
		. override_failure_message("west should be east, mirrored")
		. is_equal("walk_east")
	)
	assert_bool(sprite.flip_h).is_true()

	CharacterArt.play(sprite, &"attack", &"north")
	assert_str(String(sprite.animation)).is_equal("attack_north")
	assert_bool(sprite.flip_h).is_false()


func test_a_pose_the_sheet_does_not_have_leaves_the_last_one_playing() -> void:
	var sprite: AnimatedSprite2D = _sprite(Vector2i(24, 28))
	CharacterArt.play(sprite, &"idle", &"south")
	CharacterArt.play(sprite, &"somersault", &"south")
	assert_str(String(sprite.animation)).is_equal("idle_south")


func test_a_heading_becomes_one_of_the_four_facings() -> void:
	assert_that(CharacterArt.facing_of(Vector2.ZERO)).is_equal(&"south")
	assert_that(CharacterArt.facing_of(Vector2(0.0, -1.0))).is_equal(&"north")
	assert_that(CharacterArt.facing_of(Vector2(0.0, 1.0))).is_equal(&"south")
	assert_that(CharacterArt.facing_of(Vector2(1.0, 0.0))).is_equal(&"east")
	assert_that(CharacterArt.facing_of(Vector2(-1.0, 0.0))).is_equal(&"west")
	# A diagonal reads side on: that is the facing with the most to look at, and
	# the one whose swing is easiest to judge.
	assert_that(CharacterArt.facing_of(Vector2(1.0, -1.0))).is_equal(&"east")
	assert_that(CharacterArt.facing_of(Vector2(-1.0, 1.0))).is_equal(&"west")


func test_a_death_plays_once_and_stays_where_it_stopped() -> void:
	# The bug this is here for: a skeleton died, crumbled, and then died again,
	# for ever. Godot reports a finished animation as not playing, the visual
	# asks for its pose every frame, and `play` restarted anything that had
	# stopped - which was only ever visible on the poses meant to hold.
	var cell: Vector2i = Vector2i(64, 64)
	var sprite: AnimatedSprite2D = _sprite(cell)

	CharacterArt.play(sprite, &"death", &"south")
	assert_bool(sprite.is_playing()).is_true()

	# Let it run out, the way a real death does. Waited on the clock rather than
	# on a frame count, because a headless frame is not a sixtieth of a second.
	await get_tree().create_timer(1.0).timeout
	assert_bool(sprite.is_playing()).is_false()

	var resting: int = sprite.frame
	# Asked again and again, exactly as the visual asks every frame.
	for i in 5:
		CharacterArt.play(sprite, &"death", &"south")
		await get_tree().process_frame

	(
		assert_bool(sprite.is_playing())
		. override_failure_message("the death animation started itself again")
		. is_false()
	)
	assert_int(sprite.frame).is_equal(resting)


func test_a_pose_that_loops_is_still_kept_running() -> void:
	# The other half: the restart is what keeps a walk going, so removing it
	# entirely would have traded one bug for another.
	var sprite: AnimatedSprite2D = _sprite(Vector2i(64, 64))
	CharacterArt.play(sprite, &"walk", &"south")
	sprite.stop()

	CharacterArt.play(sprite, &"walk", &"south")
	assert_bool(sprite.is_playing()).is_true()


func test_a_body_found_already_fallen_rests_where_its_fall_ended() -> void:
	# Online, a body that fell out of sight is drawn lying when it comes into sight, rather than
	# seen to fall again from its feet (decision 0055).
	var found: AnimatedSprite2D = _sprite(Vector2i(64, 64))
	CharacterArt.play(found, &"death", &"south", false, INF)
	var last: int = found.sprite_frames.get_frame_count(found.animation) - 1
	assert_int(found.frame).is_equal(last)
	await get_tree().process_frame
	CharacterArt.play(found, &"death", &"south", false, INF)
	assert_int(found.frame).is_equal(last)

	# Seen to die, it falls from its feet; and a pose that loops is never moved on by it.
	var seen: AnimatedSprite2D = _sprite(Vector2i(64, 64))
	CharacterArt.play(seen, &"death", &"south")
	assert_int(seen.frame).is_equal(0)
	var walking: AnimatedSprite2D = _sprite(Vector2i(64, 64))
	CharacterArt.play(walking, &"walk", &"south", false, INF)
	assert_int(walking.frame).is_equal(0)


func test_changing_pose_after_a_death_still_works() -> void:
	# Holding must not mean stuck: a corpse that is reused, or a character that
	# is revived in some later mode, has to be able to move again.
	var sprite: AnimatedSprite2D = _sprite(Vector2i(64, 64))
	CharacterArt.play(sprite, &"death", &"south")
	await get_tree().create_timer(1.0).timeout

	CharacterArt.play(sprite, &"idle", &"south")
	assert_str(sprite.animation).is_equal(CharacterFrames.name_of(&"idle", &"south"))
	assert_bool(sprite.is_playing()).is_true()
