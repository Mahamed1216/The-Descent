class_name CharacterArt
extends RefCounted
## Finds a character's sheet, and drives a sprite from what the character is doing.
##
## Sheets arrive one at a time: the player first, then each creature, each one
## approved before the next is made. So everything here is written for art that is
## not there yet. A character with no sheet keeps its placeholder silhouette, and
## the game stays playable and reviewable throughout.
##
## Nothing is cached across sheets being replaced, because the whole point of this
## pass is looking at a character, changing it and looking again.

const SHEET_DIR: String = "res://assets/characters"


## The frames for [param id], or nothing if that character has no sheet yet.
##
## Cut from the sheet together with its normal map, so a torch lights the side of a
## body that faces it and leaves the far side dark, whichever way the body is turned.
static func frames_for(id: StringName) -> SpriteFrames:
	var sheet: Texture2D = sheet_for(id)
	if sheet == null:
		return null
	var lit: Texture2D = LitTexture.load_from(_path_of(id))
	return CharacterFrames.build(lit, CharacterFrames.cell_in(sheet.get_size()))


## The sheet for [param id], or nothing.
static func sheet_for(id: StringName) -> Texture2D:
	if id == &"":
		return null
	var path: String = _path_of(id)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


static func _path_of(id: StringName) -> String:
	return "%s/%s.png" % [SHEET_DIR, id]


## Builds the sprite for [param id] under [param parent], or nothing if that
## character has no sheet yet.
##
## Nearest filtering and no material: a character is drawn like everything else in
## the world, so darkness and the shadow overlay cover it.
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
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.offset = CharacterFrames.sprite_offset(CharacterFrames.cell_in(sheet_for(id).get_size()))
	parent.add_child(sprite)
	return sprite


## Plays [param pose] on [param sprite], facing [param facing].
##
## West is east mirrored, so the sprite is flipped rather than given frames of its
## own; see [CharacterFrames].
static func play(
	sprite: AnimatedSprite2D, pose: StringName, facing: StringName, restart: bool = false
) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return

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
