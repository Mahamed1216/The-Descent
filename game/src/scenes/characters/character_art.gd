class_name CharacterArt
extends RefCounted
## Finds a character's sheet, and drives a sprite from what the character is doing.
##
## Sheets arrive one at a time: the player first, then each creature, each one
## approved before the next is made. So everything here is written for art that is
## not there yet. A character with no sheet keeps its placeholder silhouette, and
## the game stays playable and reviewable throughout.
##
## Sheets themselves are not cached, because the whole point of this pass is looking
## at a character, changing it and looking again. Only where the hands are in each
## frame is kept, for the length of a session; see [method light_hand].
##
## A character with a detailed sheet is drawn from it: the same frames in full colour at
## [constant DETAIL] times the size, drawn smoothly at a [constant DETAIL]th of their size
## so the character stands exactly where its pixel sheet would. The world is rendered in
## 3D (decision 0020) and a pixel figure in it reads as a sprite pasted onto a rendered
## room; decision 0022. The pixel sheet is still what everything is measured from: where
## the hands are, which poses are drawn, and the normal map the detailed sheet is lit
## through, because the detailed sheet's cells are exactly the pixel sheet's scaled up.

const SHEET_DIR: String = "res://assets/characters"

## Where the detailed sheets are, each named as its pixel sheet is.
const DETAIL_DIR: String = "res://assets/characters/detail"

## How many times the size of its pixel sheet a detailed sheet is.
const DETAIL: int = 4

## The metadata a sheet carries: which character it draws, and the pose it was last told to
## play.
const CHARACTER: StringName = &"character"
const POSE: StringName = &"pose"

## Hands already found, by sheet, pose, drawn facing and frame, and the pictures they
## were found in. Finding a hand reads a few thousand pixels: nothing once, and too
## much to do every frame. Kept for the session only, so a sheet redrawn between runs
## has its hands found again.
static var _hands: Dictionary = {}
static var _pictures: Dictionary = {}


## The hand [param id] carries a light in, in frame [param frame] of [param pose]
## facing [param facing], in that frame's own pixels; or [code]null[/code] when the
## frame shows no hand to put one in.
##
## West is east mirrored, so its hand is east's hand, and whoever draws it mirrors
## it along with the sprite.
static func light_hand(
	id: StringName, pose: StringName, facing: StringName, frame: int
) -> HandFinder.Hand:
	var drawn: StringName = (
		CharacterFrames.MIRRORED if CharacterFrames.is_mirrored(facing) else facing
	)
	var key: String = "%s/%s/%s/%d" % [id, pose, drawn, frame]
	if _hands.has(key):
		return _hands[key]

	var hand: HandFinder.Hand = null
	var picture: Image = _picture_of(id)
	if picture != null:
		var cell: Vector2i = CharacterFrames.cell_in(picture.get_size())
		var at: Rect2i = Rect2i(CharacterFrames.cell_of(pose, drawn, frame) * cell, cell)
		if Rect2i(Vector2i.ZERO, picture.get_size()).encloses(at):
			hand = HandFinder.light_hand(HandFinder.hands_in(picture, at), drawn)
	_hands[key] = hand
	return hand


## The frames for [param id], or nothing if that character has no sheet yet.
##
## Cut from the sheet together with its normal map, so a torch lights the side of a
## body that faces it and leaves the far side dark, whichever way the body is turned.
##
## From the detailed sheet when there is one, lit through the pixel sheet's normal map,
## and told which poses are drawn by the pixel sheet: a detailed sheet is compressed for
## the graphics card and cannot be read back.
static func frames_for(id: StringName) -> SpriteFrames:
	var sheet: Texture2D = sheet_for(id)
	if sheet == null:
		return null
	var cell: Vector2i = CharacterFrames.cell_in(sheet.get_size())
	var detailed: Texture2D = detail_for(id)
	if detailed == null:
		return CharacterFrames.build(LitTexture.load_from(_path_of(id)), cell)
	var normal_path: String = LitTexture.normal_path_of(_path_of(id))
	var normal: Texture2D = (
		load(normal_path) as Texture2D if ResourceLoader.exists(normal_path) else null
	)
	return CharacterFrames.build(
		LitTexture.pair(detailed, normal), cell * DETAIL, _picture_of(id), cell
	)


## The sheet for [param id], or nothing.
static func sheet_for(id: StringName) -> Texture2D:
	if id == &"":
		return null
	var path: String = _path_of(id)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## The detailed sheet for [param id], or nothing when it has none, or when the one it has
## is not exactly [constant DETAIL] times the size of its pixel sheet: a pixel sheet cut
## again without its detailed one would otherwise be drawn from frames that no longer
## line up with it.
static func detail_for(id: StringName) -> Texture2D:
	var sheet: Texture2D = sheet_for(id)
	var path: String = detail_path_of(id)
	if sheet == null or not ResourceLoader.exists(path):
		return null
	var detailed: Texture2D = load(path) as Texture2D
	if detailed == null or Vector2i(detailed.get_size()) != Vector2i(sheet.get_size()) * DETAIL:
		return null
	return detailed


## Where the detailed sheet for [param id] is kept.
static func detail_path_of(id: StringName) -> String:
	return "%s/%s.png" % [DETAIL_DIR, id]


## Whether [param sprite] is drawn from a detailed sheet, smoothly, rather than from a
## pixel sheet pixel by pixel.
static func is_detailed(sprite: AnimatedSprite2D) -> bool:
	return sprite != null and sprite.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func _path_of(id: StringName) -> String:
	return "%s/%s.png" % [SHEET_DIR, id]


## The sheet for [param id] as pixels that can be read, or nothing.
static func _picture_of(id: StringName) -> Image:
	if _pictures.has(id):
		return _pictures[id]
	var picture: Image = null
	var sheet: Texture2D = sheet_for(id)
	if sheet != null:
		picture = sheet.get_image()
	if picture != null:
		if picture.is_compressed():
			picture.decompress()
		picture.convert(Image.FORMAT_RGBA8)
	_pictures[id] = picture
	return picture


## Builds the sprite for [param id] under [param parent], or nothing if that
## character has no sheet yet.
##
## No material: a character is drawn like everything else in the world, so darkness and
## the shadow overlay cover it. A pixel sheet is drawn pixel by pixel; a detailed one
## smoothly through its mipmaps, scaled down by [constant DETAIL] so the character is the
## size and stands on the spot its pixel sheet gives it.
##
## A body [param body_width] pixels across stands on a [ContactShadow] that wide and a
## little more, drawn under the sprite. None is drawn for a width of zero.
static func attach(parent: Node2D, id: StringName, body_width: float = 0.0) -> AnimatedSprite2D:
	var frames: SpriteFrames = frames_for(id)
	if frames == null:
		return null

	if body_width > 0.0:
		ContactShadow.attach(parent, body_width * ContactShadow.SPREAD)

	var sprite: AnimatedSprite2D = AnimatedSprite2D.new()
	sprite.name = "Sheet"
	sprite.sprite_frames = frames
	sprite.centered = false
	# Which character this is, for the 3D view to draw its model in place of the sheet.
	sprite.set_meta(CHARACTER, id)
	var cell: Vector2i = CharacterFrames.cell_in(sheet_for(id).get_size())
	if detail_for(id) != null:
		sprite.scale = Vector2.ONE / float(DETAIL)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.offset = CharacterFrames.sprite_offset(cell * DETAIL, DETAIL)
	else:
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.offset = CharacterFrames.sprite_offset(cell)
	parent.add_child(sprite)
	return sprite


## Plays [param pose] on [param sprite], facing [param facing].
##
## West is east mirrored, so the sprite is flipped rather than given frames of its
## own; see [CharacterFrames].
##
## A pose played once that begins now begins [param into] seconds through, as a body
## found already fallen lies where its fall ended; see [method fallen_for].
static func play(
	sprite: AnimatedSprite2D,
	pose: StringName,
	facing: StringName,
	restart: bool = false,
	into: float = 0.0
) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	# The pose asked for, whether or not the sheet draws it: a model may be animated in it.
	sprite.set_meta(POSE, pose)

	var animation: StringName = CharacterFrames.name_of(pose, facing)
	if not sprite.sprite_frames.has_animation(animation):
		return

	sprite.flip_h = CharacterFrames.is_mirrored(facing)
	if restart:
		sprite.play(animation)
		return

	# A pose that has run out is left where it stopped. Godot reports a finished
	# animation as not playing, and the caller asks every frame, so without this
	# a death plays, ends, is seen to have stopped, and is started again - a
	# skeleton crumbling over and over on the floor. It was only ever visible on
	# the poses meant to hold, because everything else loops.
	var same: bool = sprite.animation == animation
	if same and not sprite.is_playing() and CharacterFrames.plays_once(pose):
		return

	if not same or not sprite.is_playing():
		sprite.play(animation)
		if into > 0.0 and CharacterFrames.plays_once(pose):
			_begin_into(sprite, into)


## How long ago [param actor] began to fall, in seconds, where it says: a body that was
## already down when it came into sight online began long before (decision 0055). Nought
## for anything else, which is seen to fall from its feet.
static func fallen_for(actor: Node) -> float:
	if actor == null or not actor.has_method(&"fallen_for"):
		return 0.0
	return float(actor.call(&"fallen_for"))


## Moves [param sprite], just begun, [param seconds] through what it plays: past the end,
## it rests on the last frame.
static func _begin_into(sprite: AnimatedSprite2D, seconds: float) -> void:
	var count: int = sprite.sprite_frames.get_frame_count(sprite.animation)
	if count <= 0:
		return
	var frames: float = seconds * sprite.sprite_frames.get_animation_speed(sprite.animation)
	if frames >= float(count):
		sprite.set_frame_and_progress(count - 1, 1.0)
		return
	sprite.set_frame_and_progress(int(frames), frames - floorf(frames))


## Which of the four drawn directions a heading points in.
##
## Ties go to the horizontal, because a character walking a diagonal reads better
## side on: that is the facing with the most to look at, and the one whose swing
## is easiest to judge.
static func facing_of(heading: Vector2) -> StringName:
	if heading.is_zero_approx():
		return &"south"
	if absf(heading.x) >= absf(heading.y):
		return &"east" if heading.x > 0.0 else &"west"
	return &"south" if heading.y > 0.0 else &"north"
