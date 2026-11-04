class_name MagicItemPainter
extends RefCounted
## Paints the Mystic's ash staff and a mana draught. Decision 0071. The novice's robe is painted
## by [ItemPainter] with the other soft armour, in its own colours.
##
## In the same hand as the rest: the locked palette, a pixel of margin for the outline, the
## footprint the item takes in the pack.

## Every item this paints.
const ITEMS: Array[StringName] = [&"ash_staff", &"mana_draught"]


## Whether [param id] is the staff or the draught.
static func paints(id: StringName) -> bool:
	return ITEMS.has(id)


static func paint(canvas: Image, id: StringName, inks: ItemPainter.Inks) -> void:
	match id:
		&"ash_staff":
			_staff(canvas, inks)
		&"mana_draught":
			_mana_draught(canvas, inks)


## One cell across and three down: a pale ash shaft, a knot of root at the head holding a stone
## that keeps a little light, and a binding where the hand goes.
static func _staff(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(9, 14, 4, 50), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(9, 14, 1, 50), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(12, 14, 1, 50), inks.wood)
	# The knot: roots curled round the stone.
	PixelCanvas.curve(canvas, Vector2i(9, 16), Vector2i(5, 5), Vector2(-2.0, 1.0), inks.wood_light)
	PixelCanvas.curve(canvas, Vector2i(12, 16), Vector2i(16, 4), Vector2(2.0, 1.0), inks.wood_light)
	PixelCanvas.curve(canvas, Vector2i(10, 14), Vector2i(11, 2), Vector2(1.0, 0.0), inks.wood)
	PixelCanvas.ellipse(canvas, Vector2i(11, 8), Vector2i(3, 3), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(10, 6, 2, 2), inks.glass_light)
	# The binding.
	PixelCanvas.fill(canvas, Rect2i(8, 34, 6, 8), inks.cloth)
	for y in range(35, 42, 3):
		PixelCanvas.fill(canvas, Rect2i(8, y, 6, 1), inks.cloth_dark)


## A flask like a healing draught's, holding something pale and blue.
static func _mana_draught(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(9, 2, 4, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(9, 4, 4, 4), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(11, 13), Vector2i(7, 6), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(11, 14), Vector2i(6, 5), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(6, 16, 11, 2), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(7, 10, 1, 3), inks.wax)
	PixelCanvas.px(canvas, 8, 9, inks.wax)
