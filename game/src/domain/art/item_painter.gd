class_name ItemPainter
extends RefCounted
## Paints the icon every item is carried, worn and traded as.
##
## Painted rather than generated, like [TilePainter], [PropPainter] and
## [FixturePainter]: a deterministic function of the locked [Palette], drawn with
## [PixelCanvas] and outlined, so a change to what a sword looks like is a
## reviewable change to a script. At this size that is not only cheaper, it is
## better: every pixel of an icon has to be placed rather than averaged down from
## something larger.
##
## An icon is exactly the size of the footprint the item takes in the pack, so the
## art and the space it occupies can never disagree: a two by three hammer is
## painted at two by three cells and fills them. The art is inset by one pixel so
## the outline pass has somewhere to go, which is the same margin every other
## painter keeps.
##
## Re-authored at a twenty two pixel cell for decision 0011, rather than scaled
## from the eleven pixel one: doubling would have turned every stroke into a 2x2
## block, and the point of the change was more detail, not larger pixels. The room
## bought went into the things an icon that small could not carry — a fuller down
## the sword, crossed lacing on a jerkin, the lames over a sabaton, rivets on the
## fauld, veins on the eye.
##
## Sets still read by colour before they read by shape, because a gauntlet and a
## bracer are the same silhouette however many pixels they have. Archer leather is
## warm tan, assassin cloth is near black and cold, knight plate is blue grey with
## gold. That is what makes a full set legible in a glance at the pack.

## The side of one inventory cell, in pixels. The grid is drawn to this, so the
## icons are painted to it: [GridView] reads it back from here rather than keeping
## a second copy that could drift.
const CELL: int = 22

## Room kept inside an icon's footprint for its outline.
const MARGIN: int = 1

const ATLAS_SIZE: Vector2i = Vector2i(264, 396)

## Where each item's icon sits in the atlas.
##
## Every region is the item's own `grid_size` multiplied by [constant CELL], and
## `item_painter_test` holds that against the catalogue, so an item whose footprint
## changes fails a test rather than quietly overflowing its cells.
const LAYOUT: Dictionary = {
	# Weapons and the one piece of plate tall enough to keep them company.
	&"iron_sword": Rect2i(0, 0, 22, 66),
	&"rusted_axe": Rect2i(22, 0, 44, 66),
	&"iron_hammer": Rect2i(66, 0, 44, 66),
	&"knight_cuirass": Rect2i(110, 0, 44, 66),
	# What is carried rather than worn, and the archer's leathers.
	&"bone_dagger": Rect2i(0, 66, 22, 44),
	&"pitch_torch": Rect2i(22, 66, 22, 44),
	&"bone_lantern": Rect2i(44, 66, 44, 44),
	&"eye_of_cthulhu": Rect2i(88, 66, 44, 44),
	&"archer_jerkin": Rect2i(132, 66, 44, 44),
	&"archer_leggings": Rect2i(176, 66, 44, 44),
	&"archer_cloak": Rect2i(220, 66, 44, 44),
	# The assassin's cloth and the knight's plate.
	&"assassin_jerkin": Rect2i(0, 110, 44, 44),
	&"assassin_leggings": Rect2i(44, 110, 44, 44),
	&"assassin_cloak": Rect2i(88, 110, 44, 44),
	&"knight_helm": Rect2i(132, 110, 44, 44),
	&"knight_greaves": Rect2i(176, 110, 44, 44),
	&"knight_mantle": Rect2i(220, 110, 44, 44),
	# Everything that takes a single cell, and the two that take a pair.
	&"pallid_seal": Rect2i(0, 154, 22, 22),
	&"pallbearers_cord": Rect2i(22, 154, 22, 22),
	&"archer_hood": Rect2i(44, 154, 22, 22),
	&"archer_bracers": Rect2i(66, 154, 22, 22),
	&"archer_boots": Rect2i(88, 154, 22, 22),
	&"assassin_hood": Rect2i(110, 154, 22, 22),
	&"assassin_wraps": Rect2i(132, 154, 22, 22),
	&"assassin_boots": Rect2i(154, 154, 22, 22),
	&"knight_gauntlets": Rect2i(176, 154, 44, 22),
	&"knight_sabatons": Rect2i(220, 154, 44, 22),
	# What the dead carry, and what every run is issued.
	&"grave_shield": Rect2i(0, 176, 44, 66),
	&"bone_buckler": Rect2i(44, 176, 44, 44),
	&"hulk_jawbone": Rect2i(88, 176, 44, 22),
	&"knucklebones": Rect2i(132, 176, 22, 22),
	&"rattler_skull": Rect2i(154, 176, 22, 22),
	&"healing_draught": Rect2i(176, 176, 22, 22),
	# What the quartermaster sells.
	&"skeleton_key": Rect2i(198, 176, 44, 22),
	&"climbing_rope": Rect2i(88, 198, 44, 44),
	# What the Plague Warrens give up.
	&"antidote": Rect2i(132, 198, 22, 22),
	&"plague_mask": Rect2i(154, 198, 22, 22),
	&"rat_tail": Rect2i(176, 198, 22, 22),
	&"carrier_bile": Rect2i(198, 198, 22, 22),
	# What the Spider Abyss gives up.
	&"spider_silk": Rect2i(132, 220, 22, 22),
	&"venom_sac": Rect2i(154, 220, 22, 22),
	&"spider_spine": Rect2i(242, 198, 22, 44),
	# What the Black Fortress gives up.
	&"blacksteel_longsword": Rect2i(154, 0, 22, 66),
	&"blacksteel_cuirass": Rect2i(176, 0, 44, 66),
	&"blacksteel_helm": Rect2i(220, 0, 44, 44),
	&"blacksteel_gauntlets": Rect2i(220, 44, 44, 22),
	&"royal_insignia": Rect2i(176, 220, 22, 22),
	# What the Dragon Crypt gives up, in the band below the rest.
	&"drakefang_blade": Rect2i(0, 242, 22, 66),
	&"dragonscale_cuirass": Rect2i(22, 242, 44, 66),
	&"dragonscale_helm": Rect2i(66, 242, 44, 44),
	&"dragonscale_greaves": Rect2i(110, 242, 44, 44),
	&"dragonscale_gauntlets": Rect2i(66, 286, 44, 22),
	&"dragon_scale": Rect2i(110, 286, 22, 22),
	# What the Void gives up.
	&"voidglass_dagger": Rect2i(154, 242, 22, 44),
	&"blessed_water": Rect2i(176, 242, 22, 22),
	&"void_shard": Rect2i(198, 242, 22, 22),
	&"oracle_brain": Rect2i(220, 242, 44, 44),
	# What the Ancient City gives up.
	&"crown_of_the_last_king": Rect2i(176, 264, 44, 44),
	&"gilded_idol": Rect2i(132, 286, 22, 22),
	&"sunblade": Rect2i(0, 308, 22, 66),
	&"lamp_of_the_ancients": Rect2i(22, 308, 44, 44),
	# The crucible's shapes: what every reagent, recipe book and torn page is drawn as, in its
	# own colour. Decision 0039.
	&"reagent_dust": Rect2i(66, 308, 22, 22),
	&"reagent_herb": Rect2i(88, 308, 22, 22),
	&"reagent_fungus": Rect2i(110, 308, 22, 22),
	&"reagent_vial": Rect2i(132, 308, 22, 22),
	&"reagent_crystal": Rect2i(154, 308, 22, 22),
	&"reagent_orb": Rect2i(176, 308, 22, 22),
	&"reagent_candle": Rect2i(198, 308, 22, 22),
	&"reagent_thread": Rect2i(220, 308, 22, 22),
	&"reagent_metal": Rect2i(242, 308, 22, 22),
	&"reagent_scale": Rect2i(66, 330, 22, 22),
	&"reagent_ember": Rect2i(88, 330, 22, 22),
	&"recipe_page": Rect2i(110, 330, 22, 22),
	&"recipe_book": Rect2i(132, 330, 22, 44),
	# The Ranger's bow and arrows, down the right edge and in a row added below the rest.
	# Decision 0070.
	&"hunting_bow": Rect2i(242, 330, 22, 66),
	&"arrows": Rect2i(154, 330, 22, 22),
	# The Mystic's staff, robe and mana draught. Decision 0071.
	&"ash_staff": Rect2i(198, 330, 22, 66),
	&"novice_robe": Rect2i(22, 352, 44, 44),
	&"mana_draught": Rect2i(66, 352, 22, 22),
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
	&"novice_robe": &"jerkin",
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
	var wood_dark: Color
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
	var slime_dark: Color
	var slime: Color
	var slime_light: Color
	var flesh: Color

	func _init(palette: Palette) -> void:
		outline = palette.darkest()
		iron_dark = palette.nearest(Color("#333843"))
		iron = palette.nearest(Color("#5b565b"))
		iron_light = palette.nearest(Color("#878586"))
		wood_dark = palette.nearest(Color("#382a20"))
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
		slime_dark = palette.nearest(Color("#2f3a12"))
		slime = palette.nearest(Color("#5a7a1e"))
		slime_light = palette.nearest(Color("#9cbf3c"))
		flesh = palette.nearest(Color("#b07a6a"))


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
		&"blacksteel":
		Kit.new(palette, PackedStringArray(["#25252f", "#333843", "#5b565b", "#96834d"])),
		&"dragonscale":
		Kit.new(palette, PackedStringArray(["#59281c", "#8b5337", "#ad522a", "#e1a752"])),
		&"mystic":
		Kit.new(palette, PackedStringArray(["#25252f", "#333843", "#426b98", "#7aa9d3"])),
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
	if CraftItemPainter.paints(id):
		CraftItemPainter.paint(canvas, id, inks)
		return
	if ArcheryItemPainter.paints(id):
		ArcheryItemPainter.paint(canvas, id, inks)
		return
	if MagicItemPainter.paints(id):
		MagicItemPainter.paint(canvas, id, inks)
		return
	if SOFT.has(id):
		var set_id: StringName = &"archer" if id.begins_with("archer") else &"assassin"
		if id.begins_with("novice"):
			set_id = &"mystic"
		_paint_soft(canvas, SOFT[id], kits[set_id])
		return

	var plate: Kit = kits[&"knight"]
	var blacksteel: Kit = kits[&"blacksteel"]
	var dragonscale: Kit = kits[&"dragonscale"]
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
		&"grave_shield":
			_paint_grave_shield(canvas, inks)
		&"bone_buckler":
			_paint_buckler(canvas, inks)
		&"hulk_jawbone":
			_paint_jawbone(canvas, inks)
		&"knucklebones":
			_paint_knucklebones(canvas, inks)
		&"rattler_skull":
			_paint_skull(canvas, inks)
		&"healing_draught":
			_paint_draught(canvas, inks)
		&"blacksteel_helm":
			_paint_helm(canvas, blacksteel)
		&"blacksteel_cuirass":
			_paint_cuirass(canvas, blacksteel)
		&"blacksteel_gauntlets":
			_paint_gauntlets(canvas, blacksteel)
		&"dragonscale_helm":
			_paint_helm(canvas, dragonscale)
		&"dragonscale_cuirass":
			_paint_cuirass(canvas, dragonscale)
		&"dragonscale_gauntlets":
			_paint_gauntlets(canvas, dragonscale)
		&"dragonscale_greaves":
			_paint_greaves(canvas, dragonscale)
		&"skeleton_key":
			_paint_skeleton_key(canvas, inks)
		&"climbing_rope":
			_paint_rope(canvas, inks)
		_:
			# The deeper biomes' items are painted by their own hand.
			DeepItemPainter.paint(canvas, id, inks)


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
	PixelCanvas.ellipse(canvas, Vector2i(11, 10), Vector2i(8, 8), kit.body)
	PixelCanvas.ellipse(canvas, Vector2i(11, 12), Vector2i(5, 6), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(3, 17, 17, 3), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(7, 3, 8, 2), kit.light)
	PixelCanvas.line(canvas, Vector2i(4, 9), Vector2i(6, 5), kit.light)
	# The drawstring, which is what tells a cowl from a helmet at a glance.
	PixelCanvas.fill(canvas, Rect2i(5, 16, 13, 1), kit.trim)
	PixelCanvas.px(canvas, 8, 18, kit.trim)
	PixelCanvas.px(canvas, 14, 18, kit.trim)


## A sleeveless body, laced down the front.
static func _paint_jerkin(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(6, 4, 32, 8), kit.body)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 28, 20), kit.body)
	PixelCanvas.fill(canvas, Rect2i(10, 32, 24, 8), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(6, 4, 32, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 2, 20), kit.light)
	PixelCanvas.fill(canvas, Rect2i(34, 12, 2, 20), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(20, 6, 4, 26), kit.dark)
	# Crossed lacing rather than two columns of dots: the cell is wide enough now.
	for y in range(8, 29, 5):
		PixelCanvas.line(canvas, Vector2i(19, y), Vector2i(24, y + 3), kit.trim)
		PixelCanvas.line(canvas, Vector2i(24, y), Vector2i(19, y + 3), kit.trim)


## A cuff: a bracer on an archer, a wrap on an assassin, the same handful of dots.
static func _paint_cuff(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 4, 14, 14), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 4, 14, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(4, 4, 2, 14), kit.light)
	PixelCanvas.fill(canvas, Rect2i(4, 8, 14, 2), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(4, 14, 14, 2), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(4, 16, 14, 2), kit.dark)
	for y in [9, 15]:
		PixelCanvas.px(canvas, 7, y, kit.dark)
		PixelCanvas.px(canvas, 14, y, kit.dark)


static func _paint_leggings(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 4, 28, 10), kit.body)
	PixelCanvas.fill(canvas, Rect2i(8, 4, 28, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(8, 10, 28, 2), kit.trim)
	for x in [8, 24]:
		PixelCanvas.fill(canvas, Rect2i(x, 14, 12, 22), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 14, 2, 22), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x + 10, 14, 2, 22), kit.dark)
		PixelCanvas.fill(canvas, Rect2i(x, 36, 12, 4), kit.dark)
		for y in range(18, 35, 6):
			PixelCanvas.px(canvas, x + 5, y, kit.trim)


static func _paint_boots(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(6, 2, 8, 12), kit.body)
	PixelCanvas.fill(canvas, Rect2i(6, 2, 8, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(6, 2, 2, 12), kit.light)
	PixelCanvas.fill(canvas, Rect2i(4, 8, 12, 2), kit.trim)
	PixelCanvas.px(canvas, 9, 9, kit.dark)
	PixelCanvas.fill(canvas, Rect2i(4, 14, 14, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(14, 14, 4, 2), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 18, 14, 2), kit.dark)


## Hung by the collar, falling wide, with a ragged hem.
static func _paint_cloak(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(16, 2, 12, 4), kit.light)
	PixelCanvas.fill(canvas, Rect2i(12, 6, 20, 10), kit.body)
	PixelCanvas.fill(canvas, Rect2i(8, 16, 28, 14), kit.body)
	PixelCanvas.fill(canvas, Rect2i(12, 6, 2, 10), kit.light)
	PixelCanvas.fill(canvas, Rect2i(8, 16, 2, 14), kit.light)
	# Folds falling away from the collar, which is what stops it reading as a sheet.
	for x in [16, 22, 28]:
		PixelCanvas.line(canvas, Vector2i(x, 8), Vector2i(x - 3, 29), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(4, 30, 32, 8), kit.dark)
	for x in range(5, 36, 6):
		PixelCanvas.fill(canvas, Rect2i(x, 38, 3, 2), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(20, 4, 4, 4), kit.trim)


static func _paint_sword(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 4, 6, 40), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(9, 2, 4, 2), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(10, 1, 2, 1), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(8, 4, 1, 40), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(13, 4, 1, 40), inks.iron_dark)
	# The fuller: the groove that runs down a real blade to lighten it.
	PixelCanvas.fill(canvas, Rect2i(10, 8, 2, 32), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(2, 44, 18, 4), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(2, 44, 18, 1), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(8, 48, 6, 12), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(8, 48, 1, 12), inks.wood_light)
	for y in range(49, 59, 3):
		PixelCanvas.fill(canvas, Rect2i(9, y, 5, 1), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(6, 60, 10, 4), inks.gold)
	PixelCanvas.px(canvas, 7, 61, inks.bone_light)


## Short and broad on purpose. A dagger drawn as a small sword is a small sword,
## and the pack is read at a glance.
static func _paint_dagger(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(6, 6, 10, 16), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(6, 6, 3, 16), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(15, 6, 1, 16), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(8, 2, 6, 4), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(11, 10, 1, 9), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(2, 22, 18, 4), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(2, 22, 18, 1), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(8, 26, 6, 12), inks.cloth)
	# Each turn of the wrap, which was one flat block of cloth at half this size.
	for y in range(27, 38, 3):
		PixelCanvas.fill(canvas, Rect2i(8, y, 6, 1), inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 38, 10, 4), inks.bone)


## The blade widens away from the haft and is cut back top and bottom, so the edge
## curves instead of ending in a block.
static func _paint_axe(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(26, 4, 6, 58), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(26, 4, 2, 58), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(31, 4, 1, 58), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(22, 4, 10, 8), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(22, 4, 10, 1), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(18, 6, 8, 24), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(14, 8, 4, 20), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(10, 12, 4, 14), inks.rust)
	PixelCanvas.fill(canvas, Rect2i(16, 10, 2, 18), inks.rust_light)
	PixelCanvas.fill(canvas, Rect2i(8, 14, 2, 10), inks.rust_light)
	PixelCanvas.fill(canvas, Rect2i(10, 10, 2, 2), inks.rust_light)
	PixelCanvas.fill(canvas, Rect2i(10, 26, 2, 2), inks.rust_light)
	# Pitting: what makes it rusted rather than merely brown.
	for y in [14, 20, 24]:
		PixelCanvas.px(canvas, 20, y, inks.iron_dark)
		PixelCanvas.px(canvas, 21, y + 2, inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(24, 54, 10, 6), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(24, 54, 10, 1), inks.rust_light)


static func _paint_hammer(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(20, 18, 6, 44), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(20, 18, 2, 44), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(25, 18, 1, 44), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 4, 34, 16), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(6, 4, 34, 2), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(6, 18, 34, 2), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(34, 6, 6, 12), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(6, 6, 4, 12), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(12, 8, 2, 8), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(28, 8, 2, 8), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(10, 10, 2, 2), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(32, 10, 2, 2), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(18, 56, 10, 6), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(18, 56, 10, 1), inks.rust_light)


## Carried unlit, like every other fire in this game: the flame belongs to the
## torch that is burning, never to the one in a pack.
static func _paint_torch(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 16, 6, 26), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(8, 16, 2, 26), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(13, 16, 1, 26), inks.wood_dark)
	for y in range(20, 40, 6):
		PixelCanvas.px(canvas, 11, y, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(4, 2, 14, 14), inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 4, 8, 4), inks.cloth)
	PixelCanvas.px(canvas, 6, 3, inks.rust)
	PixelCanvas.fill(canvas, Rect2i(4, 14, 14, 2), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(4, 14, 14, 1), inks.iron)


## A cage of bone ribs around a pane, hung from a ring, with a dead wick inside it.
static func _paint_lantern(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(18, 2, 8, 2), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(16, 4, 2, 2), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(26, 4, 2, 2), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(12, 6, 20, 4), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(10, 10, 24, 4), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(14, 14, 16, 16), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(10, 14, 4, 16), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(30, 14, 4, 16), inks.bone_shadow)
	# The glint that says there is glass there rather than a hole.
	PixelCanvas.fill(canvas, Rect2i(15, 15, 5, 5), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(20, 19, 4, 8), inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(21, 18, 2, 1), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(10, 30, 24, 4), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(10, 30, 24, 1), inks.bone_light)
	PixelCanvas.fill(canvas, Rect2i(12, 34, 20, 4), inks.bone_shadow)
	for x in [13, 19, 25, 31]:
		PixelCanvas.px(canvas, x, 13, inks.bone_light)


## A dead eye with a pale cold iris, cut free with its nerve still on it. The
## organ that lets a player see in the dark, drawn so it looks like it could.
static func _paint_eye(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(21, 19), Vector2i(17, 15), inks.wax)
	# Veins, laid on the white and then covered by the iris, so they stop where an
	# eye's do rather than crossing it.
	for at in [Vector2i(7, 12), Vector2i(8, 27), Vector2i(34, 13), Vector2i(33, 26)]:
		PixelCanvas.line(canvas, at, Vector2i(21, 19), inks.cloth)
	PixelCanvas.ellipse(canvas, Vector2i(21, 19), Vector2i(11, 11), inks.glass_light)
	PixelCanvas.ellipse(canvas, Vector2i(21, 19), Vector2i(7, 7), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(21, 19), Vector2i(4, 4), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(15, 13, 4, 4), inks.wax)
	PixelCanvas.px(canvas, 27, 25, inks.glass_light)
	PixelCanvas.line(canvas, Vector2i(4, 12), Vector2i(11, 16), inks.cloth)
	PixelCanvas.line(canvas, Vector2i(38, 26), Vector2i(30, 22), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(18, 31, 6, 10), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(18, 31, 2, 10), inks.cloth_dark)
	PixelCanvas.px(canvas, 19, 40, inks.cloth_dark)


static func _paint_seal(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(10, 10), Vector2i(8, 8), inks.bone_shadow)
	PixelCanvas.ellipse(canvas, Vector2i(9, 9), Vector2i(7, 7), inks.wax)
	PixelCanvas.fill(canvas, Rect2i(9, 4, 3, 13), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(4, 9, 13, 3), inks.iron_dark)
	PixelCanvas.px(canvas, 6, 5, inks.bone_light)
	PixelCanvas.px(canvas, 7, 6, inks.bone_light)
	# Broken at one edge, because a seal that is whole has not been used.
	PixelCanvas.fill(canvas, Rect2i(15, 2, 4, 4), Color(0, 0, 0, 0))


static func _paint_cord(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(11, 13), Vector2i(6, 6), inks.cloth)
	PixelCanvas.ellipse(canvas, Vector2i(11, 13), Vector2i(3, 3), Color(0, 0, 0, 0))
	# The twist of the braid, which a three pixel loop had no room for.
	for at in [Vector2i(6, 11), Vector2i(7, 16), Vector2i(15, 10), Vector2i(16, 15)]:
		PixelCanvas.px(canvas, at.x, at.y, inks.cloth_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 3, 6, 6), inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(8, 3, 6, 2), inks.bone)
	PixelCanvas.px(canvas, 9, 4, inks.bone_light)
	PixelCanvas.px(canvas, 7, 9, inks.cloth)
	PixelCanvas.px(canvas, 15, 9, inks.cloth)


## Stepped in twice towards the crown, so it domes instead of sitting square.
static func _paint_helm(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(14, 4, 16, 4), kit.light)
	PixelCanvas.fill(canvas, Rect2i(10, 8, 24, 4), kit.light)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 28, 18), kit.body)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 2, 18), kit.light)
	PixelCanvas.fill(canvas, Rect2i(34, 12, 2, 18), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(8, 14, 28, 2), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(20, 4, 4, 12), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(12, 18, 20, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(12, 18, 20, 1), kit.body)
	# Three breaths rather than two dots, which is what a visor actually has.
	for x in [17, 21, 25]:
		PixelCanvas.fill(canvas, Rect2i(x, 24, 2, 4), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(10, 30, 24, 8), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(10, 36, 24, 2), kit.trim)


## Pauldrons set apart from the chest, a waist, and a fauld that flares again
## below it: three widths, which is what makes it a breastplate rather than a slab.
static func _paint_cuirass(canvas: Image, kit: Kit) -> void:
	for x in [4, 32]:
		PixelCanvas.fill(canvas, Rect2i(x, 10, 8, 10), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 10, 8, 2), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x, 16, 8, 2), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(14, 4, 16, 6), kit.light)
	PixelCanvas.fill(canvas, Rect2i(12, 10, 20, 18), kit.body)
	PixelCanvas.fill(canvas, Rect2i(14, 28, 16, 12), kit.body)
	PixelCanvas.fill(canvas, Rect2i(12, 10, 2, 18), kit.light)
	PixelCanvas.fill(canvas, Rect2i(30, 10, 2, 18), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(20, 12, 4, 28), kit.light)
	PixelCanvas.fill(canvas, Rect2i(12, 18, 20, 2), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(10, 40, 24, 8), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(8, 48, 28, 12), kit.body)
	PixelCanvas.fill(canvas, Rect2i(8, 48, 28, 1), kit.light)
	PixelCanvas.fill(canvas, Rect2i(8, 54, 28, 2), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(8, 58, 28, 2), kit.trim)
	# The rivets the lames of the fauld hang on.
	for x in [12, 20, 28]:
		PixelCanvas.px(canvas, x, 51, kit.trim)
		PixelCanvas.px(canvas, x, 57, kit.trim)


## Lames widening down the shoulders, and an opening at the top you put a head
## through, which is the whole read of a mantle.
static func _paint_mantle(canvas: Image, kit: Kit) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 8, 28, 8), kit.body)
	PixelCanvas.fill(canvas, Rect2i(8, 8, 28, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(4, 16, 36, 8), kit.body)
	PixelCanvas.fill(canvas, Rect2i(4, 16, 36, 2), kit.light)
	PixelCanvas.fill(canvas, Rect2i(2, 24, 40, 8), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(2, 32, 40, 2), kit.trim)
	PixelCanvas.fill(canvas, Rect2i(16, 4, 12, 10), kit.dark)
	PixelCanvas.fill(canvas, Rect2i(18, 2, 8, 6), Color(0, 0, 0, 0))
	for x in [10, 22, 34]:
		PixelCanvas.px(canvas, x, 12, kit.trim)
		PixelCanvas.px(canvas, x, 20, kit.trim)
		PixelCanvas.px(canvas, x, 28, kit.trim)


static func _paint_greaves(canvas: Image, kit: Kit) -> void:
	for x in [8, 24]:
		PixelCanvas.fill(canvas, Rect2i(x, 4, 12, 8), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x, 6, 12, 2), kit.trim)
		PixelCanvas.fill(canvas, Rect2i(x + 5, 9, 2, 2), kit.dark)
		PixelCanvas.fill(canvas, Rect2i(x + 2, 12, 8, 24), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x + 2, 12, 2, 24), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x + 8, 12, 2, 24), kit.dark)
		PixelCanvas.fill(canvas, Rect2i(x, 36, 12, 4), kit.dark)


static func _paint_gauntlets(canvas: Image, kit: Kit) -> void:
	for x in [4, 24]:
		PixelCanvas.fill(canvas, Rect2i(x, 4, 16, 8), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 4, 16, 2), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x, 10, 16, 2), kit.trim)
		PixelCanvas.fill(canvas, Rect2i(x + 2, 12, 12, 6), kit.dark)
		# Four knuckle plates, which is the difference between a gauntlet and a mitt.
		for finger in range(4):
			PixelCanvas.fill(canvas, Rect2i(x + 2 + finger * 3, 14, 2, 4), kit.body)
		PixelCanvas.px(canvas, x + 1, 7, kit.trim)


static func _paint_sabatons(canvas: Image, kit: Kit) -> void:
	for x in [4, 24]:
		PixelCanvas.fill(canvas, Rect2i(x, 4, 10, 6), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 4, 10, 2), kit.light)
		PixelCanvas.fill(canvas, Rect2i(x, 8, 10, 2), kit.trim)
		PixelCanvas.fill(canvas, Rect2i(x, 10, 16, 6), kit.body)
		PixelCanvas.fill(canvas, Rect2i(x, 10, 16, 1), kit.light)
		# The lames over the foot, which is what lets plate bend at the toes.
		for lame in range(3):
			PixelCanvas.fill(canvas, Rect2i(x + 2 + lame * 4, 11, 1, 5), kit.dark)
		PixelCanvas.fill(canvas, Rect2i(x + 12, 12, 4, 2), kit.dark)
		PixelCanvas.fill(canvas, Rect2i(x, 16, 16, 2), kit.dark)


# --- What the dead carry --------------------------------------------------------


## The warrior's shield: tall oak on an iron rim, a boss in the middle, and a dent
## where it last turned a blow.
static func _paint_grave_shield(canvas: Image, inks: Inks) -> void:
	for y in range(3, 62):
		# Straight sides that narrow to a point below the middle.
		var narrow: int = 0 if y < 40 else (y - 40) * 17 / 22
		var left: int = 4 + narrow
		var right: int = 39 - narrow
		if right <= left:
			continue
		PixelCanvas.fill(canvas, Rect2i(left, y, right - left + 1, 1), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(left + 2, y, maxi(0, right - left - 3), 1), inks.wood)
		PixelCanvas.px(canvas, left + 2, y, inks.wood_light)
		PixelCanvas.px(canvas, right - 2, y, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(4, 3, 36, 2), inks.iron_light)
	# Planks, and the iron band across them.
	for x in [14, 22, 30]:
		PixelCanvas.fill(canvas, Rect2i(x, 6, 1, 40), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 20, 32, 3), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 20, 32, 1), inks.iron)
	PixelCanvas.ellipse(canvas, Vector2i(22, 28), Vector2i(5, 5), inks.iron_dark)
	PixelCanvas.ellipse(canvas, Vector2i(21, 27), Vector2i(3, 3), inks.iron_light)
	PixelCanvas.line(canvas, Vector2i(10, 36), Vector2i(15, 41), inks.wood_dark)
	PixelCanvas.px(canvas, 11, 36, inks.bone_shadow)


## A round shield of ribs lashed over a hoop of thigh bone, with a knuckle of iron
## at its centre.
static func _paint_buckler(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(22, 22), Vector2i(18, 18), inks.bone_shadow)
	PixelCanvas.ellipse(canvas, Vector2i(22, 22), Vector2i(15, 15), inks.bone)
	# The ribs, running top to bottom, lit on their left.
	for x in range(10, 35, 5):
		var reach: int = int(sqrt(maxf(0.0, 225.0 - pow(float(x - 22), 2.0))))
		PixelCanvas.fill(canvas, Rect2i(x, 22 - reach, 1, reach * 2), inks.bone_light)
		PixelCanvas.fill(canvas, Rect2i(x + 3, 22 - reach, 1, reach * 2), inks.bone_shadow)
	# The lashing across them.
	PixelCanvas.fill(canvas, Rect2i(8, 14, 28, 2), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(8, 29, 28, 2), inks.cloth)
	PixelCanvas.ellipse(canvas, Vector2i(22, 22), Vector2i(4, 4), inks.iron_dark)
	PixelCanvas.ellipse(canvas, Vector2i(21, 21), Vector2i(2, 2), inks.iron_light)


## A lower jaw too wide for any one skull, teeth still in it.
static func _paint_jawbone(canvas: Image, inks: Inks) -> void:
	for x in range(3, 41):
		# A shallow U: deepest at the chin in the middle, rising to the hinges.
		var rise: int = absi(x - 22) * 7 / 19
		PixelCanvas.fill(canvas, Rect2i(x, 9 - rise, 1, 6), inks.bone)
		PixelCanvas.px(canvas, x, 9 - rise, inks.bone_light)
		PixelCanvas.px(canvas, x, 14 - rise, inks.bone_shadow)
	for x in range(8, 37, 3):
		var rise: int = absi(x - 22) * 7 / 19
		PixelCanvas.fill(canvas, Rect2i(x, 6 - rise, 2, 3), inks.wax)
	# The hinges, turned up at either end.
	PixelCanvas.fill(canvas, Rect2i(3, 2, 3, 6), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(38, 2, 3, 6), inks.bone_shadow)


## Four finger bones, scattered as they were thrown.
static func _paint_knucklebones(canvas: Image, inks: Inks) -> void:
	for spot in [Vector2i(3, 4), Vector2i(12, 3), Vector2i(4, 13), Vector2i(12, 12)]:
		PixelCanvas.fill(canvas, Rect2i(spot + Vector2i(1, 0), Vector2i(4, 2)), inks.bone)
		PixelCanvas.fill(canvas, Rect2i(spot + Vector2i(0, 2), Vector2i(6, 3)), inks.bone)
		PixelCanvas.fill(canvas, Rect2i(spot + Vector2i(1, 5), Vector2i(4, 1)), inks.bone_shadow)
		PixelCanvas.px(canvas, spot.x + 1, spot.y + 2, inks.bone_light)


## A small skull, grinning.
static func _paint_skull(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(10, 8), Vector2i(7, 6), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(6, 12, 9, 5), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(5, 4, 3, 3), inks.bone_light)
	# Sockets and the hole where the nose was.
	PixelCanvas.fill(canvas, Rect2i(6, 8, 3, 3), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(12, 8, 3, 3), inks.outline)
	PixelCanvas.px(canvas, 10, 12, inks.outline)
	for x in range(7, 14, 2):
		PixelCanvas.px(canvas, x, 16, inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(6, 17, 9, 1), inks.bone_shadow)


## A stoppered flask of something red.
static func _paint_draught(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(9, 2, 4, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(9, 4, 4, 4), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(11, 13), Vector2i(7, 6), inks.glass)
	PixelCanvas.ellipse(canvas, Vector2i(11, 14), Vector2i(6, 5), inks.rust_light)
	PixelCanvas.fill(canvas, Rect2i(6, 16, 11, 2), inks.cloth)
	# The shine on the glass, which is what says it is glass.
	PixelCanvas.fill(canvas, Rect2i(7, 10, 1, 3), inks.glass_light)
	PixelCanvas.px(canvas, 8, 9, inks.glass_light)


# --- What the quartermaster sells ------------------------------------------------


## A long key filed from bone, with a ring bow and a toothed bit.
static func _paint_skeleton_key(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(8, 11), Vector2i(5, 5), inks.bone)
	PixelCanvas.ellipse(canvas, Vector2i(8, 11), Vector2i(2, 2), Color(0, 0, 0, 0))
	PixelCanvas.fill(canvas, Rect2i(12, 10, 26, 3), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(12, 10, 26, 1), inks.bone_light)
	# The bit: three teeth, hanging down.
	for tooth in [30, 34, 38]:
		PixelCanvas.fill(canvas, Rect2i(tooth, 13, 2, 3 + tooth % 3), inks.bone_shadow)
	PixelCanvas.px(canvas, 5, 8, inks.bone_light)


## A coil of tarred rope with an iron grapnel tied to it.
static func _paint_rope(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(18, 26), Vector2i(14, 12), inks.wood)
	PixelCanvas.ellipse(canvas, Vector2i(18, 26), Vector2i(9, 7), inks.wood_dark)
	PixelCanvas.ellipse(canvas, Vector2i(18, 26), Vector2i(5, 3), Color(0, 0, 0, 0))
	# The turns of the coil, light on their upper edge.
	for turn in [12, 10, 7]:
		PixelCanvas.curve(
			canvas,
			Vector2i(18 - turn, 26),
			Vector2i(18 + turn, 26),
			Vector2(0, -turn),
			inks.wood_light
		)
	# The grapnel, off to one side, and the tail of rope that ties it on.
	PixelCanvas.line(canvas, Vector2i(30, 20), Vector2i(36, 10), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(35, 4, 2, 10), inks.iron_light)
	PixelCanvas.line(canvas, Vector2i(31, 6), Vector2i(35, 10), inks.iron)
	PixelCanvas.line(canvas, Vector2i(40, 6), Vector2i(36, 10), inks.iron)
	PixelCanvas.px(canvas, 31, 5, inks.iron_light)
	PixelCanvas.px(canvas, 40, 5, inks.iron_light)
