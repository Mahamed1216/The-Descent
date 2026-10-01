class_name SpentPropPainter
extends RefCounted
## What furniture looks like once somebody has been through it, so a floor can be read at
## a glance for what is already gone.
##
## Each keeps the footprint and the foot of what it was, so it stands exactly where it
## stood. Painted into the same atlas as the rest by [PropPainter], with its inks.


## Paints [param kind] if it is searched furniture, and says whether it was.
static func paint(canvas: Image, kind: StringName, inks: PropPainter.Inks) -> bool:
	match kind:
		&"sarcophagus_open":
			_sarcophagus_open(canvas, inks)
		&"tomb_open":
			_tomb_open(canvas, inks)
		&"weapon_rack_empty":
			_weapon_rack_empty(canvas, inks)
		&"armour_stand_bare":
			_armour_stand_bare(canvas, inks)
		&"weapon_table_empty":
			_weapon_table_empty(canvas, inks)
		&"potion_shelf_empty":
			_potion_shelf_empty(canvas, inks)
		&"bone_shelf_empty":
			_bone_shelf_empty(canvas, inks)
		_:
			return false
	return true


## The coffin once searched: its lid shoved askew across the foot end, the dark inside
## open, and what is left of whoever lay in it in the dust.
static func _sarcophagus_open(canvas: Image, inks: PropPainter.Inks) -> void:
	# The walls of the coffin round the open hollow.
	PixelCanvas.box(canvas, Rect2i(2, 8, 92, 38), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 14, 80, 28), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(8, 14, 80, 3), inks.stone_deep)
	# Bones in the dust: the skull at the head end, long bones along the body.
	PropPainter.skull(canvas, Vector2i(12, 24), inks)
	PixelCanvas.fill(canvas, Rect2i(24, 28, 20, 2), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(26, 32, 22, 2), inks.bone)
	PixelCanvas.px(canvas, 26, 32, inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(50, 30, 12, 2), inks.bone_shadow)
	# The lid, pushed off to lie across the foot at a slant.
	for row in 24:
		var left: int = 50 + row / 2
		var colour: Color = inks.stone_light if row < 3 else inks.stone_mid
		PixelCanvas.fill(canvas, Rect2i(left, 2 + row, 93 - left, 1), colour)
		PixelCanvas.px(canvas, left, 2 + row, inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(62, 26, 31, 2), inks.stone_dark)
	# The front, as when it was shut.
	PixelCanvas.fill(canvas, Rect2i(2, 46, 92, 18), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(2, 46, 92, 2), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(10, 50, 34, 10), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(52, 50, 34, 10), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(2, 64, 92, 2), inks.stone_deep)


## The tomb once searched: its slab shoved back askew, and the bed under it open to the
## dark, with the bones of its occupant still in it.
static func _tomb_open(canvas: Image, inks: PropPainter.Inks) -> void:
	# Dais and chest, as when it was shut.
	PixelCanvas.box(
		canvas, Rect2i(2, 64, 108, 26), inks.stone_mid, inks.stone_dark, inks.stone_deep
	)
	PixelCanvas.box(
		canvas, Rect2i(8, 56, 96, 12), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.box(
		canvas, Rect2i(12, 34, 88, 26), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.fill(canvas, Rect2i(20, 40, 26, 14), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(66, 40, 26, 14), inks.stone_dark)
	# The top of the chest open: a dark bed with the bones in it.
	PixelCanvas.box(
		canvas, Rect2i(12, 16, 88, 20), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.fill(canvas, Rect2i(18, 20, 76, 12), inks.outline)
	PropPainter.skull(canvas, Vector2i(22, 22), inks)
	PixelCanvas.fill(canvas, Rect2i(32, 26, 24, 2), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(36, 29, 20, 2), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(60, 27, 14, 2), inks.bone_shadow)
	# The slab, shoved back and hanging over the far side.
	for row in 16:
		var left: int = 36 + row
		var colour: Color = inks.stone_light if row < 2 else inks.stone_mid
		PixelCanvas.fill(canvas, Rect2i(left, 2 + row, 109 - left, 1), colour)
		PixelCanvas.px(canvas, left, 2 + row, inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(52, 18, 57, 2), inks.stone_dark)


## The rack with nothing in it: the frame, and one broken strap hanging off a rail.
static func _weapon_rack_empty(canvas: Image, inks: PropPainter.Inks) -> void:
	for x in [6, 56]:
		PixelCanvas.fill(canvas, Rect2i(x, 6, 6, 42), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(x, 6, 2, 42), inks.wood_light)
	for y in [14, 36]:
		PixelCanvas.fill(canvas, Rect2i(6, y, 56, 4), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(6, y, 56, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(30, 18, 2, 12), inks.cloth_shadow)
	PixelCanvas.fill(canvas, Rect2i(30, 28, 4, 2), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(6, 46, 56, 2), inks.wood_dark)


## The stand stripped: its foot, its post and the crosspiece the armour hung from.
static func _armour_stand_bare(canvas: Image, inks: PropPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(10, 70, 20, 6), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(8, 74, 24, 2), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(18, 10, 4, 62), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(18, 10, 2, 62), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(6, 28, 28, 4), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(6, 28, 28, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(14, 6, 12, 6), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(14, 6, 12, 2), inks.wood)


## The bench bare, with the pale marks where the weapons lay.
static func _weapon_table_empty(canvas: Image, inks: PropPainter.Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 14, 92, 22), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 36, 8, 16), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(82, 36, 8, 16), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(12, 22, 40, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(16, 31, 36, 1), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(68, 20, 2, 12), inks.wood_light)


## The shelves bare but for a flask on its side and the rings where the others stood.
static func _potion_shelf_empty(canvas: Image, inks: PropPainter.Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 2, 92, 76), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 6, 84, 68), inks.wood_dark)
	for shelf in [30, 54, 72]:
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 84, 4), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 84, 2), inks.wood_light)
	for x in [14, 46, 78]:
		PixelCanvas.fill(canvas, Rect2i(x, 29, 6, 1), inks.wood_light)
	# One flask left, fallen on its side.
	PixelCanvas.fill(canvas, Rect2i(34, 46, 18, 8), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(34, 46, 18, 2), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(52, 48, 4, 4), inks.copper)


## The niche emptied: bare stone shelves, one skull left behind and a few small bones.
static func _bone_shelf_empty(canvas: Image, inks: PropPainter.Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 2, 64, 72), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 6, 56, 64), inks.stone_deep)
	for shelf in [26, 48, 68]:
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 56, 4), inks.stone_mid)
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 56, 2), inks.stone_light)
	PropPainter.skull(canvas, Vector2i(44, 36), inks)
	PixelCanvas.fill(canvas, Rect2i(12, 64, 10, 2), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(30, 65, 6, 2), inks.bone)
