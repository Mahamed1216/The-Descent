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

const ATLAS_SIZE: Vector2i = Vector2i(256, 240)

## Where each prop sits in the atlas. The anchor is the bottom centre of the region.
##
## Every region is an even number of pixels wide, so a mirrored prop is drawn in
## the same place, and every one keeps a clear pixel of margin for its outline.
## `prop_painter_test` holds both rules, and checks that no two regions overlap.
const LAYOUT: Dictionary = {
	# The catacombs, and the furniture every dungeon shares.
	&"sarcophagus": Rect2i(0, 0, 48, 34),
	&"statue": Rect2i(48, 0, 22, 42),
	&"weapon_rack": Rect2i(70, 0, 34, 26),
	&"banner": Rect2i(104, 0, 16, 32),
	&"chain": Rect2i(120, 0, 8, 32),
	&"tomb": Rect2i(128, 0, 56, 46),
	&"candelabra": Rect2i(184, 0, 16, 34),
	&"armour_stand": Rect2i(200, 0, 20, 40),
	&"cocoon": Rect2i(220, 0, 18, 34),
	&"shield": Rect2i(238, 0, 16, 18),
	&"still": Rect2i(0, 48, 36, 48),
	&"alchemy_table": Rect2i(36, 48, 64, 44),
	&"potion_shelf": Rect2i(100, 48, 48, 40),
	&"bone_shelf": Rect2i(148, 48, 34, 38),
	&"web_corner": Rect2i(182, 48, 48, 48),
	&"cage": Rect2i(230, 48, 20, 30),
	&"web_strand": Rect2i(0, 96, 24, 32),
	&"grate": Rect2i(24, 96, 32, 32),
	&"egg_cluster": Rect2i(56, 96, 34, 26),
	&"crate": Rect2i(90, 96, 24, 24),
	&"barrel": Rect2i(114, 96, 16, 22),
	&"skeleton": Rect2i(130, 96, 30, 16),
	&"skull_pile": Rect2i(160, 96, 20, 14),
	&"bones": Rect2i(180, 96, 20, 11),
	&"candles": Rect2i(200, 96, 14, 14),
	&"rubble": Rect2i(214, 96, 26, 14),
	&"weapon_table": Rect2i(0, 130, 48, 28),
	&"barricade": Rect2i(48, 130, 64, 30),
	&"runner": Rect2i(112, 130, 32, 96),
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
		var canvas: Image = Image.create(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
		canvas.fill(Color(0, 0, 0, 0))
		_paint_prop(canvas, kind, inks, rng.derive(String(kind)))
		PixelCanvas.outline(canvas, inks.outline)
		atlas.blit_rect(canvas, Rect2i(Vector2i.ZERO, region.size), region.position)
	return atlas


## Region of [param kind] in the atlas, or an empty rectangle for an unknown kind.
static func region_of(kind: StringName) -> Rect2i:
	return LAYOUT.get(kind, Rect2i())


## The anchor within [param kind]'s region: bottom centre, where it meets the floor.
static func anchor_of(kind: StringName) -> Vector2i:
	var region: Rect2i = region_of(kind)
	return Vector2i(region.size.x / 2, region.size.y - 1)


static func _paint_prop(canvas: Image, kind: StringName, inks: Inks, rng: DeterministicRng) -> void:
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
	PixelCanvas.box(canvas, Rect2i(1, 1, 46, 22), inks.stone_light, inks.stone_mid, inks.stone_dark)
	# The recessed panel the effigy lies in.
	PixelCanvas.fill(canvas, Rect2i(6, 5, 36, 14), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(6, 5, 36, 1), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 5, 1, 14), inks.stone_dark)
	# The effigy lies with its head to the left: a round head, broad shoulders, a
	# robe narrowing to the feet, and hands folded on the chest.
	PixelCanvas.fill(canvas, Rect2i(9, 9, 4, 6), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(10, 8, 2, 8), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(12, 10, 1, 4), inks.stone_dark)
	for x in range(13, 39):
		var half: int = 4 if x < 18 else (3 if x < 30 else 2)
		for y in range(12 - half, 12 + half):
			var colour: Color = inks.stone_light if y < 12 else inks.stone_mid
			if y == 12 + half - 1:
				colour = inks.stone_dark
			PixelCanvas.px(canvas, x, y, colour)
	for x in range(20, 37, 5):
		PixelCanvas.px(canvas, x, 12, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(17, 10, 3, 3), inks.stone_mid)
	PixelCanvas.px(canvas, 17, 10, inks.stone_light)
	# Front face, darker, with two carved panels and a foot shadow.
	PixelCanvas.fill(canvas, Rect2i(1, 23, 46, 9), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(1, 23, 46, 1), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(5, 25, 17, 5), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(26, 25, 17, 5), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(1, 32, 46, 1), inks.stone_deep)


## A hooded mourner on a plinth, lit from the upper left.
static func _statue(canvas: Image, inks: Inks) -> void:
	# Plinth: lit top, darker front.
	PixelCanvas.fill(canvas, Rect2i(2, 33, 18, 3), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(2, 36, 18, 5), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(2, 40, 18, 1), inks.stone_deep)
	# Robe, widening towards the base, shadowed on its right.
	for y in range(12, 33):
		var half: int = 3 + (y - 12) / 4
		for x in range(11 - half, 11 + half):
			var colour: Color = inks.stone_light if x < 11 else inks.stone_mid
			if x == 11 + half - 1:
				colour = inks.stone_dark
			PixelCanvas.px(canvas, x, y, colour)
	# Folds.
	for y in range(18, 32, 3):
		PixelCanvas.px(canvas, 9, y, inks.stone_mid)
		PixelCanvas.px(canvas, 13, y + 1, inks.stone_dark)
	# Hands clasped at the chest.
	PixelCanvas.fill(canvas, Rect2i(9, 16, 4, 2), inks.bone_shadow)
	# Hood, rounded, with a face in its shadow rather than a hole.
	PixelCanvas.fill(canvas, Rect2i(8, 2, 6, 11), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(7, 4, 8, 8), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(12, 3, 3, 9), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(9, 6, 3, 5), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(9, 8, 2, 3), inks.stone_mid)
	PixelCanvas.px(canvas, 11, 6, inks.stone_deep)


## Loose stone fallen from above.
static func _rubble(canvas: Image, inks: Inks, rng: DeterministicRng) -> void:
	var stones: Array[Rect2i] = [
		Rect2i(2, 6, 8, 6), Rect2i(9, 3, 9, 8), Rect2i(16, 7, 8, 5), Rect2i(6, 9, 6, 3)
	]
	for stone in stones:
		PixelCanvas.box(canvas, stone, inks.stone_light, inks.stone_mid, inks.stone_dark)
	for i in 5:
		PixelCanvas.px(canvas, rng.next_int(1, 24), rng.next_int(11, 12), inks.stone_mid)


# --- Bone and wax -----------------------------------------------------------------


## A skull six pixels wide: a rounded crown, two sockets, a nose and a narrower
## jaw, lit from the upper left.
static func _skull(canvas: Image, at: Vector2i, inks: Inks) -> void:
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
	_skull(canvas, Vector2i(1, 7), inks)
	_skull(canvas, Vector2i(7, 7), inks)
	_skull(canvas, Vector2i(13, 7), inks)
	_skull(canvas, Vector2i(4, 2), inks)
	_skull(canvas, Vector2i(10, 2), inks)


static func _bones(canvas: Image, inks: Inks, rng: DeterministicRng) -> void:
	# Two long bones crossed, knobbed at both ends, and a skull beside them.
	for step in 12:
		PixelCanvas.px(canvas, 2 + step, 3 + step / 3, inks.bone)
		PixelCanvas.px(
			canvas, 2 + step, 7 - step / 3, inks.bone_light if step % 3 == 0 else inks.bone
		)
	for end in [Vector2i(1, 2), Vector2i(13, 6), Vector2i(1, 7), Vector2i(13, 3)]:
		PixelCanvas.fill(canvas, Rect2i(end.x, end.y, 2, 2), inks.bone)
	_skull(canvas, Vector2i(13, 4), inks)
	PixelCanvas.px(canvas, rng.next_int(4, 9), 9, inks.bone_shadow)


## Three stubs of candle standing in their own melted wax. Unlit: a flame is a
## light, and lights are placed by the level rather than painted.
static func _candles(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(1, 11, 12, 2), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(2, 12, 10, 1), inks.bone_shadow)
	# Each candle a column of wax with a lit left side, a shadowed right, a rim of
	# pooled wax at its top and a drip down its front.
	for candle in [Vector3i(2, 5, 3), Vector3i(5, 2, 4), Vector3i(9, 6, 3)]:
		var x: int = candle.x
		var top: int = candle.y
		var width: int = candle.z
		PixelCanvas.fill(canvas, Rect2i(x, top, width, 11 - top), inks.bone)
		PixelCanvas.fill(canvas, Rect2i(x, top, 1, 11 - top), inks.wax)
		PixelCanvas.fill(canvas, Rect2i(x + width - 1, top, 1, 11 - top), inks.bone_shadow)
		PixelCanvas.fill(canvas, Rect2i(x, top, width, 1), inks.bone_light)
		PixelCanvas.px(canvas, x + 1, top + 2, inks.wax)
		PixelCanvas.px(canvas, x + 1, top + 3, inks.wax)
		PixelCanvas.px(canvas, x + width / 2, top - 1, inks.outline)


# --- Wood, iron and cloth -----------------------------------------------------


static func _weapon_rack(canvas: Image, inks: Inks) -> void:
	# Swords standing in the rack, behind the frame.
	for x in [8, 13, 18, 23]:
		PixelCanvas.fill(canvas, Rect2i(x, 2, 2, 17), inks.iron_light)
		PixelCanvas.fill(canvas, Rect2i(x + 1, 2, 1, 17), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(x - 1, 5, 4, 1), inks.gold)
		PixelCanvas.fill(canvas, Rect2i(x, 3, 2, 2), inks.wood)
	# Frame: two uprights and two rails.
	for x in [3, 28]:
		PixelCanvas.fill(canvas, Rect2i(x, 3, 3, 21), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(x, 3, 1, 21), inks.wood_light)
	for y in [7, 18]:
		PixelCanvas.fill(canvas, Rect2i(3, y, 28, 2), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(3, y, 28, 1), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(3, 23, 28, 1), inks.wood_dark)


## A torn heraldic banner in blood red, hung from a rod, with a gold sword sigil.
static func _banner(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(1, 1, 14, 2), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(1, 1, 14, 1), inks.wood_light)
	for y in range(3, 30):
		for x in range(2, 14):
			var colour: Color = inks.cloth
			if x <= 3:
				colour = inks.cloth_light
			elif x >= 12:
				colour = inks.cloth_shadow
			PixelCanvas.px(canvas, x, y, colour)
	# Torn lower edge.
	for x in range(2, 14):
		var cut: int = 30 - ((x * 7) % 4)
		for y in range(cut, 31):
			PixelCanvas.px(canvas, x, y, Color(0, 0, 0, 0))
	# Sigil: a sword with a ring about its crossguard.
	PixelCanvas.fill(canvas, Rect2i(7, 7, 2, 16), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(4, 11, 8, 1), inks.gold)
	PixelCanvas.px(canvas, 5, 9, inks.gold)
	PixelCanvas.px(canvas, 10, 9, inks.gold)
	PixelCanvas.px(canvas, 5, 13, inks.gold)
	PixelCanvas.px(canvas, 10, 13, inks.gold)


static func _chain(canvas: Image, inks: Inks) -> void:
	for y in range(1, 26, 4):
		PixelCanvas.fill(canvas, Rect2i(2, y, 4, 3), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(3, y + 1, 2, 1), inks.outline)
		PixelCanvas.px(canvas, 2, y, inks.iron_light)
		PixelCanvas.fill(canvas, Rect2i(3, y + 3, 2, 1), inks.iron_dark)


# --- The ossuary ----------------------------------------------------------------


## The centrepiece of a crypt: a raised tomb on a stepped dais, its lid carved with
## the figure of whoever is in it.
static func _tomb(canvas: Image, inks: Inks) -> void:
	# Dais, two steps, lit along each tread.
	PixelCanvas.box(canvas, Rect2i(1, 32, 54, 13), inks.stone_mid, inks.stone_dark, inks.stone_deep)
	PixelCanvas.box(canvas, Rect2i(4, 28, 48, 6), inks.stone_light, inks.stone_mid, inks.stone_dark)
	# Chest, with two sunken panels.
	PixelCanvas.box(
		canvas, Rect2i(6, 17, 44, 13), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.fill(canvas, Rect2i(10, 20, 13, 7), inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(33, 20, 13, 7), inks.stone_dark)
	# Lid: a slab seen from above, with a recessed bed for the effigy.
	PixelCanvas.box(canvas, Rect2i(4, 2, 48, 16), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(8, 5, 40, 10), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(8, 5, 40, 1), inks.stone_dark)
	# The effigy: head to the left, hands folded, robe narrowing to the feet.
	PixelCanvas.fill(canvas, Rect2i(11, 8, 4, 5), inks.stone_light)
	PixelCanvas.fill(canvas, Rect2i(12, 7, 2, 7), inks.stone_light)
	PixelCanvas.px(canvas, 14, 10, inks.stone_dark)
	for x in range(15, 44):
		var half: int = 4 if x < 20 else (3 if x < 33 else 2)
		for y in range(10 - half, 10 + half):
			var colour: Color = inks.stone_light if y < 10 else inks.stone_mid
			if y == 10 + half - 1:
				colour = inks.stone_dark
			PixelCanvas.px(canvas, x, y, colour)
	PixelCanvas.fill(canvas, Rect2i(19, 8, 3, 3), inks.stone_mid)
	PixelCanvas.px(canvas, 19, 8, inks.stone_light)


## A niche of stone shelves with the dead stacked on them.
static func _bone_shelf(canvas: Image, inks: Inks) -> void:
	# Frame and the shadow inside it.
	PixelCanvas.box(canvas, Rect2i(1, 1, 32, 36), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(3, 3, 28, 32), inks.stone_deep)
	for shelf in [13, 24, 34]:
		PixelCanvas.fill(canvas, Rect2i(3, shelf, 28, 2), inks.stone_mid)
		PixelCanvas.fill(canvas, Rect2i(3, shelf, 28, 1), inks.stone_light)
	# Skulls on the upper shelves, long bones stacked on the lowest.
	for column in [4, 11, 18, 25]:
		_skull(canvas, Vector2i(column, 7), inks)
		_skull(canvas, Vector2i(column, 18), inks)
	for row in [28, 31]:
		PixelCanvas.fill(canvas, Rect2i(4, row, 26, 2), inks.bone)
		for knob in range(4, 30, 6):
			PixelCanvas.px(canvas, knob, row, inks.bone_light)
			PixelCanvas.px(canvas, knob + 3, row + 1, inks.bone_shadow)


## An iron candelabrum, its candles unlit: a flame is a light, and lights are placed
## by the level rather than painted.
static func _candelabra(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 29, 8, 3), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(3, 31, 10, 2), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(7, 12, 2, 18), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(7, 12, 1, 18), inks.iron_light)
	# Arms out to the two outer candles.
	PixelCanvas.fill(canvas, Rect2i(2, 12, 12, 1), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(2, 10, 1, 3), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(13, 10, 1, 3), inks.iron)
	for candle in [Vector2i(2, 4), Vector2i(7, 1), Vector2i(12, 4)]:
		var height: int = 10 - candle.y + candle.y / 2
		PixelCanvas.fill(canvas, Rect2i(candle.x, candle.y, 2, height), inks.bone)
		PixelCanvas.fill(canvas, Rect2i(candle.x, candle.y, 1, height), inks.wax)
		PixelCanvas.px(canvas, candle.x, candle.y, inks.bone_light)
		PixelCanvas.px(canvas, candle.x + 1, candle.y + 2, inks.wax)


## What is left of somebody, lying where they fell.
static func _skeleton(canvas: Image, inks: Inks) -> void:
	_skull(canvas, Vector2i(2, 5), inks)
	# Spine and ribs.
	PixelCanvas.fill(canvas, Rect2i(9, 9, 12, 1), inks.bone)
	for rib in range(10, 21, 3):
		PixelCanvas.fill(canvas, Rect2i(rib, 5, 1, 4), inks.bone_light)
		PixelCanvas.fill(canvas, Rect2i(rib, 10, 1, 4), inks.bone_shadow)
	# Hips, and a leg thrown out to the side.
	PixelCanvas.fill(canvas, Rect2i(20, 7, 3, 5), inks.bone)
	for step in 6:
		PixelCanvas.px(canvas, 23 + step, 8 + step / 2, inks.bone)
		PixelCanvas.px(canvas, 23 + step, 11 + step / 3, inks.bone_shadow)
	PixelCanvas.fill(canvas, Rect2i(27, 12, 2, 2), inks.bone)


# --- The armory -----------------------------------------------------------------


## A suit of plate on a post: helm, pauldrons and cuirass.
static func _armour_stand(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(5, 35, 10, 3), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(4, 37, 12, 1), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(9, 26, 2, 10), inks.wood)
	# Cuirass, narrowing to the waist.
	for y in range(14, 27):
		var half: int = 6 - (y - 14) / 4
		for x in range(10 - half, 10 + half):
			var colour: Color = inks.iron_light if x < 9 else inks.iron
			if x >= 10 + half - 1:
				colour = inks.iron_dark
			PixelCanvas.px(canvas, x, y, colour)
	# Pauldrons.
	PixelCanvas.fill(canvas, Rect2i(2, 13, 5, 4), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(13, 13, 5, 4), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(2, 13, 5, 1), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(13, 13, 5, 1), inks.iron_light)
	# Helm with a dark visor slit.
	PixelCanvas.fill(canvas, Rect2i(6, 3, 8, 10), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(6, 3, 2, 10), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(13, 4, 1, 9), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(7, 7, 6, 2), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(8, 12, 4, 1), inks.iron_dark)


## A bench of weapons: a sword, an axe and a spare blade laid out on it.
static func _weapon_table(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(1, 7, 46, 11), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(3, 18, 4, 8), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(41, 18, 4, 8), inks.wood_dark)
	# A sword lying across the boards.
	PixelCanvas.fill(canvas, Rect2i(6, 10, 20, 2), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(6, 12, 20, 1), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(26, 9, 1, 4), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(27, 10, 5, 2), inks.wood_dark)
	# An axe beside it: haft and head.
	PixelCanvas.fill(canvas, Rect2i(8, 15, 18, 2), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 13, 4, 6), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(6, 13, 1, 6), inks.iron_light)
	# A spare blade propped against the far end.
	PixelCanvas.fill(canvas, Rect2i(34, 9, 2, 8), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(33, 16, 4, 1), inks.gold)


## A heater shield with a painted field and a heraldic cross.
static func _shield(canvas: Image, inks: Inks) -> void:
	for y in range(1, 17):
		# Square at the top, tapering to a point at the bottom.
		var half: int = 7 if y < 9 else 7 - (y - 8)
		for x in range(8 - half, 8 + half):
			var colour: Color = inks.cloth if x < 8 else inks.cloth_shadow
			if x <= 8 - half + 1 or y == 1:
				colour = inks.cloth_light
			PixelCanvas.px(canvas, x, y, colour)
	PixelCanvas.fill(canvas, Rect2i(7, 3, 2, 10), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(4, 6, 8, 2), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(1, 1, 14, 1), inks.iron_light)


## A banded crate.
static func _crate(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(1, 2, 22, 21), inks.wood_light, inks.wood, inks.wood_dark)
	for band in [4, 19]:
		PixelCanvas.fill(canvas, Rect2i(1, band, 22, 2), inks.wood_dark)
	# Crossed braces.
	for step in 15:
		PixelCanvas.px(canvas, 3 + step, 7 + step / 2, inks.wood_light)
		PixelCanvas.px(canvas, 21 - step, 7 + step / 2, inks.wood_dark)


## A barrel, hooped in iron.
static func _barrel(canvas: Image, inks: Inks) -> void:
	for y in range(2, 21):
		var inset: int = 1 if y < 4 or y > 18 else 0
		for x in range(1 + inset, 15 - inset):
			var colour: Color = inks.wood
			if x < 4:
				colour = inks.wood_light
			elif x > 11:
				colour = inks.wood_dark
			PixelCanvas.px(canvas, x, y, colour)
	for hoop in [5, 15]:
		PixelCanvas.fill(canvas, Rect2i(1, hoop, 14, 2), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(1, hoop, 14, 1), inks.iron_light)
	# Lid, seen from a little above.
	PixelCanvas.fill(canvas, Rect2i(3, 2, 10, 2), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(4, 2, 8, 1), inks.bone_shadow)


## A spiked barricade: a beam on crossed legs, stakes pointing outwards.
static func _barricade(canvas: Image, inks: Inks) -> void:
	for stake in range(4, 60, 8):
		for step in 10:
			PixelCanvas.px(
				canvas, stake + step / 3, 13 - step, inks.wood_light if step < 3 else inks.wood
			)
			PixelCanvas.px(canvas, stake + 1 + step / 3, 13 - step, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(2, 13, 60, 5), inks.wood)
	PixelCanvas.fill(canvas, Rect2i(2, 13, 60, 1), inks.wood_light)
	PixelCanvas.fill(canvas, Rect2i(2, 17, 60, 1), inks.wood_dark)
	for leg in [6, 50]:
		for step in 10:
			PixelCanvas.fill(canvas, Rect2i(leg + step, 18 + step, 2, 1), inks.wood_dark)
			PixelCanvas.fill(canvas, Rect2i(leg + 8 - step, 18 + step, 2, 1), inks.wood)


## A carpet runner, bordered in gold, worn down its middle.
static func _runner(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(1, 1, 30, 94), inks.cloth)
	PixelCanvas.fill(canvas, Rect2i(1, 1, 2, 94), inks.cloth_light)
	PixelCanvas.fill(canvas, Rect2i(29, 1, 2, 94), inks.cloth_shadow)
	for border in [4, 27]:
		PixelCanvas.fill(canvas, Rect2i(border, 3, 1, 90), inks.gold)
	# A long cross worked into it, and a worn path down the centre.
	PixelCanvas.fill(canvas, Rect2i(15, 20, 2, 56), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(9, 34, 14, 2), inks.gold)
	for step in range(6, 92, 5):
		PixelCanvas.px(canvas, 13 + step % 3, step, inks.cloth_shadow)


# --- The alchemy lab --------------------------------------------------------------


## The lab's centrepiece: a bench of vats and flasks. Its liquid is lit by the room's
## own green light rather than glowing on its own.
static func _alchemy_table(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 18, 60, 12), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(5, 30, 5, 13), inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(54, 30, 5, 13), inks.wood_dark)
	# A tall jar on the left, half full.
	PixelCanvas.fill(canvas, Rect2i(6, 4, 14, 14), inks.glass)
	PixelCanvas.fill(canvas, Rect2i(6, 4, 2, 14), inks.glass_light)
	PixelCanvas.fill(canvas, Rect2i(7, 9, 12, 8), inks.poison)
	PixelCanvas.fill(canvas, Rect2i(7, 9, 12, 1), inks.poison_light)
	PixelCanvas.fill(canvas, Rect2i(9, 2, 8, 2), inks.copper)
	# A cauldron in the middle, its surface catching the light.
	PixelCanvas.fill(canvas, Rect2i(24, 8, 18, 10), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(24, 8, 2, 10), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(40, 9, 2, 9), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(26, 6, 14, 3), inks.poison)
	PixelCanvas.fill(canvas, Rect2i(27, 6, 5, 1), inks.poison_light)
	# Two flasks on the right.
	for flask in [Vector2i(46, 9), Vector2i(54, 11)]:
		var height: int = 18 - flask.y
		PixelCanvas.fill(canvas, Rect2i(flask.x, flask.y, 6, height), inks.glass)
		PixelCanvas.fill(canvas, Rect2i(flask.x, flask.y, 1, height), inks.glass_light)
		PixelCanvas.fill(
			canvas, Rect2i(flask.x + 1, flask.y + height / 2, 4, height / 2), inks.poison_dark
		)
		PixelCanvas.fill(canvas, Rect2i(flask.x + 2, flask.y - 2, 2, 2), inks.glass)


## A shelf of bottles, stoppered and labelled by colour.
static func _potion_shelf(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(1, 1, 46, 38), inks.wood_light, inks.wood, inks.wood_dark)
	PixelCanvas.fill(canvas, Rect2i(3, 3, 42, 34), inks.wood_dark)
	for shelf in [15, 27, 36]:
		PixelCanvas.fill(canvas, Rect2i(3, shelf, 42, 2), inks.wood)
		PixelCanvas.fill(canvas, Rect2i(3, shelf, 42, 1), inks.wood_light)
	var liquids: Array[Color] = [inks.poison, inks.cloth, inks.glass_light, inks.poison_light]
	for shelf in [15, 27]:
		for index in 5:
			var x: int = 5 + index * 8
			var top: int = shelf - 9
			PixelCanvas.fill(canvas, Rect2i(x, top, 5, 9), inks.glass)
			PixelCanvas.fill(canvas, Rect2i(x, top, 1, 9), inks.glass_light)
			PixelCanvas.fill(
				canvas, Rect2i(x + 1, top + 4, 3, 5), liquids[(index + shelf) % liquids.size()]
			)
			PixelCanvas.fill(canvas, Rect2i(x + 1, top - 2, 3, 2), inks.copper)


## A copper still over a cold furnace, with a coil running off it.
static func _still(canvas: Image, inks: Inks) -> void:
	# Furnace: stone, its mouth dark and unlit.
	PixelCanvas.box(
		canvas, Rect2i(2, 30, 32, 16), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.fill(canvas, Rect2i(8, 35, 14, 8), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(9, 41, 12, 2), inks.stone_deep)
	# Boiler, a copper dome narrowing to its neck.
	for y in range(12, 30):
		var half: int = 12 - absi(y - 20) / 2
		for x in range(17 - half, 17 + half):
			var colour: Color = inks.copper
			if x < 17 - half + 3:
				colour = inks.copper_light
			elif x > 17 + half - 3:
				colour = inks.copper_dark
			PixelCanvas.px(canvas, x, y, colour)
	PixelCanvas.fill(canvas, Rect2i(14, 7, 6, 6), inks.copper)
	PixelCanvas.fill(canvas, Rect2i(14, 7, 2, 6), inks.copper_light)
	# The coil, running off to the side and down.
	for step in 12:
		PixelCanvas.px(canvas, 20 + step, 6 + (step % 3), inks.copper_light)
		PixelCanvas.px(canvas, 20 + step, 7 + (step % 3), inks.copper_dark)
	PixelCanvas.fill(canvas, Rect2i(31, 9, 2, 20), inks.copper)


## A drain set into the floor, its bars over a black hole.
static func _grate(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(1, 1, 30, 30), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.fill(canvas, Rect2i(4, 4, 24, 24), inks.outline)
	for bar in range(6, 28, 6):
		PixelCanvas.fill(canvas, Rect2i(bar, 4, 2, 24), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(bar, 4, 1, 24), inks.iron_light)
	for rail in [10, 20]:
		PixelCanvas.fill(canvas, Rect2i(4, rail, 24, 1), inks.iron_dark)


## An iron cage hung from the ceiling, with what is left of its occupant.
static func _cage(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(9, 1, 2, 5), inks.iron)
	PixelCanvas.px(canvas, 9, 1, inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(4, 6, 12, 2), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(4, 26, 12, 2), inks.iron)
	for bar in [4, 8, 12, 15]:
		PixelCanvas.fill(canvas, Rect2i(bar, 6, 1, 22), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(4, 6, 1, 22), inks.iron_light)
	_skull(canvas, Vector2i(6, 18), inks)
	PixelCanvas.fill(canvas, Rect2i(6, 24, 8, 1), inks.bone_shadow)


# --- The spider nest --------------------------------------------------------------


## A sheet of web filling a corner, spun from the top left.
static func _web_corner(canvas: Image, inks: Inks) -> void:
	var hub: Vector2i = Vector2i(2, 2)
	var spokes: Array[Vector2i] = [
		Vector2i(44, 4), Vector2i(44, 19), Vector2i(37, 37), Vector2i(19, 44), Vector2i(4, 44)
	]
	for spoke in spokes:
		PixelCanvas.line(canvas, hub, spoke, inks.web)
	# Rings between neighbouring spokes, each one sagging away from the hub under
	# its own weight. Straight rings read as a net or a window, not a web.
	for ring in [0.32, 0.58, 0.8, 0.96]:
		for index in range(spokes.size() - 1):
			var from: Vector2i = hub + Vector2i(Vector2(spokes[index] - hub) * ring)
			var to: Vector2i = hub + Vector2i(Vector2(spokes[index + 1] - hub) * ring)
			var sag: Vector2 = (Vector2(from + to) * 0.5 - Vector2(hub)) * 0.22
			PixelCanvas.curve(canvas, from, to, sag, inks.web_light if ring > 0.7 else inks.web)
	# Loose strands trailing off the far edges, where the web has torn away.
	PixelCanvas.line(canvas, Vector2i(37, 37), Vector2i(46, 46), inks.web)
	PixelCanvas.line(canvas, Vector2i(19, 44), Vector2i(23, 46), inks.web)
	PixelCanvas.line(canvas, Vector2i(44, 19), Vector2i(46, 23), inks.web)


## Web hanging off a wall, with something wrapped in it.
static func _web_strand(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(1, 1, 22, 2), inks.web_light)
	for strand in [3, 9, 15, 21]:
		PixelCanvas.line(canvas, Vector2i(strand, 2), Vector2i(strand + 1, 29), inks.web)
	for droop in [8, 16, 24, 30]:
		PixelCanvas.line(canvas, Vector2i(2, droop - 2), Vector2i(11, droop), inks.web_light)
		PixelCanvas.line(canvas, Vector2i(11, droop), Vector2i(22, droop - 3), inks.web_light)
	# A bundle caught halfway down.
	PixelCanvas.ellipse(canvas, Vector2i(12, 20), Vector2i(5, 8), inks.web)
	PixelCanvas.ellipse(canvas, Vector2i(11, 19), Vector2i(3, 6), inks.web_light)


## A clutch of egg sacs.
static func _egg_cluster(canvas: Image, inks: Inks, rng: DeterministicRng) -> void:
	var eggs: Array[Vector3i] = [
		Vector3i(9, 16, 8), Vector3i(20, 17, 7), Vector3i(14, 9, 6), Vector3i(26, 12, 5)
	]
	for egg in eggs:
		PixelCanvas.ellipse(canvas, Vector2i(egg.x, egg.y), Vector2i(egg.z, egg.z - 1), inks.web)
		PixelCanvas.ellipse(
			canvas, Vector2i(egg.x - 1, egg.y - 1), Vector2i(egg.z - 3, egg.z - 3), inks.web_light
		)
		PixelCanvas.px(canvas, egg.x + 1, egg.y + 1, inks.poison_dark)
	for i in 6:
		PixelCanvas.px(canvas, rng.next_int(3, 30), rng.next_int(20, 24), inks.web)


## Somebody wrapped and left for later.
static func _cocoon(canvas: Image, inks: Inks) -> void:
	for y in range(2, 32):
		var half: int = 6 - absi(y - 16) / 4
		for x in range(9 - half, 9 + half):
			var colour: Color = inks.web
			if x < 9 - half + 2:
				colour = inks.web_light
			elif x > 9 + half - 2:
				colour = inks.stone_mid
			PixelCanvas.px(canvas, x, y, colour)
	# Wrapping, and the shape of a face pressed against it.
	for wrap in range(4, 31, 4):
		PixelCanvas.line(canvas, Vector2i(3, wrap), Vector2i(14, wrap + 2), inks.web_light)
	PixelCanvas.ellipse(canvas, Vector2i(9, 9), Vector2i(3, 4), inks.bone_shadow)
	PixelCanvas.px(canvas, 8, 8, inks.outline)
	PixelCanvas.px(canvas, 10, 8, inks.outline)
