class_name CraftItemPainter
extends RefCounted
## Paints the crucible's things: the shapes every reagent is drawn as, a recipe book and a torn
## page. Decision 0039.
##
## A reagent has no picture of its own. Each is drawn as one of a dozen shapes (a pinch of dust,
## a sprig, a vial, a shard) in its own colour, through [member ItemDefinition.look] and
## [member ItemDefinition.look_tint], as a new blade borrows a blade's picture. So the shapes
## are painted pale, in the bone and wax tones, for the tint to colour; the dark of a stopper
## or a binding stays dark under any tint.

## Every shape this paints, by the id a reagent's look names.
const SHAPES: Array[StringName] = [
	&"reagent_dust",
	&"reagent_herb",
	&"reagent_fungus",
	&"reagent_vial",
	&"reagent_crystal",
	&"reagent_orb",
	&"reagent_candle",
	&"reagent_thread",
	&"reagent_metal",
	&"reagent_scale",
	&"reagent_ember",
	&"recipe_page",
	&"recipe_book",
]


## Whether [param id] is one of the crucible's shapes.
static func paints(id: StringName) -> bool:
	return SHAPES.has(id)


static func paint(canvas: Image, id: StringName, inks: ItemPainter.Inks) -> void:
	match id:
		&"reagent_dust":
			_dust(canvas, inks)
		&"reagent_herb":
			_herb(canvas, inks)
		&"reagent_fungus":
			_fungus(canvas, inks)
		&"reagent_vial":
			_vial(canvas, inks)
		&"reagent_crystal":
			_crystal(canvas, inks)
		&"reagent_orb":
			_orb(canvas, inks)
		&"reagent_candle":
			_candle(canvas, inks)
		&"reagent_thread":
			_thread(canvas, inks)
		_:
			_paint_rest(canvas, id, inks)


static func _paint_rest(canvas: Image, id: StringName, inks: ItemPainter.Inks) -> void:
	match id:
		&"reagent_metal":
			_metal(canvas, inks)
		&"reagent_scale":
			_scale(canvas, inks)
		&"reagent_ember":
			_ember(canvas, inks)
		&"recipe_page":
			_page(canvas, inks)
		&"recipe_book":
			_book(canvas, inks)


## A heap of fine powder in a twist of cloth.
static func _dust(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 15), Vector2i(8, 4), inks.bone_shadow)
	PixelCanvas.ellipse(canvas, Vector2i(11, 13), Vector2i(6, 5), inks.bone)
	PixelCanvas.ellipse(canvas, Vector2i(10, 11), Vector2i(3, 3), inks.bone_light)
	for spot in [Vector2i(4, 17), Vector2i(17, 16), Vector2i(15, 6), Vector2i(6, 7)]:
		PixelCanvas.px(canvas, spot.x, spot.y, inks.bone)


## A sprig of something picked: a stem and five leaves.
static func _herb(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.line(canvas, Vector2i(10, 19), Vector2i(12, 3), inks.bone_shadow)
	for leaf in [Vector2i(7, 14), Vector2i(15, 12), Vector2i(7, 8), Vector2i(15, 6)]:
		PixelCanvas.ellipse(canvas, leaf, Vector2i(3, 2), inks.bone)
		PixelCanvas.px(canvas, leaf.x, leaf.y - 1, inks.bone_light)
	PixelCanvas.ellipse(canvas, Vector2i(12, 3), Vector2i(2, 2), inks.bone_light)


## Two mushrooms, the taller behind.
static func _fungus(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(12, 9, 3, 9), inks.wax)
	PixelCanvas.ellipse(canvas, Vector2i(13, 8), Vector2i(6, 3), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(10, 5, 5, 2), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(6, 13, 2, 6), inks.wax)
	PixelCanvas.ellipse(canvas, Vector2i(7, 13), Vector2i(4, 2), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(3, 18, 15, 1), inks.bone_shadow)


## A stoppered vial of something pale.
static func _vial(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(9, 2, 4, 3), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 5, 6, 13), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(8, 9, 6, 9), inks.wax)
	PixelCanvas.fill(canvas, Rect2i(8, 9, 6, 1), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(9, 6, 1, 10), inks.wax)


## A shard of something crystalline, catching the light on one face.
static func _crystal(canvas: Image, inks: ItemPainter.Inks) -> void:
	for row in range(0, 16):
		var half: int = 1 + row / 3 if row < 9 else 4 - (row - 9) / 2
		PixelCanvas.fill(canvas, Rect2i(11 - half, 3 + row, half * 2, 1), inks.bone)
		PixelCanvas.fill(canvas, Rect2i(11 - half, 3 + row, maxi(1, half / 2), 1), inks.wax)
	PixelCanvas.line(canvas, Vector2i(11, 4), Vector2i(11, 18), inks.bone_shadow)


## A round thing: an eye, a pearl, an egg.
static func _orb(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 11), Vector2i(7, 7), inks.bone)
	PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(5, 5), inks.bone_shadow)
	PixelCanvas.ellipse(canvas, Vector2i(10, 10), Vector2i(4, 4), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(7, 6, 2, 2), inks.wax)


## The stub of a candle, its wick still black.
static func _candle(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(7, 8, 8, 10), inks.wax)
	PixelCanvas.fill(canvas, Rect2i(7, 8, 2, 10), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(13, 10, 2, 8), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(10, 4, 2, 4), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(5, 18, 12, 2), inks.bone_shadow)


## A skein of thread, wound about itself.
static func _thread(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 11), Vector2i(7, 6), inks.bone)
	for turn in [Vector2i(5, 8), Vector2i(6, 11), Vector2i(7, 14)]:
		PixelCanvas.line(canvas, turn, turn + Vector2i(10, -3), inks.bone_light)
	PixelCanvas.curve(canvas, Vector2i(16, 15), Vector2i(20, 19), Vector2(1.0, 2.0), inks.bone)


## Filings and a sliver of bar, with a bright edge.
static func _metal(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(4, 7, 14, 6), inks.wax, inks.bone, inks.bone_shadow)
	for spot in [Vector2i(5, 16), Vector2i(9, 17), Vector2i(14, 16), Vector2i(17, 18)]:
		PixelCanvas.fill(canvas, Rect2i(spot, Vector2i(2, 1)), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(4, 7, 14, 1), inks.wax)


## A single overlapping scale, ridged.
static func _scale(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 10), Vector2i(7, 8), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(4, 2, 15, 4), Color(0, 0, 0, 0))
	PixelCanvas.ellipse(canvas, Vector2i(11, 11), Vector2i(4, 5), inks.bone_light)
	PixelCanvas.line(canvas, Vector2i(11, 6), Vector2i(11, 17), inks.bone_shadow)


## A coal that is never quite cold: dark, with light in its cracks.
static func _ember(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 12), Vector2i(7, 6), inks.bone_shadow)
	PixelCanvas.line(canvas, Vector2i(6, 10), Vector2i(12, 14), inks.wax)
	PixelCanvas.line(canvas, Vector2i(12, 14), Vector2i(16, 9), inks.bone_light)
	PixelCanvas.line(canvas, Vector2i(9, 16), Vector2i(12, 14), inks.bone)
	PixelCanvas.px(canvas, 12, 14, inks.wax)


## A page with a torn edge and lines of writing.
static func _page(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 3, 14, 16), inks.wax)
	for x in range(4, 18, 2):
		PixelCanvas.px(canvas, x, 18, Color(0, 0, 0, 0))
		PixelCanvas.px(canvas, x + 1, 17, inks.bone)
	for y in [6, 9, 12, 15]:
		PixelCanvas.fill(canvas, Rect2i(6, y, 9 - y % 4, 1), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(4, 3, 14, 1), inks.bone_light)


## A bound book, standing: a dark spine, a pale cover for the tint, and a clasp.
static func _book(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 3, 15, 38), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(4, 3, 3, 38), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(7, 3, 12, 2), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(7, 39, 12, 2), inks.bone_shadow)
	# A sigil on the cover and the clasp across the edge.
	PixelCanvas.ellipse(canvas, Vector2i(13, 16), Vector2i(3, 3), inks.bone_light)
	PixelCanvas.px(canvas, 13, 16, inks.outline)
	PixelCanvas.fill(canvas, Rect2i(16, 24, 3, 4), inks.gold)
	for y in [9, 30, 34]:
		PixelCanvas.fill(canvas, Rect2i(9, y, 7, 1), inks.bone_shadow)
