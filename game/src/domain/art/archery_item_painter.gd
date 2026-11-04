class_name ArcheryItemPainter
extends RefCounted
## Paints the Ranger's bow and a bundle of arrows. Decision 0070.
##
## In the same hand as [ItemPainter]'s blades: the locked palette, one pixel of margin for the
## outline, the footprint the item takes in the pack. The bow is a stave bent like a bracket with
## its string straight beside it and a leather grip at its middle; the arrows are four shafts tied
## at the waist, iron heads up and fletching down.

## Every item this paints.
const ITEMS: Array[StringName] = [&"hunting_bow", &"arrows"]


## Whether [param id] is the bow or the arrows.
static func paints(id: StringName) -> bool:
	return ITEMS.has(id)


static func paint(canvas: Image, id: StringName, inks: ItemPainter.Inks) -> void:
	match id:
		&"hunting_bow":
			_bow(canvas, inks)
		&"arrows":
			_arrows(canvas, inks)


## One cell across and three down: the stave bows out to the left, the string runs straight down
## the right from tip to tip.
static func _bow(canvas: Image, inks: ItemPainter.Inks) -> void:
	var top: int = 3
	var bottom: int = 62
	for y in range(top, bottom + 1):
		var t: float = float(y - top) / float(bottom - top)
		var x: int = roundi(13.0 - 8.0 * sin(PI * t))
		PixelCanvas.fill(canvas, Rect2i(x, y, 3, 1), inks.wood)
		PixelCanvas.px(canvas, x, y, inks.wood_light)
		PixelCanvas.px(canvas, x + 2, y, inks.wood_dark)
	# Horn nocks at each tip, where the string is tied.
	PixelCanvas.fill(canvas, Rect2i(13, 2, 4, 3), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(13, 61, 4, 3), inks.bone)
	PixelCanvas.line(canvas, Vector2i(16, 5), Vector2i(16, 60), inks.wax)
	# The grip, wound in leather, where the stave is thickest.
	PixelCanvas.fill(canvas, Rect2i(4, 27, 5, 12), inks.cloth)
	for y in range(28, 39, 3):
		PixelCanvas.fill(canvas, Rect2i(4, y, 5, 1), inks.cloth_dark)


## One cell: three shafts fanned out from where they are tied, heads up and fletching down.
static func _arrows(canvas: Image, inks: ItemPainter.Inks) -> void:
	for index in 3:
		var spread: int = (index - 1) * 5
		var head: Vector2i = Vector2i(11 + spread, 4)
		var foot: Vector2i = Vector2i(11 + spread / 2, 18)
		PixelCanvas.line(canvas, foot, head, inks.wood_light)
		# An iron point, a little wider than the shaft.
		PixelCanvas.fill(canvas, Rect2i(head.x - 1, head.y - 1, 3, 2), inks.iron_light)
		PixelCanvas.px(canvas, head.x, head.y - 2, inks.iron_light)
		PixelCanvas.px(canvas, head.x + 1, head.y, inks.iron)
		# Two feathers either side of the foot.
		PixelCanvas.fill(canvas, Rect2i(foot.x - 1, foot.y - 2, 1, 3), inks.cloth)
		PixelCanvas.fill(canvas, Rect2i(foot.x + 1, foot.y - 2, 1, 3), inks.cloth)
		PixelCanvas.px(canvas, foot.x, foot.y + 1, inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(7, 12, 9, 2), inks.cloth_dark)
