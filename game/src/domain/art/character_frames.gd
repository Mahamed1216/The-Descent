class_name CharacterFrames
extends RefCounted
## What every character in the game is drawn doing, and where each frame sits on
## its sheet.
##
## One contract for the player and for every creature, so a sheet can be dropped
## in without deciding any of this again. `ART_DIRECTION.md` asks for one
## animation standard; this is it.
##
## Three facings are drawn and the fourth is the second one mirrored. Top down art
## at this scale reads the same from the left as from the right, and drawing west
## separately would double the work and halve the consistency. The scene mirrors
## it with [member Sprite2D.flip_h].
##
## Poses are few and short on purpose: what a creature is about to do has to be
## readable in a torch's circle, at thirty two pixels, in a room where the player
## may only ever see two frames of it.

## Each pose and how many frames it runs for.
const POSES: Dictionary = {
	&"idle": 2,
	&"walk": 4,
	&"attack": 3,
	&"block": 1,
	&"hit": 1,
	&"death": 3,
}

## Poses that play once and stop rather than looping. Death holds its last frame:
## a body stays on the floor, and the floor is read by its bodies.
const ONCE: Array[StringName] = [&"attack", &"hit", &"death"]

## How fast each pose runs, in frames per second.
const SPEEDS: Dictionary = {
	&"idle": 2.0,
	&"walk": 8.0,
	&"attack": 12.0,
	&"block": 1.0,
	&"hit": 6.0,
	&"death": 6.0,
}

## The facings that are drawn. West is [constant MIRRORED] mirrored.
const FACINGS: Array[StringName] = [&"north", &"east", &"south"]

## The facing west is drawn from.
const MIRRORED: StringName = &"east"

## Widest pose on the sheet, which is how many columns it has.
const COLUMNS: int = 4

## Space kept either side of a character in its cell, so a swing or a stagger has
## somewhere to go without being clipped.
const SIDE_MARGIN: int = 16

## Space kept under a character's feet, so a cell can hold a body that has fallen
## over without moving where the standing ones stand.
const FOOT_MARGIN: int = 12


## Whether [param pose] is meant to finish and hold rather than repeat.
##
## Asked by [CharacterArt] every frame, because a finished animation reports
## itself as not playing and would otherwise be started again - which is a
## skeleton that dies, crumbles, and then dies again for ever.
static func plays_once(pose: StringName) -> bool:
	return ONCE.has(pose)


## Every animation name a sheet carries, in sheet order.
static func animation_names() -> Array[StringName]:
	var names: Array[StringName] = []
	for facing in FACINGS:
		for pose: StringName in POSES.keys():
			names.append(name_of(pose, facing))
	return names


## The animation name for a pose and a facing, as [SpriteFrames] knows it.
static func name_of(pose: StringName, facing: StringName) -> StringName:
	return StringName("%s_%s" % [pose, _drawn_facing(facing)])


## Whether a facing is drawn by mirroring the one beside it.
static func is_mirrored(facing: StringName) -> bool:
	return facing == &"west"


## How many frames a pose runs for, or zero if it is not a pose.
static func frames_in(pose: StringName) -> int:
	return POSES.get(pose, 0)


## Rows on a sheet: one per pose per drawn facing.
static func rows() -> int:
	return FACINGS.size() * POSES.size()


## Where a frame sits on the sheet, in cells.
static func cell_of(pose: StringName, facing: StringName, frame: int) -> Vector2i:
	var drawn: StringName = _drawn_facing(facing)
	var row: int = FACINGS.find(drawn) * POSES.size() + POSES.keys().find(pose)
	return Vector2i(clampi(frame, 0, COLUMNS - 1), row)


## A [SpriteFrames] over [param sheet], cut into [param cell] sized frames.
##
## Only the drawn facings get animations. West is the same animation as east with
## the sprite mirrored, which is the scene's job.
##
## A sheet lit through a normal map arrives as a [CanvasTexture]. Its frames are cut
## from it whole, so each frame carries its normals, and what is drawn is read from the
## picture inside it.
##
## Or from [param drawn_from], cut into [param drawn_cell] sized frames, when that is
## given: a detailed sheet is compressed for the graphics card and cannot be read back,
## and the pixel sheet it was cut beside holds exactly the same poses.
static func build(
	sheet: Texture2D, cell: Vector2i, drawn_from: Image = null, drawn_cell: Vector2i = Vector2i.ZERO
) -> SpriteFrames:
	var frames: SpriteFrames = SpriteFrames.new()
	frames.remove_animation(&"default")
	var painted: Texture2D = sheet
	if sheet is CanvasTexture:
		painted = (sheet as CanvasTexture).diffuse_texture
	var drawn: Image = drawn_from
	var probe_cell: Vector2i = drawn_cell if drawn_from != null else cell
	if drawn == null and painted != null:
		drawn = painted.get_image()

	for facing in FACINGS:
		for pose: StringName in POSES.keys():
			var name: StringName = name_of(pose, facing)
			frames.add_animation(name)
			frames.set_animation_speed(name, SPEEDS.get(pose, 6.0))
			frames.set_animation_loop(name, not ONCE.has(pose))

			# A sheet is filled in a pose at a time, so a pose nobody has drawn yet
			# borrows the idle of its own facing. Half a sheet then reads as a
			# character who has not learnt to swing rather than one who vanishes
			# mid-swing.
			var source: StringName = pose if _is_drawn(drawn, pose, facing, probe_cell) else &"idle"
			for frame in frames_in(source):
				var atlas: AtlasTexture = AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(Vector2(cell_of(source, facing, frame) * cell), Vector2(cell))
				frames.add_frame(name, atlas)
	return frames


## Whether anything is painted in a pose's first cell.
##
## Read from the sheet itself rather than recorded beside it: a sheet that has been
## repainted says what it holds, and a list kept somewhere else does not.
static func _is_drawn(sheet: Image, pose: StringName, facing: StringName, cell: Vector2i) -> bool:
	if sheet == null:
		return true
	var at: Rect2i = Rect2i(cell_of(pose, facing, 0) * cell, cell)
	if not Rect2i(Vector2i.ZERO, sheet.get_size()).encloses(at):
		return false
	return not sheet.get_region(at).is_invisible()


## The size a sheet must be for [param cell] sized frames.
static func sheet_size(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x * COLUMNS, cell.y * rows())


## Where a cell is drawn from, for a sprite whose origin is the character's feet. A sheet
## drawn [param detail] times the size has its margin under the feet that much larger.
static func sprite_offset(cell: Vector2i, detail: int = 1) -> Vector2:
	return Vector2(-float(cell.x) * 0.5, -float(cell.y - FOOT_MARGIN * detail))


## The cell size a sheet of [param size] is cut into.
##
## Read back from the sheet rather than stored beside it: the layout is fixed, so
## the sheet's own dimensions already say how big a frame is, and a number kept in
## a second place is a number that can disagree.
static func cell_in(size: Vector2i) -> Vector2i:
	return Vector2i(size.x / COLUMNS, size.y / rows())


static func _drawn_facing(facing: StringName) -> StringName:
	return MIRRORED if is_mirrored(facing) else facing
