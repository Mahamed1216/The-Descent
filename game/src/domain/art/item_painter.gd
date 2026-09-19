class_name ItemPainter
extends RefCounted
## Paints the icon every item is carried, worn and traded as.
##
## Painted rather than generated, like [TilePainter], [PropPainter] and
## [FixturePainter]: a deterministic function of the locked [Palette], drawn with
## [PixelCanvas] and outlined, so a change to what a sword looks like is a
## reviewable change to a script. At this size that is not only cheaper, it is
## better: an icon is nine pixels across, and every one of them has to be placed
## rather than averaged down from something larger.
##
## An icon is exactly the size of the footprint the item takes in the pack, so the
## art and the space it occupies can never disagree: a two by three hammer is
## painted at two by three cells and fills them. The art is inset by one pixel so
## the outline pass has somewhere to go, which is the same margin every other
## painter keeps.
##
## Sets read by colour before they read by shape, because at eleven pixels a
## gauntlet and a bracer are the same handful of dots. Archer leather is warm tan,
## assassin cloth is near black and cold, knight plate is blue grey with gold. That
## is what makes a full set legible in a glance at the pack.

## The side of one inventory cell, in pixels. The grid is drawn to this, so the
## icons are painted to it: [GridView] reads it back from here rather than keeping
## a second copy that could drift.
const CELL: int = 11

## Room kept inside an icon's footprint for its outline.
const MARGIN: int = 1

const ATLAS_SIZE: Vector2i = Vector2i(132, 88)

## Where each item's icon sits in the atlas.
##
## Every region is the item's own `grid_size` multiplied by [constant CELL], and
## `item_painter_test` holds that against the catalogue, so an item whose footprint
## changes fails a test rather than quietly overflowing its cells.
const LAYOUT: Dictionary = {
	# Weapons and the one piece of plate tall enough to keep them company.
	&"iron_sword": Rect2i(0, 0, 11, 33),
	&"rusted_axe": Rect2i(11, 0, 22, 33),
	&"iron_hammer": Rect2i(33, 0, 22, 33),
	&"knight_cuirass": Rect2i(55, 0, 22, 33),
	# What is carried rather than worn, and the archer's leathers.
	&"bone_dagger": Rect2i(0, 33, 11, 22),
	&"pitch_torch": Rect2i(11, 33, 11, 22),
	&"bone_lantern": Rect2i(22, 33, 22, 22),
	&"eye_of_cthulhu": Rect2i(44, 33, 22, 22),
	&"archer_jerkin": Rect2i(66, 33, 22, 22),
	&"archer_leggings": Rect2i(88, 33, 22, 22),
	&"archer_cloak": Rect2i(110, 33, 22, 22),
	# The assassin's cloth and the knight's plate.
	&"assassin_jerkin": Rect2i(0, 55, 22, 22),
	&"assassin_leggings": Rect2i(22, 55, 22, 22),
	&"assassin_cloak": Rect2i(44, 55, 22, 22),
	&"knight_helm": Rect2i(66, 55, 22, 22),
	&"knight_greaves": Rect2i(88, 55, 22, 22),
	&"knight_mantle": Rect2i(110, 55, 22, 22),
	# Everything that takes a single cell, and the two that take a pair.
	&"pallid_seal": Rect2i(0, 77, 11, 11),
	&"pallbearers_cord": Rect2i(11, 77, 11, 11),
	&"archer_hood": Rect2i(22, 77, 11, 11),
	&"archer_bracers": Rect2i(33, 77, 11, 11),
	&"archer_boots": Rect2i(44, 77, 11, 11),
	&"assassin_hood": Rect2i(55, 77, 11, 11),
	&"assassin_wraps": Rect2i(66, 77, 11, 11),
	&"assassin_boots": Rect2i(77, 77, 11, 11),
	&"knight_gauntlets": Rect2i(88, 77, 22, 11),
	&"knight_sabatons": Rect2i(110, 77, 22, 11),
}

## Which soft armour piece each set's item is, so the archer's and the assassin's
## leathers are drawn by one hand and differ only in their colours.
const SOFT: Dictionary = {
	&"archer_hood": &"hood",
	&"archer_jerkin": &"jerkin",
	&"archer_bracers": &"cuff",
	&"archer_leggings": &"leggings",
	&"archer_boots": &"boots",
	&"archer_cloak": &"cloak",
	&"assassin_hood": &"hood",
	&"assassin_jerkin": &"jerkin",
	&"assassin_wraps": &"cuff",
	&"assassin_leggings": &"leggings",
	&"assassin_boots": &"boots",
	&"assassin_cloak": &"cloak",
}


## The four tones a set of armour is drawn in.
class Kit:
	extends RefCounted

	var dark: Color
	var body: Color
	var light: Color
	var trim: Color

	func _init(palette: Palette, tones: PackedStringArray) -> void:
		dark = palette.nearest(Color(tones[0]))
		body = palette.nearest(Color(tones[1]))
		light = palette.nearest(Color(tones[2]))
		trim = palette.nearest(Color(tones[3]))


## The materials everything that is not a set of armour is drawn from.
class Inks:
	extends RefCounted

	var outline: Color
	var iron_dark: Color
	var iron: Color
	var iron_light: Color
	var wood: Color
	var wood_light: Color
	var bone_shadow: Color
	var bone: Color
	var bone_light: Color
	var cloth_dark: Color
	var cloth: Color
	var rust: Color
	var rust_light: Color
	var gold: Color
	var glass: Color
	var glass_light: Color
	var wax: Color

	func _init(palette: Palette) -> void:
		outline = palette.darkest()
		iron_dark = palette.nearest(Color("#333843"))
		iron = palette.nearest(Color("#5b565b"))
		iron_light = palette.nearest(Color("#878586"))
		wood = palette.nearest(Color("#5b4426"))
		wood_light = palette.nearest(Color("#8b5337"))
		bone_shadow = palette.nearest(Color("#8f6e4f"))
		bone = palette.nearest(Color("#cfac8f"))
		bone_light = palette.nearest(Color("#eed5a0"))
		cloth_dark = palette.nearest(Color("#29090b"))
		cloth = palette.nearest(Color("#59281c"))
		rust = palette.nearest(Color("#8b5337"))
		rust_light = palette.nearest(Color("#ad522a"))
		gold = palette.nearest(Color("#96834d"))
		glass = palette.nearest(Color("#426b98"))
		glass_light = palette.nearest(Color("#7aa9d3"))
		wax = palette.nearest(Color("#e6e6db"))


## Paints the whole atlas.
static func paint(palette: Palette) -> Image:
	var inks: Inks = Inks.new(palette)
	var kits: Dictionary = {
		&"archer":
		Kit.new(palette, PackedStringArray(["#382a20", "#5b4426", "#8f6e4f", "#cfac8f"])),
		&"assassin":
		Kit.new(palette, PackedStringArray(["#151512", "#3b3430", "#5b565b", "#878586"])),
		&"knight":
		Kit.new(palette, PackedStringArray(["#333843", "#5b565b", "#878586", "#96834d"])),
	}

	var atlas: Image = Image.create(ATLAS_SIZE.x, ATLAS_SIZE.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	for id: StringName in LAYOUT.keys():
		var region: Rect2i = LAYOUT[id]
		var canvas: Image = Image.create(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
		canvas.fill(Color(0, 0, 0, 0))
		_paint_item(canvas, id, inks, kits)
		PixelCanvas.outline(canvas, inks.outline)
		atlas.blit_rect(canvas, Rect2i(Vector2i.ZERO, region.size), region.position)
	return atlas


## Region of [param id] in the atlas, or an empty rectangle for an item nobody has
## drawn.
static func region_of(id: StringName) -> Rect2i:
	return LAYOUT.get(id, Rect2i())


## The footprint [param id]'s icon is painted at, in cells.
static func cells_of(id: StringName) -> Vector2i:
	return region_of(id).size / CELL


## Every item this can draw.
static func drawn() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: StringName in LAYOUT.keys():
		ids.append(id)
	return ids


static func _paint_item(canvas: Image, id: StringName, inks: Inks, kits: Dictionary) -> void:
	if SOFT.has(id):
		var set_id: StringName = &"archer" if id.begins_with("archer") else &"assassin"
		_paint_soft(canvas, SOFT[id], kits[set_id])
		return

	var plate: Kit = kits[&"knight"]
	match id:
		&"iron_sword":
			_paint_sword(canvas, inks)
		&"bone_dagger":
			_paint_dagger(canvas, inks)
		&"rusted_axe":
			_paint_axe(canvas, inks)
		&"iron_hammer":
			_paint_hammer(canvas, inks)
		&"pitch_torch":
			_paint_torch(canvas, inks)
		&"bone_lantern":
			_paint_lantern(canvas, inks)
		&"eye_of_cthulhu":
			_paint_eye(canvas, inks)
		&"pallid_seal":
			_paint_seal(canvas, inks)
		&"pallbearers_cord":
			_paint_cord(canvas, inks)
		&"knight_helm":
			_paint_helm(canvas, plate)
		&"knight_cuirass":
			_paint_cuirass(canvas, plate)
		&"knight_mantle":
			_paint_mantle(canvas, plate)
		&"knight_greaves":
			_paint_greaves(canvas, plate)
		&"knight_gauntlets":
			_paint_gauntlets(canvas, plate)
		&"knight_sabatons":
			_paint_sabatons(canvas, plate)


static func _paint_soft(canvas: Image, piece: StringName, kit: Kit) -> void:
	match piece:
		&"hood":
			_paint_hood(canvas, kit)
		&"jerkin":
			_paint_jerkin(canvas, kit)
		&"cuff":
			_paint_cuff(canvas, kit)
		&"leggings":
			_paint_leggings(canvas, kit)
		&"boots":
			_paint_boots(canvas, kit)
		&"cloak":
			_paint_cloak(canvas, kit)


## A cowl with nothing inside it, which is the shape a hood has on a hook.
static func _paint_hood(canvas: Image, kit: Kit) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(5, 5), Vector2i(4, 4), kit.body)
	PixelCanvas.fill(canvas, Rect2i(1, 7, 9, 3), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(3, 4, 5, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(3, 1, 4, 2), kit.light)
	PixelCanvas.px(canvas, 2, 3, kit.light)


## A sleeveless body, laced down the front.
static func _paint_jerkin(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(3, 2, 16, 4), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 6, 14, 10), kit.body)
	PixelCanvas.fill(canvas, Rect2i(5, 16, 12, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(3, 2, 16, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(10, 3, 2, 13), kit.dark)
	for y in range(4, 15, 3):
		PixelCanvas.px(canvas, 9, y, kit.trim)
		PixelCanvas.px(canvas, 12, y, kit.trim)


## A cuff: a bracer on an archer, a wrap on an assassin, the same handful of dots.
static func _paint_cuff(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(2, 2, 7, 7), kit.body)
	PixelCanvas.fill(canvas, Rect2i(2, 2, 7, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(2, 4, 7, 1), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(2, 7, 7, 1), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(2, 8, 7, 1), kit.dark)


static func _paint_leggings(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 2, 14, 5), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 2, 14, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(4, 7, 6, 11), kit.body)
	PixelCanvas.fill(canvas, Rect2i(12, 7, 6, 11), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 18, 6, 2), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(12, 18, 6, 2), kit.dark)


static func _paint_boots(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(3, 1, 4, 6), kit.body)
	PixelCanvas.fill(canvas, Rect2i(3, 1, 4, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(2, 4, 6, 1), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(2, 7, 7, 2), kit.dark)


## Hung by the collar, falling wide, with a ragged hem.
static func _paint_cloak(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 1, 6, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(6, 3, 10, 5), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 8, 14, 7), kit.body)
	PixelCanvas.fill(canvas, Rect2i(2, 15, 18, 4), kit.dark)
	for x in range(3, 20, 3):
		PixelCanvas.px(canvas, x, 19, kit.dark)
	PixelCanvas.fill(canvas, Rect2i(10, 2, 2, 2), kit.trim)


static func _paint_sword(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 2, 3, 20), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(4, 2, 1, 20), inks.iron_light)
	PixelCanvas.px(canvas, 5, 1, inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(1, 22, 9, 2), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(4, 24, 3, 6), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(3, 30, 5, 2), inks.gold)


## Short and broad on purpose. A dagger drawn as a small sword is a small sword,
## and the pack is read at a glance.
static func _paint_dagger(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(3, 3, 5, 8), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(3, 3, 2, 8), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(4, 1, 3, 2), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(1, 11, 9, 2), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(4, 13, 3, 6), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(3, 19, 5, 2), inks.bone)


## The blade widens away from the haft and is cut back top and bottom, so the edge
## curves instead of ending in a block.
static func _paint_axe(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(13, 2, 3, 29), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(13, 2, 1, 29), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(11, 2, 5, 4), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(9, 3, 4, 12), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(7, 4, 2, 10), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(5, 6, 2, 7), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(4, 7, 1, 5), inks.rust_light)
	PixelCanvas.px(canvas, 5, 5, inks.rust_light)
	PixelCanvas.px(canvas, 5, 13, inks.rust_light)
	PixelCanvas.fill(canvas, Rect2i(12, 27, 5, 3), inks.cloth)


static func _paint_hammer(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(10, 9, 3, 22), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(10, 9, 1, 22), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(3, 2, 17, 8), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(3, 2, 17, 1), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(3, 9, 17, 1), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(17, 3, 3, 6), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(9, 28, 5, 3), inks.cloth)


## Carried unlit, like every other fire in this game: the flame belongs to the
## torch that is burning, never to the one in a pack.
static func _paint_torch(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 8, 3, 13), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(4, 8, 1, 13), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(2, 1, 7, 7), inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(3, 2, 4, 2), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(2, 7, 7, 1), inks.iron_dark)


## A cage of bone ribs around a pane, hung from a ring, with a dead wick inside it.
static func _paint_lantern(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(9, 1, 4, 1), inks.iron_light)
	PixelCanvas.px(canvas, 8, 2, inks.iron)
	PixelCanvas.px(canvas, 13, 2, inks.iron)
	PixelCanvas.fill(canvas, Rect2i(6, 3, 10, 2), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(5, 5, 12, 2), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(7, 7, 8, 8), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(5, 7, 2, 8), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(15, 7, 2, 8), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(10, 9, 2, 4), inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(5, 15, 12, 2), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(6, 17, 10, 2), inks.bone_shadow)


## A dead eye with a pale cold iris, cut free with its nerve still on it. The
## organ that lets a player see in the dark, drawn so it looks like it could.
static func _paint_eye(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(10, 9), Vector2i(8, 7), inks.wax)
	PixelCanvas.ellipse(canvas, Vector2i(10, 9), Vector2i(5, 5), inks.glass_light)
	PixelCanvas.ellipse(canvas, Vector2i(10, 9), Vector2i(3, 3), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(10, 9), Vector2i(2, 2), inks.outline)
	PixelCanvas.px(canvas, 8, 7, inks.wax)
	PixelCanvas.line(canvas, Vector2i(3, 6), Vector2i(6, 8), inks.cloth)
	PixelCanvas.line(canvas, Vector2i(17, 12), Vector2i(14, 10), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(9, 15, 3, 5), inks.cloth)
	PixelCanvas.px(canvas, 9, 19, inks.cloth_dark)


static func _paint_seal(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(5, 5), Vector2i(4, 4), inks.wax)
	PixelCanvas.fill(canvas, Rect2i(4, 2, 2, 7), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(2, 4, 7, 2), inks.iron_dark)
	PixelCanvas.px(canvas, 8, 2, Color(0, 0, 0, 0))
	PixelCanvas.px(canvas, 3, 3, inks.bone_light)


static func _paint_cord(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(5, 6), Vector2i(3, 3), inks.cloth)
	PixelCanvas.ellipse(canvas, Vector2i(5, 6), Vector2i(1, 1), Color(0, 0, 0, 0))
	PixelCanvas.fill(canvas, Rect2i(4, 1, 3, 3), inks.bone_shadow)
	PixelCanvas.px(canvas, 3, 4, inks.cloth)
	PixelCanvas.px(canvas, 7, 4, inks.cloth)


## Stepped in twice towards the crown, so it domes instead of sitting square.
static func _paint_helm(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(7, 2, 8, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(5, 4, 12, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(4, 6, 14, 9), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 7, 14, 1), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(6, 9, 10, 2), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(9, 12, 1, 2), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(12, 12, 1, 2), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(5, 15, 12, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(5, 18, 12, 1), kit.trim)


## Pauldrons set apart from the chest, a waist, and a fauld that flares again
## below it: three widths, which is what makes it a breastplate rather than a slab.
static func _paint_cuirass(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(2, 5, 4, 5), kit.body)
	PixelCanvas.fill(canvas, Rect2i(2, 5, 4, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(16, 5, 4, 5), kit.body)
	PixelCanvas.fill(canvas, Rect2i(16, 5, 4, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(7, 2, 8, 3), kit.light)
	PixelCanvas.fill(canvas, Rect2i(6, 5, 10, 9), kit.body)
	PixelCanvas.fill(canvas, Rect2i(7, 14, 8, 6), kit.body)
	PixelCanvas.fill(canvas, Rect2i(10, 6, 2, 14), kit.light)
	PixelCanvas.fill(canvas, Rect2i(6, 9, 10, 1), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(5, 20, 12, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(4, 24, 14, 6), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 27, 14, 1), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(4, 29, 14, 1), kit.trim)


## Lames widening down the shoulders, and an opening at the top you put a head
## through, which is the whole read of a mantle.
static func _paint_mantle(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 4, 14, 4), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 4, 14, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(2, 8, 18, 4), kit.body)
	PixelCanvas.fill(canvas, Rect2i(2, 8, 18, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(1, 12, 20, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(1, 16, 20, 1), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(8, 2, 6, 5), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(9, 1, 4, 3), Color(0, 0, 0, 0))


static func _paint_greaves(canvas: Image, kit: Kit) -> void:
	for x in [4, 12]:
		PixelCanvas.fill(canvas, Rect2i(x, 2, 6, 4), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x, 3, 6, 1), kit.trim)
		PixelCanvas.fill(canvas, Rect2i(x + 1, 6, 4, 12), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 18, 6, 2), kit.dark)


static func _paint_gauntlets(canvas: Image, kit: Kit) -> void:
	for x in [2, 12]:
		PixelCanvas.fill(canvas, Rect2i(x, 2, 8, 4), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 2, 8, 1), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x, 5, 8, 1), kit.trim)
		PixelCanvas.fill(canvas, Rect2i(x + 1, 6, 6, 3), kit.dark)


static func _paint_sabatons(canvas: Image, kit: Kit) -> void:
	for x in [2, 12]:
		PixelCanvas.fill(canvas, Rect2i(x, 2, 5, 3), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 2, 5, 1), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x, 5, 8, 3), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x + 6, 7, 2, 1), kit.dark)
		PixelCanvas.fill(canvas, Rect2i(x, 8, 8, 1), kit.dark)
