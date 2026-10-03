class_name DeepItemPainter
extends RefCounted
## The icons of what the deeper biomes give up, painted on the same locked palette and in the
## same hand as [ItemPainter]'s, which lays them out in the atlas and hands each one here.
## Kept apart only so neither file grows past what can be read at a sitting.


## Paints [param id]'s icon into [param canvas]; nothing for an item it does not know.
static func paint(canvas: Image, id: StringName, inks: ItemPainter.Inks) -> void:
	match id:
		&"antidote":
			_paint_antidote(canvas, inks)
		&"plague_mask":
			_paint_plague_mask(canvas, inks)
		&"rat_tail":
			_paint_rat_tail(canvas, inks)
		&"carrier_bile":
			_paint_bile(canvas, inks)
		&"spider_silk":
			_paint_silk(canvas, inks)
		&"venom_sac":
			_paint_venom_sac(canvas, inks)
		&"spider_spine":
			_paint_spine(canvas, inks)
		&"blacksteel_longsword":
			_paint_longsword(canvas, inks)
		&"royal_insignia":
			_paint_insignia(canvas, inks)
		&"drakefang_blade":
			_paint_drakefang(canvas, inks)
		&"dragon_scale":
			_paint_dragon_scale(canvas, inks)
		&"voidglass_dagger":
			_paint_voidglass(canvas, inks)
		&"blessed_water":
			_paint_blessed_water(canvas, inks)
		&"void_shard":
			_paint_void_shard(canvas, inks)
		&"oracle_brain":
			_paint_oracle_brain(canvas, inks)
		&"crown_of_the_last_king":
			_paint_crown(canvas, inks)
		&"gilded_idol":
			_paint_idol(canvas, inks)
		&"sunblade":
			_paint_sunblade(canvas, inks)
		&"lamp_of_the_ancients":
			_paint_ancient_lamp(canvas, inks)


# --- What the Plague Warrens give up ---------------------------------------------


## A squat flask of something green, its stopper waxed down.
static func _paint_antidote(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 2, 6, 2), inks.wax)
	PixelCanvas.fill(canvas, Rect2i(9, 4, 4, 3), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(4, 7, 14, 11), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(5, 10, 12, 7), inks.slime)
	PixelCanvas.fill(canvas, Rect2i(5, 10, 12, 1), inks.slime_light)
	PixelCanvas.fill(canvas, Rect2i(4, 18, 14, 1), inks.slime_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 8, 1, 3), inks.glass_light)


## A leather mask with a long beak stuffed with herbs, and two round glass eyes.
static func _paint_plague_mask(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(8, 8), Vector2i(6, 6), inks.wood_dark)
	PixelCanvas.ellipse(canvas, Vector2i(8, 7), Vector2i(5, 5), inks.wood)
	# The beak, curving down to the right.
	for x in range(11, 21):
		var drop: int = (x - 11) * (x - 11) / 10
		PixelCanvas.fill(canvas, Rect2i(x, 8 + drop, 1, maxi(1, 6 - (x - 11) / 2)), inks.wood)
		PixelCanvas.px(canvas, x, 8 + drop, inks.wood_light)
	PixelCanvas.ellipse(canvas, Vector2i(6, 6), Vector2i(2, 2), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(11, 6), Vector2i(2, 2), inks.glass)
	PixelCanvas.px(canvas, 5, 5, inks.glass_light)
	PixelCanvas.px(canvas, 10, 5, inks.glass_light)
	# The strap round the back of the head.
	PixelCanvas.fill(canvas, Rect2i(2, 11, 8, 1), inks.cloth_dark)


## A long scaly tail, cut at the root.
static func _paint_rat_tail(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.curve(canvas, Vector2i(3, 17), Vector2i(19, 4), Vector2(-4, -10), inks.flesh)
	PixelCanvas.curve(canvas, Vector2i(4, 17), Vector2i(19, 5), Vector2(-4, -10), inks.flesh)
	PixelCanvas.ellipse(canvas, Vector2i(4, 17), Vector2i(3, 2), inks.cloth)
	PixelCanvas.px(canvas, 3, 16, inks.rust_light)


## A stoppered jar of a plague carrier's bile, thick and faintly glowing.
static func _paint_bile(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(7, 2, 8, 3), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(4, 5, 14, 14), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(5, 8, 12, 10), inks.slime_dark)
	PixelCanvas.fill(canvas, Rect2i(5, 8, 12, 2), inks.slime)
	for spot in [Vector2i(8, 12), Vector2i(13, 14), Vector2i(10, 16)]:
		PixelCanvas.px(canvas, spot.x, spot.y, inks.slime_light)
	PixelCanvas.fill(canvas, Rect2i(5, 6, 1, 4), inks.glass_light)


# --- What the Spider Abyss gives up ----------------------------------------------


## A hank of pale silk, wound in a figure of eight and tied off.
static func _paint_silk(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(7, 11), Vector2i(5, 7), inks.wax)
	PixelCanvas.ellipse(canvas, Vector2i(15, 11), Vector2i(5, 7), inks.wax)
	PixelCanvas.ellipse(canvas, Vector2i(7, 11), Vector2i(2, 4), inks.bone)
	PixelCanvas.ellipse(canvas, Vector2i(15, 11), Vector2i(2, 4), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(10, 6, 2, 11), inks.cloth)
	PixelCanvas.line(canvas, Vector2i(3, 6), Vector2i(19, 16), inks.bone_light)


## A swollen purple sac with the stump of its duct.
static func _paint_venom_sac(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 12), Vector2i(8, 7), inks.cloth)
	PixelCanvas.ellipse(canvas, Vector2i(10, 11), Vector2i(6, 5), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(9, 10), Vector2i(2, 2), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(16, 3, 2, 4), inks.flesh)
	PixelCanvas.px(canvas, 17, 2, inks.cloth_dark)


## A jointed black spine, its plates and the spurs off each.
static func _paint_spine(canvas: Image, inks: ItemPainter.Inks) -> void:
	for plate in 6:
		var y: int = 3 + plate * 6
		PixelCanvas.ellipse(
			canvas, Vector2i(11, y + 2), Vector2i(5 - int(float(plate) / 3.0), 3), inks.iron_dark
		)
		PixelCanvas.fill(canvas, Rect2i(9, y, 4, 1), inks.iron_light)
		PixelCanvas.line(canvas, Vector2i(6, y + 3), Vector2i(2, y + 5), inks.iron)
		PixelCanvas.line(canvas, Vector2i(16, y + 3), Vector2i(20, y + 5), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(10, 38, 2, 4), inks.cloth)


# --- What the Black Fortress gives up --------------------------------------------


## A longsword of blacksteel: a long dark blade with a gold-wired grip and a gilt guard.
static func _paint_longsword(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 3, 6, 42), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(9, 1, 4, 2), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 3, 1, 42), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(10, 6, 2, 36), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(1, 45, 20, 3), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(8, 48, 6, 12), inks.cloth_dark)
	for y in range(49, 59, 3):
		PixelCanvas.fill(canvas, Rect2i(8, y, 6, 1), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(7, 60, 8, 4), inks.gold)


## A royal insignia: a crown over a tower, in gilt bronze.
static func _paint_insignia(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 11), Vector2i(9, 9), inks.gold)
	PixelCanvas.ellipse(canvas, Vector2i(11, 11), Vector2i(7, 7), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(8, 9, 6, 7), inks.gold)
	for x in [8, 10, 12]:
		PixelCanvas.fill(canvas, Rect2i(x, 8, 1, 1), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(7, 5, 8, 2), inks.bone_light)
	for x in [7, 10, 13]:
		PixelCanvas.px(canvas, x, 4, inks.bone_light)


# --- What the Dragon Crypt gives up ----------------------------------------------


## A blade worked from a drake's fang: curved ivory gone the colour of embers along its edge,
## on a wrapped grip.
static func _paint_drakefang(canvas: Image, inks: ItemPainter.Inks) -> void:
	for y in range(2, 44):
		var lean: int = (44 - y) * (44 - y) / 360
		PixelCanvas.fill(canvas, Rect2i(8 + lean, y, 5, 1), inks.bone)
		PixelCanvas.px(canvas, 8 + lean, y, inks.bone_light)
		PixelCanvas.px(canvas, 13 + lean, y, inks.rust_light)
	PixelCanvas.fill(canvas, Rect2i(3, 44, 16, 3), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(8, 47, 6, 13), inks.cloth)
	for y in range(48, 59, 3):
		PixelCanvas.fill(canvas, Rect2i(8, y, 6, 1), inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(7, 60, 8, 4), inks.bone_shadow)


## A single dragon scale, broad and ridged, red-bronze.
static func _paint_dragon_scale(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 10), Vector2i(8, 8), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(5, 12, 13, 6), inks.rust)
	PixelCanvas.ellipse(canvas, Vector2i(11, 9), Vector2i(5, 5), inks.rust_light)
	PixelCanvas.line(canvas, Vector2i(11, 3), Vector2i(11, 17), inks.gold)
	PixelCanvas.px(canvas, 8, 6, inks.bone_light)


# --- What the Void gives up ------------------------------------------------------


## A dagger of black void-glass with a violet edge, on a wrapped grip.
static func _paint_voidglass(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 3, 6, 22), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(9, 1, 4, 2), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(13, 3, 1, 22), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(8, 3, 1, 22), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(4, 25, 14, 3), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 28, 6, 11), inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(7, 39, 8, 3), inks.iron)


## A vial of blessed water, clear, with a cross on its seal.
static func _paint_blessed_water(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 2, 6, 3), inks.wax)
	PixelCanvas.fill(canvas, Rect2i(10, 1, 2, 5), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(9, 5, 4, 3), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(11, 13), Vector2i(6, 6), inks.glass_light)
	PixelCanvas.ellipse(canvas, Vector2i(11, 14), Vector2i(4, 4), inks.glass)
	PixelCanvas.px(canvas, 8, 11, inks.wax)


## A shard of the Void: a splinter of black glass with a light inside it.
static func _paint_void_shard(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.line(canvas, Vector2i(11, 1), Vector2i(17, 13), inks.outline)
	PixelCanvas.line(canvas, Vector2i(17, 13), Vector2i(11, 20), inks.outline)
	PixelCanvas.line(canvas, Vector2i(11, 20), Vector2i(5, 9), inks.outline)
	PixelCanvas.line(canvas, Vector2i(5, 9), Vector2i(11, 1), inks.outline)
	PixelCanvas.ellipse(canvas, Vector2i(11, 11), Vector2i(3, 5), inks.glass)
	PixelCanvas.px(canvas, 11, 10, inks.glass_light)


## A brain, grey and folded, faintly lit from within.
static func _paint_oracle_brain(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(22, 22), Vector2i(18, 15), inks.bone_shadow)
	PixelCanvas.ellipse(canvas, Vector2i(22, 21), Vector2i(16, 13), inks.flesh)
	for fold in 6:
		var x: int = 9 + fold * 5
		PixelCanvas.curve(
			canvas, Vector2i(x, 12), Vector2i(x + 3, 30), Vector2(4, 0), inks.bone_shadow
		)
	PixelCanvas.line(canvas, Vector2i(22, 8), Vector2i(22, 35), inks.cloth)
	PixelCanvas.ellipse(canvas, Vector2i(22, 21), Vector2i(3, 3), inks.glass_light)


# --- What the Ancient City gives up ----------------------------------------------


## A crown of gold, six points round a band, a red stone at its brow.
static func _paint_crown(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(6, 24, 32, 12), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(7, 25, 30, 10), inks.gold)
	for point in 6:
		var x: int = 7 + point * 6
		PixelCanvas.line(canvas, Vector2i(x, 25), Vector2i(x + 2, 12), inks.outline)
		PixelCanvas.line(canvas, Vector2i(x + 2, 12), Vector2i(x + 5, 25), inks.outline)
		PixelCanvas.fill(canvas, Rect2i(x + 2, 15, 2, 10), inks.gold)
		PixelCanvas.px(canvas, x + 2, 11, inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(20, 28, 4, 4), inks.rust_light)
	PixelCanvas.fill(canvas, Rect2i(7, 33, 30, 2), inks.rust)


## A small idol of gold, a seated figure worn smooth by hands.
static func _paint_idol(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(5, 16, 12, 4), inks.outline)
	PixelCanvas.ellipse(canvas, Vector2i(11, 12), Vector2i(4, 5), inks.gold)
	PixelCanvas.ellipse(canvas, Vector2i(11, 5), Vector2i(3, 3), inks.gold)
	PixelCanvas.px(canvas, 10, 4, inks.outline)
	PixelCanvas.px(canvas, 12, 4, inks.outline)
	PixelCanvas.fill(canvas, Rect2i(6, 17, 10, 2), inks.rust)


## The Sunblade: a gilt hilt and a pale gold blade, burning white along its edge.
static func _paint_sunblade(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(7, 2, 8, 44), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(8, 3, 6, 42), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(10, 3, 2, 42), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(2, 46, 18, 4), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(8, 50, 6, 10), inks.cloth_dark)
	PixelCanvas.ellipse(canvas, Vector2i(11, 62), Vector2i(3, 2), inks.gold)


## The Lamp of the Ancients: a gilt foot and a dome of glass burning white-gold.
static func _paint_ancient_lamp(canvas: Image, inks: ItemPainter.Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(20, 2, 4, 8), inks.gold)
	PixelCanvas.ellipse(canvas, Vector2i(22, 22), Vector2i(13, 12), inks.outline)
	PixelCanvas.ellipse(canvas, Vector2i(22, 22), Vector2i(11, 10), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(22, 22), Vector2i(6, 6), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(10, 32, 24, 6), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(14, 38, 16, 3), inks.rust)
