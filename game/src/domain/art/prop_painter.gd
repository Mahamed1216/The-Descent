class_name PropPainter
extends RefCounted
## Paints the catacomb props: sarcophagi, statues, racks, banners, chains, bones.
##
## Like [TilePainter], a deterministic function of a seed and the locked
## [Palette], so every prop is a reviewable script and never an off palette
## pixel. Painted fully lit; light and darkness are the lighting system's job.
##
## Every prop is drawn as a body first and then outlined: any clear pixel that
## touches the body becomes the palette's darkest colour. That one pass is most of
## what makes the references read as pixel art rather than as flat shapes, and it
## is why every region keeps a clear pixel of margin on each side.
##
## Each prop stands on an anchor at the bottom centre of its region, where it
## meets the floor, so placing a prop is placing that point.

## Where the painted atlas is kept. Here rather than on the floor builder, so the
## tools that read the atlas do not have to load everything a floor is built from.
const ATLAS: String = "res://assets/props/dungeon_props.png"

const ATLAS_SIZE: Vector2i = Vector2i(512, 480)

## Where each prop sits in the atlas. The anchor is the bottom centre of the region.
##
## Every region is an even number of pixels wide, so a mirrored prop is drawn in
## the same place, and every one keeps a clear pixel of margin for its outline.
## `prop_painter_test` holds both rules, and checks that no two regions overlap.
const LAYOUT: Dictionary = {
	# The catacombs, and the furniture every dungeon shares.
	&"sarcophagus": Rect2i(0, 0, 94, 66),
	&"statue": Rect2i(96, 0, 42, 82),
	&"weapon_rack": Rect2i(140, 0, 66, 49),
	&"banner": Rect2i(208, 0, 30, 62),
	&"chain": Rect2i(240, 0, 14, 62),
	&"tomb": Rect2i(256, 0, 110, 90),
	&"candelabra": Rect2i(368, 0, 30, 66),
	&"armour_stand": Rect2i(400, 0, 38, 77),
	&"cocoon": Rect2i(440, 0, 34, 65),
	&"shield": Rect2i(476, 0, 30, 34),
	&"still": Rect2i(0, 96, 70, 93),
	&"alchemy_table": Rect2i(72, 96, 126, 86),
	&"potion_shelf": Rect2i(200, 96, 94, 78),
	&"bone_shelf": Rect2i(296, 96, 66, 74),
	&"web_corner": Rect2i(364, 96, 94, 94),
	&"cage": Rect2i(460, 96, 38, 58),
	&"web_strand": Rect2i(0, 192, 46, 62),
	&"grate": Rect2i(48, 192, 62, 62),
	&"egg_cluster": Rect2i(112, 192, 66, 50),
	&"crate": Rect2i(180, 192, 46, 46),
	&"barrel": Rect2i(228, 192, 30, 42),
	&"skeleton": Rect2i(260, 192, 58, 29),
	&"skull_pile": Rect2i(320, 192, 38, 21),
	&"bones": Rect2i(360, 192, 38, 20),
	&"candles": Rect2i(400, 192, 26, 26),
	&"rubble": Rect2i(428, 192, 50, 26),
	&"weapon_table": Rect2i(0, 260, 94, 53),
	&"barricade": Rect2i(96, 260, 126, 58),
	&"runner": Rect2i(224, 260, 62, 190),
	# Containers once they have given up what was in them.
	&"crate_broken": Rect2i(288, 260, 50, 30),
	&"barrel_broken": Rect2i(340, 260, 40, 26),
	# Furniture once searched, each the size of what it was so it swaps in place.
	&"sarcophagus_open": Rect2i(0, 320, 94, 66),
	&"tomb_open": Rect2i(96, 320, 110, 90),
	&"weapon_rack_empty": Rect2i(288, 292, 66, 49),
	&"armour_stand_bare": Rect2i(356, 292, 38, 77),
	&"weapon_table_empty": Rect2i(396, 292, 94, 53),
	&"potion_shelf_empty": Rect2i(288, 372, 94, 78),
	&"bone_shelf_empty": Rect2i(384, 372, 66, 74),
}


## The colours a prop is painted with, resolved against a palette once.
class Inks:
	extends RefCounted

	var outline: Color
	var stone_deep: Color
	var stone_dark: Color
	var stone_mid: Color
	var stone_light: Color
	var bone_shadow: Color
	var bone: Color
	var bone_light: Color
	var wood_dark: Color
	var wood: Color
	var wood_light: Color
	var cloth_shadow: Color
	var cloth: Color
	var cloth_light: Color
	var gold: Color
	var iron_dark: Color
	var iron: Color
	var iron_light: Color
	var wax: Color
	var poison_dark: Color
	var poison: Color
	var poison_light: Color
	var copper_dark: Color
	var copper: Color
	var copper_light: Color
	var glass: Color
	var glass_light: Color
	var web: Color
	var web_light: Color

	func _init(palette: Palette) -> void:
		outline = palette.darkest()
		stone_deep = palette.nearest(Color("#25252f"))
		stone_dark = palette.nearest(Color("#3b3430"))
		stone_mid = palette.nearest(Color("#5b565b"))
		stone_light = palette.nearest(Color("#878586"))
		bone_shadow = palette.nearest(Color("#8f6e4f"))
		bone = palette.nearest(Color("#cfac8f"))
		bone_light = palette.nearest(Color("#eed5a0"))
		wood_dark = palette.nearest(Color("#382a20"))
		wood = palette.nearest(Color("#5b4426"))
		wood_light = palette.nearest(Color("#765546"))
		cloth_shadow = palette.nearest(Color("#29090b"))
		cloth = palette.nearest(Color("#59281c"))
		cloth_light = palette.nearest(Color("#753d22"))
		gold = palette.nearest(Color("#96834d"))
		iron_dark = palette.nearest(Color("#333843"))
		iron = palette.nearest(Color("#5b565b"))
		iron_light = palette.nearest(Color("#878586"))
		wax = palette.nearest(Color("#e6e6db"))
		poison_dark = palette.nearest(Color("#2f4c09"))
		poison = palette.nearest(Color("#618c08"))
		poison_light = palette.nearest(Color("#8bb00d"))
		copper_dark = palette.nearest(Color("#59281c"))
		copper = palette.nearest(Color("#8b5337"))
		copper_light = palette.nearest(Color("#cb7e41"))
		glass = palette.nearest(Color("#426b98"))
		glass_light = palette.nearest(Color("#7aa9d3"))
		web = palette.nearest(Color("#878586"))
		web_light = palette.nearest(Color("#e6e6db"))


## Paints the whole atlas.
static func paint(palette: Palette, seed_value: int) -> Image:
	var inks: Inks = Inks.new(palette)
	var rng: DeterministicRng = DeterministicRng.new(seed_value)
	var atlas: Image = Image.create(ATLAS_SIZE.x, ATLAS_SIZE.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	for kind: StringName in LAYOUT.keys():
		var region: Rect2i = LAYOUT[kind]
		# Painted one pixel oversized and taken from (1, 1), which slides every prop
		# up and left by one.
		#
		# The drawings are authored from a one pixel inset, so that the outline pass
		# has a clear pixel to fill. Doubling the world doubled that inset with
		# everything else, and a prop with two clear pixels under it does not stand
		# on the floor: it hangs a pixel above it, which `prop_painter_test` calls
		# floating. Sizes double correctly, only the offset does not, so correcting
		# it once here beats correcting it in nine hundred coordinates.
		var canvas: Image = Image.create(
			region.size.x + 1, region.size.y + 1, false, Image.FORMAT_RGBA8
		)
		canvas.fill(Color(0, 0, 0, 0))
		_paint_prop(canvas, kind, inks, rng.derive(String(kind)))
		PixelCanvas.outline(canvas, inks.outline)
		atlas.blit_rect(canvas, Rect2i(Vector2i.ONE, region.size), region.position)
	return atlas


## Region of [param kind] in the atlas, or an empty rectangle for an unknown kind.
static func region_of(kind: StringName) -> Rect2i:
	return LAYOUT.get(kind, Rect2i())


## The anchor within [param kind]'s region: bottom centre, where it meets the floor.
static func anchor_of(kind: StringName) -> Vector2i:
	var region: Rect2i = region_of(kind)
	return Vector2i(region.size.x / 2, region.size.y - 1)


static func _paint_prop(canvas: Image, kind: StringName, inks: Inks, rng: DeterministicRng) -> void:
	if SpentPropPainter.paint(canvas, kind, inks):
		return
	match kind:
		&"sarcophagus":
			_sarcophagus(canvas, inks)
		&"statue":
			_statue(canvas, inks)
		&"weapon_rack":
			_weapon_rack(canvas, inks)
		&"banner":
			_banner(canvas, inks)
		&"chain":
			_chain(canvas, inks)
		&"skull_pile":
			_skull_pile(canvas, inks)
		&"bones":
			_bones(canvas, inks, rng)
		&"candles":
			_candles(canvas, inks)
		&"rubble":
			_rubble(canvas, inks, rng)
		&"tomb":
			_tomb(canvas, inks)
		&"bone_shelf":
			_bone_shelf(canvas, inks)
		&"candelabra":
			_candelabra(canvas, inks)
		&"skeleton":
			_skeleton(canvas, inks)
		&"armour_stand":
			_armour_stand(canvas, inks)
		&"weapon_table":
			_weapon_table(canvas, inks)
		&"shield":
			_shield(canvas, inks)
		&"crate":
			_crate(canvas, inks)
		&"barrel":
			_barrel(canvas, inks)
		&"crate_broken":
			_crate_broken(canvas, inks)
		&"barrel_broken":
			_barrel_broken(canvas, inks)
		&"barricade":
			_barricade(canvas, inks)
		&"runner":
			_runner(canvas, inks)
		&"alchemy_table":
			_alchemy_table(canvas, inks)
		&"potion_shelf":
			_potion_shelf(canvas, inks)
		&"still":
			_still(canvas, inks)
		&"grate":
			_grate(canvas, inks)
		&"cage":
			_cage(canvas, inks)
		&"web_corner":
			_web_corner(canvas, inks)
		&"web_strand":
			_web_strand(canvas, inks)
		&"egg_cluster":
			_egg_cluster(canvas, inks, rng)
		&"cocoon":
			_cocoon(canvas, inks)


# --- Stone --------------------------------------------------------------------


## A stone coffin seen from above and in front: a lid carved with its occupant,
## lit along its upper edge, over a panelled front.
static func _sarcophagus(canvas: Image, inks: Inks) -> void:
	# Lid.
	PixelCanvas.box(canvas, Rect2i(2, 2, 92, 44), inks.stone_light, inks.stone_mid, inks.stone_dark)
	# The recessed panel the effigy lies in.
	PixelCanvas.fill(canvas, Rect2i(12, 10, 72, 28), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(12, 10, 72, 2), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(12, 10, 2, 28), inks.stone_dark)
	# The effigy lies with its head to the left: a round head, broad shoulders, a
	# robe narrowing to the feet, and hands folded on the chest.
	PixelCanvas.fill(canvas, Rect2i(18, 18, 8, 12), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(20, 16, 4, 16), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(24, 20, 2, 8), inks.stone_dark)
	for x in range(26, 78):
		var half: int = 8 if x < 36 else (6 if x < 60 else 4)
		for y in range(24 - half, 24 + half):
			var colour: Color = inks.stone_light if y < 24 else inks.stone_mid
			if y == 24 + half - 2:
				colour = inks.stone_dark
			PixelCanvas.px(canvas, x, y, colour)
	for x in range(40, 74, 10):
		PixelCanvas.px(canvas, x, 24, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(34, 20, 6, 6), inks.stone_mid)
	PixelCanvas.px(canvas, 34, 20, inks.stone_light)
	# Front face, darker, with two carved panels and a foot shadow.
	PixelCanvas.fill(canvas, Rect2i(2, 46, 92, 18), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(2, 46, 92, 2), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(10, 50, 34, 10), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(52, 50, 34, 10), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(2, 64, 92, 2), inks.stone_deep)


## A hooded mourner on a plinth, lit from the upper left.
static func _statue(canvas: Image, inks: Inks) -> void:
	# Plinth: lit top, darker front.
	PixelCanvas.fill(canvas, Rect2i(4, 66, 36, 6), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(4, 72, 36, 10), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(4, 80, 36, 2), inks.stone_deep)
	# Robe, widening towards the base, shadowed on its right.
	for y in range(24, 66):
		var half: int = 6 + (y - 24) / 4
		for x in range(22 - half, 22 + half):
			var colour: Color = inks.stone_light if x < 22 else inks.stone_mid
			if x == 22 + half - 2:
				colour = inks.stone_dark
			PixelCanvas.px(canvas, x, y, colour)
	# Folds.
	for y in range(36, 64, 6):
		PixelCanvas.px(canvas, 18, y, inks.stone_mid)
		PixelCanvas.px(canvas, 26, y + 2, inks.stone_dark)
	# Hands clasped at the chest.
	PixelCanvas.fill(canvas, Rect2i(18, 32, 8, 4), inks.bone_shadow)
	# Hood, rounded, with a face in its shadow rather than a hole.
	PixelCanvas.fill(canvas, Rect2i(16, 4, 12, 22), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(14, 8, 16, 16), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(24, 6, 6, 18), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(18, 12, 6, 10), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(18, 16, 4, 6), inks.stone_mid)
	PixelCanvas.px(canvas, 22, 12, inks.stone_deep)


## Loose stone fallen from above.
static func _rubble(canvas: Image, inks: Inks, rng: DeterministicRng) -> void:
	var stones: Array[Rect2i] = [
		Rect2i(4, 12, 16, 12), Rect2i(18, 6, 18, 16), Rect2i(32, 14, 16, 10), Rect2i(12, 18, 12, 6)
	]
	for stone in stones:
		PixelCanvas.box(canvas, stone, inks.stone_light, inks.stone_mid, inks.stone_dark)
	for i in 5:
		PixelCanvas.px(canvas, rng.next_int(2, 48), rng.next_int(22, 24), inks.stone_mid)


# --- Bone and wax -----------------------------------------------------------------


## A skull six pixels wide: a rounded crown, two sockets, a nose and a narrower
## jaw, lit from the upper left.
static func skull(canvas: Image, at: Vector2i, inks: Inks) -> void:
	var rows: Array[String] = [
		".llbb.",
		"lbbbbs",
		"bobbos",
		"bbbbbs",
		".bnbs.",
		".sss..",
	]
	for y in rows.size():
		for x in rows[y].length():
			var key: String = rows[y][x]
			var colour: Color
			match key:
				"l":
					colour = inks.bone_light
				"b":
					colour = inks.bone
				"s":
					colour = inks.bone_shadow
				"o":
					colour = inks.outline
				"n":
					colour = inks.stone_deep
				_:
					continue
			PixelCanvas.px(canvas, at.x + x, at.y + y, colour)


static func _skull_pile(canvas: Image, inks: Inks) -> void:
	skull(canvas, Vector2i(2, 14), inks)
	skull(canvas, Vector2i(14, 14), inks)
	skull(canvas, Vector2i(26, 14), inks)
	skull(canvas, Vector2i(8, 4), inks)
	skull(canvas, Vector2i(20, 4), inks)


static func _bones(canvas: Image, inks: Inks, rng: DeterministicRng) -> void:
	# Two long bones crossed, knobbed at both ends, and a skull beside them.
	for step in 24:
		PixelCanvas.px(canvas, 4 + step, 6 + step / 3, inks.bone)
		PixelCanvas.px(
			canvas, 4 + step, 14 - step / 3, inks.bone_light if step % 3 == 0 else inks.bone
		)
	for end in [Vector2i(2, 4), Vector2i(26, 12), Vector2i(2, 14), Vector2i(26, 6)]:
		PixelCanvas.fill(canvas, Rect2i(end.x, end.y, 4, 4), inks.bone)
	skull(canvas, Vector2i(26, 8), inks)
	PixelCanvas.px(canvas, rng.next_int(8, 18), 18, inks.bone_shadow)


## Three stubs of candle standing in their own melted wax. Unlit: a flame is a
## light, and lights are placed by the level rather than painted.
static func _candles(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(2, 22, 24, 4), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(4, 24, 20, 2), inks.bone_shadow)
	# Each candle a column of wax with a lit left side, a shadowed right, a rim of
	# pooled wax at its top and a drip down its front.
	for candle in [Vector3i(4, 10, 6), Vector3i(10, 4, 8), Vector3i(18, 12, 6)]:
		var x: int = candle.x
		var top: int = candle.y
		var width: int = candle.z
		PixelCanvas.fill(canvas, Rect2i(x, top, width, 22 - top), inks.bone)
		PixelCanvas.fill(canvas, Rect2i(x, top, 2, 22 - top), inks.wax)
		PixelCanvas.fill(canvas, Rect2i(x + width - 2, top, 2, 22 - top), inks.bone_shadow)
		PixelCanvas.fill(canvas, Rect2i(x, top, width, 2), inks.bone_light)
		PixelCanvas.px(canvas, x + 2, top + 4, inks.wax)
		PixelCanvas.px(canvas, x + 2, top + 6, inks.wax)
		PixelCanvas.px(canvas, x + width / 2, top - 2, inks.outline)


# --- Wood, iron and cloth -----------------------------------------------------


static func _weapon_rack(canvas: Image, inks: Inks) -> void:
	# Swords standing in the rack, behind the frame.
	for x in [16, 26, 36, 46]:
		PixelCanvas.fill(canvas, Rect2i(x, 4, 4, 34), inks.iron_light)
		PixelCanvas.fill(canvas, Rect2i(x + 2, 4, 2, 34), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(x - 2, 10, 8, 2), inks.gold)
		PixelCanvas.fill(canvas, Rect2i(x, 6, 4, 4), inks.wood)
	# Frame: two uprights and two rails.
	for x in [6, 56]:
		PixelCanvas.fill(canvas, Rect2i(x, 6, 6, 42), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(x, 6, 2, 42), inks.wood_light)
	for y in [14, 36]:
		PixelCanvas.fill(canvas, Rect2i(6, y, 56, 4), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(6, y, 56, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(6, 46, 56, 2), inks.wood_dark)


## A torn heraldic banner in blood red, hung from a rod, with a gold sword sigil.
static func _banner(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(2, 2, 28, 4), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(2, 2, 28, 2), inks.wood_light)
	for y in range(6, 60):
		for x in range(4, 28):
			var colour: Color = inks.cloth
			if x <= 6:
				colour = inks.cloth_light
			elif x >= 24:
				colour = inks.cloth_shadow
			PixelCanvas.px(canvas, x, y, colour)
	# Torn lower edge.
	for x in range(4, 28):
		var cut: int = 60 - ((x * 14) % 4)
		for y in range(cut, 62):
			PixelCanvas.px(canvas, x, y, Color(0, 0, 0, 0))
	# Sigil: a sword with a ring about its crossguard.
	PixelCanvas.fill(canvas, Rect2i(14, 14, 4, 32), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(8, 22, 16, 2), inks.gold)
	PixelCanvas.px(canvas, 10, 18, inks.gold)
	PixelCanvas.px(canvas, 20, 18, inks.gold)
	PixelCanvas.px(canvas, 10, 26, inks.gold)
	PixelCanvas.px(canvas, 20, 26, inks.gold)


static func _chain(canvas: Image, inks: Inks) -> void:
	for y in range(2, 52, 8):
		PixelCanvas.fill(canvas, Rect2i(4, y, 8, 6), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(6, y + 2, 4, 2), inks.outline)
		PixelCanvas.px(canvas, 4, y, inks.iron_light)
		PixelCanvas.fill(canvas, Rect2i(6, y + 6, 4, 2), inks.iron_dark)


# --- The ossuary ----------------------------------------------------------------


## The centrepiece of a crypt: a raised tomb on a stepped dais, its lid carved with
## the figure of whoever is in it.
static func _tomb(canvas: Image, inks: Inks) -> void:
	# Dais, two steps, lit along each tread.
	PixelCanvas.box(
		canvas, Rect2i(2, 64, 108, 26), inks.stone_mid, inks.stone_dark, inks.stone_deep
	)
	PixelCanvas.box(
		canvas, Rect2i(8, 56, 96, 12), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	# Chest, with two sunken panels.
	PixelCanvas.box(
		canvas, Rect2i(12, 34, 88, 26), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.fill(canvas, Rect2i(20, 40, 26, 14), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(66, 40, 26, 14), inks.stone_dark)
	# Lid: a slab seen from above, with a recessed bed for the effigy.
	PixelCanvas.box(canvas, Rect2i(8, 4, 96, 32), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(16, 10, 80, 20), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(16, 10, 80, 2), inks.stone_dark)
	# The effigy: head to the left, hands folded, robe narrowing to the feet.
	PixelCanvas.fill(canvas, Rect2i(22, 16, 8, 10), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(24, 14, 4, 14), inks.stone_light)
	PixelCanvas.px(canvas, 28, 20, inks.stone_dark)
	for x in range(30, 88):
		var half: int = 8 if x < 40 else (6 if x < 66 else 4)
		for y in range(20 - half, 20 + half):
			var colour: Color = inks.stone_light if y < 20 else inks.stone_mid
			if y == 20 + half - 2:
				colour = inks.stone_dark
			PixelCanvas.px(canvas, x, y, colour)
	PixelCanvas.fill(canvas, Rect2i(38, 16, 6, 6), inks.stone_mid)
	PixelCanvas.px(canvas, 38, 16, inks.stone_light)


## A niche of stone shelves with the dead stacked on them.
static func _bone_shelf(canvas: Image, inks: Inks) -> void:
	# Frame and the shadow inside it.
	PixelCanvas.box(canvas, Rect2i(2, 2, 64, 72), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 6, 56, 64), inks.stone_deep)
	for shelf in [26, 48, 68]:
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 56, 4), inks.stone_mid)
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 56, 2), inks.stone_light)
	# Skulls on the upper shelves, long bones stacked on the lowest.
	for column in [8, 22, 36, 50]:
		skull(canvas, Vector2i(column, 14), inks)
		skull(canvas, Vector2i(column, 36), inks)
	for row in [56, 62]:
		PixelCanvas.fill(canvas, Rect2i(8, row, 52, 4), inks.bone)
		for knob in range(8, 60, 12):
			PixelCanvas.px(canvas, knob, row, inks.bone_light)
			PixelCanvas.px(canvas, knob + 6, row + 2, inks.bone_shadow)


## An iron candelabrum, its candles unlit: a flame is a light, and lights are placed
## by the level rather than painted.
static func _candelabra(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 58, 16, 6), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(6, 62, 20, 4), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(14, 24, 4, 36), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(14, 24, 2, 36), inks.iron_light)
	# Arms out to the two outer candles.
	PixelCanvas.fill(canvas, Rect2i(4, 24, 24, 2), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(4, 20, 2, 6), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(26, 20, 2, 6), inks.iron)
	for candle in [Vector2i(4, 8), Vector2i(14, 2), Vector2i(24, 8)]:
		var height: int = 20 - candle.y + candle.y / 2
		PixelCanvas.fill(canvas, Rect2i(candle.x, candle.y, 4, height), inks.bone)
		PixelCanvas.fill(canvas, Rect2i(candle.x, candle.y, 2, height), inks.wax)
		PixelCanvas.px(canvas, candle.x, candle.y, inks.bone_light)
		PixelCanvas.px(canvas, candle.x + 2, candle.y + 4, inks.wax)


## What is left of somebody, lying where they fell.
static func _skeleton(canvas: Image, inks: Inks) -> void:
	skull(canvas, Vector2i(4, 10), inks)
	# Spine and ribs.
	PixelCanvas.fill(canvas, Rect2i(18, 18, 24, 2), inks.bone)
	for rib in range(20, 42, 6):
		PixelCanvas.fill(canvas, Rect2i(rib, 10, 2, 8), inks.bone_light)
		PixelCanvas.fill(canvas, Rect2i(rib, 20, 2, 8), inks.bone_shadow)
	# Hips, and a leg thrown out to the side.
	PixelCanvas.fill(canvas, Rect2i(40, 14, 6, 10), inks.bone)
	for step in 12:
		PixelCanvas.px(canvas, 46 + step, 16 + step / 2, inks.bone)
		PixelCanvas.px(canvas, 46 + step, 22 + step / 3, inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(54, 24, 4, 4), inks.bone)


# --- The armory -----------------------------------------------------------------


## A suit of plate on a post: helm, pauldrons and cuirass.
static func _armour_stand(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(10, 70, 20, 6), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(8, 74, 24, 2), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(18, 52, 4, 20), inks.wood)
	# Cuirass, narrowing to the waist.
	for y in range(28, 54):
		var half: int = 12 - (y - 28) / 4
		for x in range(20 - half, 20 + half):
			var colour: Color = inks.iron_light if x < 18 else inks.iron
			if x >= 20 + half - 2:
				colour = inks.iron_dark
			PixelCanvas.px(canvas, x, y, colour)
	# Pauldrons.
	PixelCanvas.fill(canvas, Rect2i(4, 26, 10, 8), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(26, 26, 10, 8), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(4, 26, 10, 2), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(26, 26, 10, 2), inks.iron_light)
	# Helm with a dark visor slit.
	PixelCanvas.fill(canvas, Rect2i(12, 6, 16, 20), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(12, 6, 4, 20), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(26, 8, 2, 18), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(14, 14, 12, 4), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(16, 24, 8, 2), inks.iron_dark)


## A bench of weapons: a sword, an axe and a spare blade laid out on it.
static func _weapon_table(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 14, 92, 22), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 36, 8, 16), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(82, 36, 8, 16), inks.wood_dark)
	# A sword lying across the boards.
	PixelCanvas.fill(canvas, Rect2i(12, 20, 40, 4), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(12, 24, 40, 2), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(52, 18, 2, 8), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(54, 20, 10, 4), inks.wood_dark)
	# An axe beside it: haft and head.
	PixelCanvas.fill(canvas, Rect2i(16, 30, 36, 4), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(12, 26, 8, 12), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(12, 26, 2, 12), inks.iron_light)
	# A spare blade propped against the far end.
	PixelCanvas.fill(canvas, Rect2i(68, 18, 4, 16), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(66, 32, 8, 2), inks.gold)


## A heater shield with a painted field and a heraldic cross.
static func _shield(canvas: Image, inks: Inks) -> void:
	for y in range(2, 34):
		# Square at the top, tapering to a point at the bottom.
		var half: int = 14 if y < 18 else 14 - (y - 16)
		for x in range(16 - half, 16 + half):
			var colour: Color = inks.cloth if x < 16 else inks.cloth_shadow
			if x <= 16 - half + 2 or y == 2:
				colour = inks.cloth_light
			PixelCanvas.px(canvas, x, y, colour)
	PixelCanvas.fill(canvas, Rect2i(14, 6, 4, 20), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 16, 4), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(2, 2, 28, 2), inks.iron_light)


## A banded crate.
static func _crate(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 4, 44, 42), inks.wood_light, inks.wood, inks.wood_dark)
	for band in [8, 38]:
		PixelCanvas.fill(canvas, Rect2i(2, band, 44, 4), inks.wood_dark)
	# Crossed braces.
	for step in 30:
		PixelCanvas.px(canvas, 6 + step, 14 + step / 2, inks.wood_light)
		PixelCanvas.px(canvas, 42 - step, 14 + step / 2, inks.wood_dark)


## A barrel, hooped in iron.
static func _barrel(canvas: Image, inks: Inks) -> void:
	for y in range(4, 42):
		var inset: int = 2 if y < 8 or y > 36 else 0
		for x in range(2 + inset, 30 - inset):
			var colour: Color = inks.wood
			if x < 8:
				colour = inks.wood_light
			elif x > 22:
				colour = inks.wood_dark
			PixelCanvas.px(canvas, x, y, colour)
	for hoop in [10, 30]:
		PixelCanvas.fill(canvas, Rect2i(2, hoop, 28, 4), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(2, hoop, 28, 2), inks.iron_light)
	# Lid, seen from a little above.
	PixelCanvas.fill(canvas, Rect2i(6, 4, 20, 4), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(8, 4, 16, 2), inks.bone_shadow)


## A crate that has been broken open: the bottom of the box still standing, its
## sides snapped off low, and planks thrown across it and onto the floor.
static func _crate_broken(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(6, 18, 36, 12), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 23, 36, 2), inks.wood_dark)
	# Where the sides broke, jagged.
	for x in range(6, 42, 4):
		PixelCanvas.fill(canvas, Rect2i(x, 15 + x % 3, 3, 4), inks.wood)
		PixelCanvas.px(canvas, x, 15 + x % 3, inks.wood_light)
	# Two planks thrown down across it, three pixels thick.
	for step in 3:
		PixelCanvas.line(
			canvas,
			Vector2i(2, 27 + step),
			Vector2i(20, 9 + step),
			inks.wood if step < 2 else inks.wood_dark
		)
		PixelCanvas.line(
			canvas,
			Vector2i(27, 8 + step),
			Vector2i(47, 24 + step),
			inks.wood if step < 2 else inks.wood_dark
		)
	PixelCanvas.line(canvas, Vector2i(2, 27), Vector2i(20, 9), inks.wood_light)
	PixelCanvas.line(canvas, Vector2i(27, 8), Vector2i(47, 24), inks.wood_light)
	# Splinters on the stone.
	for spot in [Vector2i(10, 29), Vector2i(24, 29), Vector2i(45, 29), Vector2i(3, 20)]:
		PixelCanvas.fill(canvas, Rect2i(spot, Vector2i(2, 1)), inks.wood_light)


## A barrel that has been broken open: its hoop fallen flat and its staves splayed
## out round it like the petals of something that died.
static func _barrel_broken(canvas: Image, inks: Inks) -> void:
	# The staves, lying out from where the barrel stood.
	var staves: Array[Vector2i] = [
		Vector2i(4, 14), Vector2i(10, 6), Vector2i(20, 3), Vector2i(30, 6), Vector2i(36, 14)
	]
	for end in staves:
		for thick in 3:
			PixelCanvas.line(
				canvas,
				Vector2i(20 + thick - 1, 20),
				end + Vector2i(thick - 1, 0),
				inks.wood_light if thick == 0 else inks.wood if thick == 1 else inks.wood_dark
			)
	# The hoop, fallen flat round the foot, and what was in it soaked into the floor.
	PixelCanvas.ellipse(canvas, Vector2i(20, 21), Vector2i(14, 4), inks.iron)
	PixelCanvas.ellipse(canvas, Vector2i(20, 21), Vector2i(11, 2), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 19, 24, 1), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(14, 24, 12, 2), inks.wood)


## A spiked barricade: a beam on crossed legs, stakes pointing outwards.
static func _barricade(canvas: Image, inks: Inks) -> void:
	for stake in range(8, 120, 16):
		for step in 20:
			PixelCanvas.px(
				canvas, stake + step / 3, 26 - step, inks.wood_light if step < 6 else inks.wood
			)
			PixelCanvas.px(canvas, stake + 2 + step / 3, 26 - step, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(4, 26, 120, 10), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(4, 26, 120, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(4, 34, 120, 2), inks.wood_dark)
	for leg in [12, 100]:
		for step in 20:
			PixelCanvas.fill(canvas, Rect2i(leg + step, 36 + step, 4, 2), inks.wood_dark)
			PixelCanvas.fill(canvas, Rect2i(leg + 16 - step, 36 + step, 4, 2), inks.wood)


## A carpet runner, bordered in gold, worn down its middle.
static func _runner(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(2, 2, 60, 188), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(2, 2, 4, 188), inks.cloth_light)
	PixelCanvas.fill(canvas, Rect2i(58, 2, 4, 188), inks.cloth_shadow)
	for border in [8, 54]:
		PixelCanvas.fill(canvas, Rect2i(border, 6, 2, 180), inks.gold)
	# A long cross worked into it, and a worn path down the centre.
	PixelCanvas.fill(canvas, Rect2i(30, 40, 4, 112), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(18, 68, 28, 4), inks.gold)
	for step in range(12, 184, 10):
		PixelCanvas.px(canvas, 26 + step % 3, step, inks.cloth_shadow)


# --- The alchemy lab --------------------------------------------------------------


## The lab's centrepiece: a bench of vats and flasks. Its liquid is lit by the room's
## own green light rather than glowing on its own.
static func _alchemy_table(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(4, 36, 120, 24), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(10, 60, 10, 26), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(108, 60, 10, 26), inks.wood_dark)
	# A tall jar on the left, half full.
	PixelCanvas.fill(canvas, Rect2i(12, 8, 28, 28), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(12, 8, 4, 28), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(14, 18, 24, 16), inks.poison)
	PixelCanvas.fill(canvas, Rect2i(14, 18, 24, 2), inks.poison_light)
	PixelCanvas.fill(canvas, Rect2i(18, 4, 16, 4), inks.copper)
	# A cauldron in the middle, its surface catching the light.
	PixelCanvas.fill(canvas, Rect2i(48, 16, 36, 20), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(48, 16, 4, 20), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(80, 18, 4, 18), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(52, 12, 28, 6), inks.poison)
	PixelCanvas.fill(canvas, Rect2i(54, 12, 10, 2), inks.poison_light)
	# Two flasks on the right.
	for flask in [Vector2i(92, 18), Vector2i(108, 22)]:
		var height: int = 36 - flask.y
		PixelCanvas.fill(canvas, Rect2i(flask.x, flask.y, 12, height), inks.glass)
		PixelCanvas.fill(canvas, Rect2i(flask.x, flask.y, 2, height), inks.glass_light)
		PixelCanvas.fill(
			canvas, Rect2i(flask.x + 2, flask.y + height / 2, 8, height / 2), inks.poison_dark
		)
		PixelCanvas.fill(canvas, Rect2i(flask.x + 4, flask.y - 4, 4, 4), inks.glass)


## A shelf of bottles, stoppered and labelled by colour.
static func _potion_shelf(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 2, 92, 76), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 6, 84, 68), inks.wood_dark)
	for shelf in [30, 54, 72]:
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 84, 4), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(6, shelf, 84, 2), inks.wood_light)
	var liquids: Array[Color] = [inks.poison, inks.cloth, inks.glass_light, inks.poison_light]
	for shelf in [30, 54]:
		for index in 5:
			var x: int = 10 + index * 16
			var top: int = shelf - 18
			PixelCanvas.fill(canvas, Rect2i(x, top, 10, 18), inks.glass)
			PixelCanvas.fill(canvas, Rect2i(x, top, 2, 18), inks.glass_light)
			PixelCanvas.fill(
				canvas, Rect2i(x + 2, top + 8, 6, 10), liquids[(index + shelf) % liquids.size()]
			)
			PixelCanvas.fill(canvas, Rect2i(x + 2, top - 4, 6, 4), inks.copper)


## A copper still over a cold furnace, with a coil running off it.
static func _still(canvas: Image, inks: Inks) -> void:
	# Furnace: stone, its mouth dark and unlit.
	PixelCanvas.box(
		canvas, Rect2i(4, 60, 64, 32), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.fill(canvas, Rect2i(16, 70, 28, 16), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(18, 82, 24, 4), inks.stone_deep)
	# Boiler, a copper dome narrowing to its neck.
	for y in range(24, 60):
		var half: int = 24 - absi(y - 40) / 2
		for x in range(34 - half, 34 + half):
			var colour: Color = inks.copper
			if x < 34 - half + 6:
				colour = inks.copper_light
			elif x > 34 + half - 6:
				colour = inks.copper_dark
			PixelCanvas.px(canvas, x, y, colour)
	PixelCanvas.fill(canvas, Rect2i(28, 14, 12, 12), inks.copper)
	PixelCanvas.fill(canvas, Rect2i(28, 14, 4, 12), inks.copper_light)
	# The coil, running off to the side and down.
	for step in 24:
		PixelCanvas.px(canvas, 40 + step, 12 + (step % 3), inks.copper_light)
		PixelCanvas.px(canvas, 40 + step, 14 + (step % 3), inks.copper_dark)
	PixelCanvas.fill(canvas, Rect2i(62, 18, 4, 40), inks.copper)


## A drain set into the floor, its bars over a black hole.
static func _grate(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 2, 60, 60), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 8, 48, 48), inks.outline)
	for bar in range(12, 56, 12):
		PixelCanvas.fill(canvas, Rect2i(bar, 8, 4, 48), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(bar, 8, 2, 48), inks.iron_light)
	for rail in [20, 40]:
		PixelCanvas.fill(canvas, Rect2i(8, rail, 48, 2), inks.iron_dark)


## An iron cage hung from the ceiling, with what is left of its occupant.
static func _cage(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(18, 2, 4, 10), inks.iron)
	PixelCanvas.px(canvas, 18, 2, inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 24, 4), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(8, 52, 24, 4), inks.iron)
	for bar in [8, 16, 24, 30]:
		PixelCanvas.fill(canvas, Rect2i(bar, 12, 2, 44), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 2, 44), inks.iron_light)
	skull(canvas, Vector2i(12, 36), inks)
	PixelCanvas.fill(canvas, Rect2i(12, 48, 16, 2), inks.bone_shadow)


# --- The spider nest --------------------------------------------------------------


## A sheet of web filling a corner, spun from the top left.
static func _web_corner(canvas: Image, inks: Inks) -> void:
	var hub: Vector2i = Vector2i(4, 4)
	var spokes: Array[Vector2i] = [
		Vector2i(88, 8), Vector2i(88, 38), Vector2i(74, 74), Vector2i(38, 88), Vector2i(8, 88)
	]
	for spoke in spokes:
		PixelCanvas.line(canvas, hub, spoke, inks.web)
	# Rings between neighbouring spokes, each one sagging away from the hub under
	# its own weight. Straight rings read as a net or a window, not a web.
	for ring in [0.32, 0.58, 0.8, 0.96]:
		for index in range(spokes.size() - 2):
			var from: Vector2i = hub + Vector2i(Vector2(spokes[index] - hub) * ring)
			var to: Vector2i = hub + Vector2i(Vector2(spokes[index + 2] - hub) * ring)
			var sag: Vector2 = (Vector2(from + to) * 0.5 - Vector2(hub)) * 0.22
			PixelCanvas.curve(canvas, from, to, sag, inks.web_light if ring > 0.7 else inks.web)
	# Loose strands trailing off the far edges, where the web has torn away.
	PixelCanvas.line(canvas, Vector2i(74, 74), Vector2i(92, 92), inks.web)
	PixelCanvas.line(canvas, Vector2i(38, 88), Vector2i(46, 92), inks.web)
	PixelCanvas.line(canvas, Vector2i(88, 38), Vector2i(92, 46), inks.web)


## Web hanging off a wall, with something wrapped in it.
static func _web_strand(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(2, 2, 44, 4), inks.web_light)
	for strand in [6, 18, 30, 42]:
		PixelCanvas.line(canvas, Vector2i(strand, 4), Vector2i(strand + 2, 58), inks.web)
	for droop in [16, 32, 48, 60]:
		PixelCanvas.line(canvas, Vector2i(4, droop - 4), Vector2i(22, droop), inks.web_light)
		PixelCanvas.line(canvas, Vector2i(22, droop), Vector2i(44, droop - 6), inks.web_light)
	# A bundle caught halfway down.
	PixelCanvas.ellipse(canvas, Vector2i(24, 40), Vector2i(10, 16), inks.web)
	PixelCanvas.ellipse(canvas, Vector2i(22, 38), Vector2i(6, 12), inks.web_light)


## A clutch of egg sacs.
static func _egg_cluster(canvas: Image, inks: Inks, rng: DeterministicRng) -> void:
	var eggs: Array[Vector3i] = [
		Vector3i(18, 32, 16), Vector3i(40, 34, 14), Vector3i(28, 18, 12), Vector3i(52, 24, 10)
	]
	for egg in eggs:
		PixelCanvas.ellipse(canvas, Vector2i(egg.x, egg.y), Vector2i(egg.z, egg.z - 2), inks.web)
		PixelCanvas.ellipse(
			canvas, Vector2i(egg.x - 2, egg.y - 2), Vector2i(egg.z - 6, egg.z - 6), inks.web_light
		)
		PixelCanvas.px(canvas, egg.x + 2, egg.y + 2, inks.poison_dark)
	for i in 6:
		PixelCanvas.px(canvas, rng.next_int(6, 60), rng.next_int(40, 48), inks.web)


## Somebody wrapped and left for later.
static func _cocoon(canvas: Image, inks: Inks) -> void:
	for y in range(4, 64):
		var half: int = 12 - absi(y - 32) / 4
		for x in range(18 - half, 18 + half):
			var colour: Color = inks.web
			if x < 18 - half + 4:
				colour = inks.web_light
			elif x > 18 + half - 4:
				colour = inks.stone_mid
			PixelCanvas.px(canvas, x, y, colour)
	# Wrapping, and the shape of a face pressed against it.
	for wrap in range(8, 62, 8):
		PixelCanvas.line(canvas, Vector2i(6, wrap), Vector2i(28, wrap + 4), inks.web_light)
	PixelCanvas.ellipse(canvas, Vector2i(18, 18), Vector2i(6, 8), inks.bone_shadow)
	PixelCanvas.px(canvas, 16, 16, inks.outline)
	PixelCanvas.px(canvas, 20, 16, inks.outline)
