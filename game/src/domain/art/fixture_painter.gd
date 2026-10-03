class_name FixturePainter
extends RefCounted
## Paints the things a floor is furnished with rather than built from: doors, the
## braziers and sconces that light it, urns, trap plates, the key, the way down and
## the way out.
##
## Painted the same way as [TilePainter] and [PropPainter]: a deterministic
## function of the locked [Palette], drawn with [PixelCanvas] and outlined, so a
## change to how a door looks is a reviewable change to a script.
##
## Fire is painted as its own region, never into the thing that holds it. A brazier
## has a flame only while it burns, and the scene draws the flame only then. An
## unlit brazier that still showed a flame would be a light that is not there, and
## in a game where darkness is the whole point, that is a lie about the one thing
## the player is reading the room for.

const ATLAS_SIZE: Vector2i = Vector2i(512, 512)

## The order the pixels of a cloud are laid in as it thickens, four by four.
const BAYER: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

## Where each fixture sits in the atlas.
const LAYOUT: Dictionary = {
	&"door_shut_h": Rect2i(0, 0, 128, 128),
	&"door_open_h": Rect2i(128, 0, 128, 128),
	&"door_shut_v": Rect2i(256, 0, 128, 128),
	&"door_open_v": Rect2i(384, 0, 128, 128),
	&"portal": Rect2i(0, 128, 112, 144),
	&"stairs": Rect2i(112, 128, 128, 144),
	&"trap_armed": Rect2i(240, 128, 80, 80),
	&"trap_spent": Rect2i(320, 128, 80, 80),
	&"brazier": Rect2i(400, 128, 48, 56),
	&"brazier_flame": Rect2i(448, 128, 32, 40),
	&"urn": Rect2i(0, 272, 40, 52),
	&"urn_spent": Rect2i(40, 272, 40, 52),
	&"sconce": Rect2i(80, 272, 24, 40),
	&"sconce_flame": Rect2i(104, 272, 20, 28),
	&"key": Rect2i(124, 272, 32, 20),
	&"lock": Rect2i(156, 272, 20, 24),
	&"drop": Rect2i(176, 272, 28, 24),
	&"portal_veil": Rect2i(204, 272, 72, 96),
	&"gold": Rect2i(276, 272, 32, 20),
	&"vent_armed": Rect2i(308, 272, 64, 64),
	&"vent_spent": Rect2i(372, 272, 64, 64),
	&"gas_cloud": Rect2i(436, 272, 64, 64),
	&"web_armed": Rect2i(240, 208, 64, 64),
	&"web_torn": Rect2i(304, 208, 64, 64),
	&"caltrops": Rect2i(400, 184, 64, 64),
	&"jet_cold": Rect2i(0, 326, 56, 56),
	&"jet_glowing": Rect2i(56, 326, 56, 56),
	&"jet_roaring": Rect2i(112, 326, 56, 56),
	&"ember": Rect2i(168, 326, 24, 24),
	&"fire_patch": Rect2i(0, 384, 64, 64),
	&"jet_flame": Rect2i(64, 384, 24, 64),
	&"web_knot": Rect2i(88, 384, 12, 12),
	&"ladder_rung": Rect2i(100, 384, 28, 10),
	&"web_anchor": Rect2i(128, 384, 20, 20),
	&"ladder_foot": Rect2i(148, 384, 32, 16),
	&"rift": Rect2i(180, 384, 56, 56),
	&"gloom": Rect2i(236, 384, 64, 64),
	&"sigil_armed": Rect2i(300, 384, 56, 56),
	&"sigil_spent": Rect2i(356, 384, 56, 56),
	&"curse_orb": Rect2i(412, 384, 24, 24),
	&"lance_orb": Rect2i(436, 384, 24, 24),
	&"glyph_armed": Rect2i(0, 448, 56, 56),
	&"glyph_spent": Rect2i(56, 448, 56, 56),
	&"inscription": Rect2i(112, 448, 48, 48),
	&"bolt_0": Rect2i(308, 336, 24, 24),
	&"bolt_1": Rect2i(332, 336, 24, 24),
	&"bolt_2": Rect2i(356, 336, 24, 24),
	&"bolt_3": Rect2i(380, 336, 24, 24),
	&"bolt_4": Rect2i(404, 336, 24, 24),
	&"bolt_5": Rect2i(428, 336, 24, 24),
	&"bolt_6": Rect2i(452, 336, 24, 24),
	&"bolt_7": Rect2i(476, 336, 24, 24),
}

## Where each fixture is drawn, relative to the node that owns it.
##
## Kept beside the art rather than in the scenes, so a fixture that is repainted a
## few pixels taller cannot end up floating above its own collision shape. Doors
## line up with the panel they fill; everything that stands on the floor is placed
## by its foot; plates, keys and locks are centred on what they belong to.
const OFFSETS: Dictionary = {
	&"door_shut_h": Vector2(-64, -64),
	&"door_open_h": Vector2(-64, -64),
	&"door_shut_v": Vector2(-64, -64),
	&"door_open_v": Vector2(-64, -64),
	&"portal": Vector2(-56, -144),
	&"portal_veil": Vector2(-36, -116),
	&"stairs": Vector2(-64, -144),
	&"trap_armed": Vector2(-40, -40),
	&"trap_spent": Vector2(-40, -40),
	&"brazier": Vector2(-24, -56),
	&"brazier_flame": Vector2(-16, -88),
	&"urn": Vector2(-20, -52),
	&"urn_spent": Vector2(-20, -52),
	&"sconce": Vector2(-12, -40),
	&"sconce_flame": Vector2(-10, -64),
	&"key": Vector2(-16, -10),
	&"lock": Vector2(-10, -12),
	&"drop": Vector2(-14, -24),
	&"gold": Vector2(-16, -18),
	&"vent_armed": Vector2(-32, -32),
	&"vent_spent": Vector2(-32, -32),
	&"gas_cloud": Vector2(-32, -32),
	&"web_armed": Vector2(-32, -32),
	&"web_torn": Vector2(-32, -32),
	&"caltrops": Vector2(-32, -32),
	&"jet_cold": Vector2(-28, -28),
	&"jet_glowing": Vector2(-28, -28),
	&"jet_roaring": Vector2(-28, -28),
	&"ember": Vector2(-12, -12),
	&"fire_patch": Vector2(-32, -32),
	&"jet_flame": Vector2(-12, -64),
	&"web_knot": Vector2(-6, -6),
	&"ladder_rung": Vector2(-14, -5),
	&"web_anchor": Vector2(-10, -10),
	&"ladder_foot": Vector2(-16, -8),
	&"rift": Vector2(-28, -28),
	&"gloom": Vector2(-32, -32),
	&"sigil_armed": Vector2(-28, -28),
	&"sigil_spent": Vector2(-28, -28),
	&"curse_orb": Vector2(-12, -12),
	&"lance_orb": Vector2(-12, -12),
	&"glyph_armed": Vector2(-28, -28),
	&"glyph_spent": Vector2(-28, -28),
	&"inscription": Vector2(-24, -24),
	&"bolt_0": Vector2(-12, -12),
	&"bolt_1": Vector2(-12, -12),
	&"bolt_2": Vector2(-12, -12),
	&"bolt_3": Vector2(-12, -12),
	&"bolt_4": Vector2(-12, -12),
	&"bolt_5": Vector2(-12, -12),
	&"bolt_6": Vector2(-12, -12),
	&"bolt_7": Vector2(-12, -12),
}

## The fire each fixture that holds one burns. A fixture with no entry here never
## shows a flame.
const FLAMES: Dictionary = {
	&"brazier": &"brazier_flame",
	&"sconce": &"sconce_flame",
}


## The colours a fixture is painted with, resolved against a palette once.
class Inks:
	extends RefCounted

	var outline: Color
	var stone_deep: Color
	var stone_dark: Color
	var stone_mid: Color
	var stone_light: Color
	var wood_dark: Color
	var wood: Color
	var wood_light: Color
	var iron_dark: Color
	var iron: Color
	var iron_light: Color
	var gold: Color
	var clay_dark: Color
	var clay: Color
	var clay_light: Color
	var ash: Color
	var ember: Color
	var flame: Color
	var flame_core: Color
	var veil_deep: Color
	var veil: Color
	var veil_light: Color
	var bone: Color
	var cloth: Color
	var slime_dark: Color
	var slime: Color
	var slime_light: Color

	func _init(palette: Palette) -> void:
		outline = palette.darkest()
		stone_deep = palette.nearest(Color("#25252f"))
		stone_dark = palette.nearest(Color("#3b3430"))
		stone_mid = palette.nearest(Color("#5b565b"))
		stone_light = palette.nearest(Color("#878586"))
		wood_dark = palette.nearest(Color("#382a20"))
		wood = palette.nearest(Color("#5b4426"))
		wood_light = palette.nearest(Color("#765546"))
		iron_dark = palette.nearest(Color("#333843"))
		iron = palette.nearest(Color("#5b565b"))
		iron_light = palette.nearest(Color("#878586"))
		gold = palette.nearest(Color("#96834d"))
		clay_dark = palette.nearest(Color("#59281c"))
		clay = palette.nearest(Color("#8b5337"))
		clay_light = palette.nearest(Color("#ad522a"))
		ash = palette.nearest(Color("#333843"))
		ember = palette.nearest(Color("#ad522a"))
		flame = palette.nearest(Color("#e1a752"))
		flame_core = palette.nearest(Color("#eed5a0"))
		veil_deep = palette.nearest(Color("#426b98"))
		veil = palette.nearest(Color("#7aa9d3"))
		veil_light = palette.nearest(Color("#e6e6db"))
		bone = palette.nearest(Color("#cfac8f"))
		cloth = palette.nearest(Color("#59281c"))
		slime_dark = palette.nearest(Color("#2f3a12"))
		slime = palette.nearest(Color("#5a7a1e"))
		slime_light = palette.nearest(Color("#9cbf3c"))


## Paints the whole atlas.
static func paint(palette: Palette) -> Image:
	var inks: Inks = Inks.new(palette)
	var atlas: Image = Image.create(ATLAS_SIZE.x, ATLAS_SIZE.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	for kind: StringName in LAYOUT.keys():
		var region: Rect2i = LAYOUT[kind]
		var canvas: Image = Image.create(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
		canvas.fill(Color(0, 0, 0, 0))
		_paint_fixture(canvas, kind, inks)
		# Air has no edge to ink.
		if kind != &"gas_cloud":
			PixelCanvas.outline(canvas, inks.outline)
		atlas.blit_rect(canvas, Rect2i(Vector2i.ZERO, region.size), region.position)
	return atlas


## Region of [param kind] in the atlas, or an empty rectangle for an unknown kind.
static func region_of(kind: StringName) -> Rect2i:
	return LAYOUT.get(kind, Rect2i())


## Where [param kind] is drawn, relative to the node that owns it.
static func offset_of(kind: StringName) -> Vector2:
	return OFFSETS.get(kind, Vector2.ZERO)


## The rectangle [param kind] covers around that node's origin.
static func rect_of(kind: StringName) -> Rect2:
	return Rect2(offset_of(kind), Vector2(region_of(kind).size))


## The fire [param kind] burns, or nothing if it holds none.
static func flame_of(kind: StringName) -> StringName:
	return FLAMES.get(kind, &"")


static func _paint_fixture(canvas: Image, kind: StringName, inks: Inks) -> void:
	if String(kind).begins_with("bolt_"):
		_bolt(canvas, inks, String(kind).trim_prefix("bolt_").to_int())
		return
	match kind:
		&"door_shut_h":
			_door(canvas, inks, true, true)
		&"door_open_h":
			_door(canvas, inks, true, false)
		&"door_shut_v":
			_door(canvas, inks, false, true)
		&"door_open_v":
			_door(canvas, inks, false, false)
		&"lock":
			_lock(canvas, inks)
		&"brazier":
			_brazier(canvas, inks)
		&"brazier_flame":
			_flame(canvas, inks, 16)
		&"jet_flame":
			_flame(canvas, inks, 11)
		&"sconce":
			_sconce(canvas, inks)
		&"sconce_flame":
			_flame(canvas, inks, 10)
		&"urn":
			_urn(canvas, inks, false)
		&"urn_spent":
			_urn(canvas, inks, true)
		&"trap_armed":
			_trap(canvas, inks, true)
		&"trap_spent":
			_trap(canvas, inks, false)
		&"key":
			_key(canvas, inks)
		&"drop":
			_drop(canvas, inks)
		&"vent_armed":
			_vent(canvas, inks, true)
		&"vent_spent":
			_vent(canvas, inks, false)
		&"gas_cloud":
			_gas(canvas, inks)
		&"web_armed":
			_web(canvas, inks, true)
		&"web_torn":
			_web(canvas, inks, false)
		&"caltrops":
			_caltrops(canvas, inks)
		&"jet_cold":
			_jet(canvas, inks, 0)
		&"jet_glowing":
			_jet(canvas, inks, 1)
		&"jet_roaring":
			_jet(canvas, inks, 2)
		&"ember":
			_ember(canvas, inks)
		&"fire_patch":
			_fire_patch(canvas, inks)
		&"web_knot":
			PixelCanvas.ellipse(canvas, Vector2i(6, 6), Vector2i(3, 3), inks.veil_light)
			PixelCanvas.line(canvas, Vector2i(1, 6), Vector2i(11, 6), inks.bone)
		&"ladder_rung":
			PixelCanvas.fill(canvas, Rect2i(1, 3, 26, 4), inks.wood_light)
			PixelCanvas.fill(canvas, Rect2i(1, 0, 3, 10), inks.wood)
			PixelCanvas.fill(canvas, Rect2i(24, 0, 3, 10), inks.wood)
		&"web_anchor":
			_web_anchor(canvas, inks)
		&"rift":
			_rift(canvas, inks)
		&"gloom":
			_gloom(canvas, inks)
		&"sigil_armed":
			_sigil(canvas, inks, true)
		&"sigil_spent":
			_sigil(canvas, inks, false)
		&"lance_orb":
			PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(7, 7), inks.gold)
			PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(4, 4), inks.flame_core)
		&"glyph_armed":
			_glyph(canvas, inks, true)
		&"glyph_spent":
			_glyph(canvas, inks, false)
		&"inscription":
			_inscription(canvas, inks)
		&"curse_orb":
			PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(7, 7), inks.veil_deep)
			PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(4, 4), inks.veil)
			PixelCanvas.px(canvas, 11, 10, inks.veil_light)
		&"ladder_foot":
			PixelCanvas.fill(canvas, Rect2i(1, 2, 30, 4), inks.wood_light)
			PixelCanvas.fill(canvas, Rect2i(1, 9, 30, 4), inks.wood_light)
			PixelCanvas.fill(canvas, Rect2i(2, 0, 4, 16), inks.wood)
			PixelCanvas.fill(canvas, Rect2i(26, 0, 4, 16), inks.wood)
		&"gold":
			_gold(canvas, inks)
		&"portal":
			_portal(canvas, inks)
		&"portal_veil":
			_veil(canvas, inks)
		&"stairs":
			_stairs(canvas, inks)


# --- Doors ----------------------------------------------------------------------


## A door filling its passage: stone jambs at the ends of the opening, and between
## them a leaf of banded wood.
##
## Open, the leaf is folded back against the jambs and the middle of the passage is
## left clear, so the floor tiles laid through the doorway show through it.
static func _door(canvas: Image, inks: Inks, horizontal: bool, shut: bool) -> void:
	var size: int = canvas.get_width()
	# Jambs: the stone either side of the opening, across the whole depth.
	for jamb in [0, size - 16]:
		var rect: Rect2i = Rect2i(jamb, 0, 16, size) if horizontal else Rect2i(0, jamb, size, 16)
		PixelCanvas.box(canvas, rect, inks.stone_light, inks.stone_mid, inks.stone_dark)

	var leaf: int = 48 if shut else 16
	for side in 2:
		# Shut, the two leaves meet in the middle; open, they sit against the jambs.
		var near: int = 16 + side * (size - 32 - leaf)
		var rect: Rect2i = (
			Rect2i(near, 12, leaf, size - 24) if horizontal else Rect2i(12, near, size - 24, leaf)
		)
		PixelCanvas.box(canvas, rect, inks.wood_light, inks.wood, inks.wood_dark)
		# Iron bands across the boards, and the ring to pull it by.
		for band in [0.25, 0.75]:
			var along: int = int(float(rect.size.y if horizontal else rect.size.x) * band)
			var strap: Rect2i = (
				Rect2i(rect.position.x, rect.position.y + along, rect.size.x, 6)
				if horizontal
				else Rect2i(rect.position.x + along, rect.position.y, 6, rect.size.y)
			)
			PixelCanvas.fill(canvas, strap, inks.iron)
			PixelCanvas.fill(
				canvas,
				(
					Rect2i(strap.position, Vector2i(strap.size.x, 2))
					if horizontal
					else Rect2i(strap.position, Vector2i(2, strap.size.y))
				),
				inks.iron_light
			)
		if not shut:
			continue
		var middle: Vector2i = rect.get_center()
		var ring: Vector2i = (
			Vector2i(middle.x + (12 if side == 0 else -12), middle.y)
			if horizontal
			else Vector2i(middle.x, middle.y + (12 if side == 0 else -12))
		)
		PixelCanvas.ellipse(canvas, ring, Vector2i(6, 6), inks.iron_light)
		PixelCanvas.ellipse(canvas, ring, Vector2i(2, 2), inks.wood_dark)


## An iron lock plate, hung on a shut door that wants a key.
static func _lock(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(canvas, Rect2i(0, 2, 20, 20), inks.iron_light, inks.iron, inks.iron_dark)
	PixelCanvas.ellipse(canvas, Vector2i(10, 10), Vector2i(4, 4), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(8, 10, 4, 8), inks.outline)
	PixelCanvas.px(canvas, 8, 6, inks.gold)


# --- Fire -----------------------------------------------------------------------


## An iron bowl on three legs, with cold ash in it. The fire is painted separately
## and drawn only while the brazier burns.
static func _brazier(canvas: Image, inks: Inks) -> void:
	# Legs.
	for leg in [6, 22, 38]:
		PixelCanvas.fill(canvas, Rect2i(leg, 36, 4, 16), inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 50, 36, 4), inks.iron_dark)
	# Bowl, wider at the rim.
	for y in range(12, 38):
		var half: int = 22 - (y - 12) / 2
		for x in range(24 - half, 24 + half):
			var colour: Color = inks.iron
			if x < 24 - half + 4:
				colour = inks.iron_light
			elif x > 24 + half - 6:
				colour = inks.iron_dark
			PixelCanvas.px(canvas, x, y, colour)
	PixelCanvas.fill(canvas, Rect2i(2, 10, 44, 4), inks.iron_light)
	# Ash and a few embers that have not gone out.
	PixelCanvas.fill(canvas, Rect2i(8, 14, 32, 6), inks.ash)
	for ember in [12, 24, 34]:
		PixelCanvas.px(canvas, ember, 16, inks.ember)


## A flame, [param half] pixels to each side of its stem: a broad base drawn in and
## up to a point, with a pale core.
static func _flame(canvas: Image, inks: Inks, half: int) -> void:
	var height: int = canvas.get_height() - 4
	var centre: int = canvas.get_width() / 2
	for step in height:
		var y: int = canvas.get_height() - 4 - step
		var taper: float = float(step) / float(height)
		# Full at the base, bulging where it burns hardest, drawn to a point at the
		# tip, and leaning as it goes: a cone reads as a party hat.
		var width: int = maxi(2, int(round(float(half) * pow(sin((1.0 - taper) * PI * 0.8), 0.6))))
		var lean: int = int(taper * 2.0)
		for x in range(centre - width + lean, centre + width + lean):
			PixelCanvas.px(canvas, x, y, inks.flame)
		var core: int = maxi(0, width - 4)
		for x in range(centre - core + lean, centre + core + lean):
			PixelCanvas.px(canvas, x, y, inks.flame_core)
	# The base sits in whatever is burning, so it is darker and wider than the tip.
	PixelCanvas.fill(
		canvas, Rect2i(centre - half, canvas.get_height() - 4, half * 4, 2), inks.ember
	)


## A bracket on a wall with a cup on the end of it.
static func _sconce(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(8, 16, 8, 22), inks.iron)
	PixelCanvas.fill(canvas, Rect2i(8, 16, 2, 22), inks.iron_light)
	PixelCanvas.fill(canvas, Rect2i(4, 34, 16, 4), inks.iron_dark)
	PixelCanvas.box(canvas, Rect2i(2, 4, 20, 14), inks.iron_light, inks.iron, inks.iron_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 6, 12, 4), inks.ash)


# --- What a floor holds ----------------------------------------------------------


## A clay urn. Searched, it is cracked open and the dark inside shows.
static func _urn(canvas: Image, inks: Inks, spent: bool) -> void:
	for y in range(8, 50):
		# Narrow at the neck, widest at the shoulder, drawn back in at the foot.
		var half: int = 10 if y < 14 else mini(18, 10 + (y - 12))
		if y > 34:
			half = maxi(10, 18 - (y - 34))
		for x in range(20 - half, 20 + half):
			var colour: Color = inks.clay
			if x < 20 - half + 4:
				colour = inks.clay_light
			elif x > 20 + half - 6:
				colour = inks.clay_dark
			PixelCanvas.px(canvas, x, y, colour)
	# Rim.
	PixelCanvas.fill(canvas, Rect2i(8, 6, 24, 4), inks.clay_light)
	PixelCanvas.fill(canvas, Rect2i(10, 10, 20, 2), inks.outline)

	if not spent:
		# A band of slip around the shoulder, so a whole urn reads as painted ware.
		PixelCanvas.fill(canvas, Rect2i(4, 24, 32, 2), inks.bone)
		return

	# Cracked: a piece missing from the shoulder and the dark inside showing.
	PixelCanvas.fill(canvas, Rect2i(22, 16, 14, 14), inks.outline)
	PixelCanvas.line(canvas, Vector2i(20, 30), Vector2i(12, 46), inks.outline)
	PixelCanvas.line(canvas, Vector2i(22, 30), Vector2i(28, 42), inks.clay_dark)
	PixelCanvas.fill(canvas, Rect2i(6, 44, 10, 4), inks.clay_dark)


## A pressure plate. Armed, its teeth stand in the slots around it; sprung, they
## have snapped shut and the plate is sunk.
static func _trap(canvas: Image, inks: Inks, armed: bool) -> void:
	PixelCanvas.box(canvas, Rect2i(2, 2, 76, 76), inks.stone_light, inks.stone_mid, inks.stone_dark)
	PixelCanvas.box(
		canvas,
		Rect2i(12, 12, 56, 56),
		inks.iron_light if armed else inks.iron_dark,
		inks.iron if armed else inks.iron_dark,
		inks.iron_dark
	)
	# The seam the teeth come through.
	PixelCanvas.fill(canvas, Rect2i(12, 38, 56, 4), inks.outline)

	for tooth in [16, 28, 40, 52, 64]:
		if armed:
			PixelCanvas.fill(canvas, Rect2i(tooth, 16, 4, 20), inks.iron_light)
			PixelCanvas.fill(canvas, Rect2i(tooth, 44, 4, 20), inks.iron_light)
			PixelCanvas.px(canvas, tooth, 16, inks.outline)
		else:
			PixelCanvas.fill(canvas, Rect2i(tooth - 2, 34, 8, 4), inks.iron_dark)
			PixelCanvas.fill(canvas, Rect2i(tooth - 2, 42, 8, 4), inks.iron_dark)
	if not armed:
		# Old blood on a plate that has already taken somebody.
		PixelCanvas.fill(canvas, Rect2i(24, 48, 18, 6), inks.clay_dark)
		PixelCanvas.px(canvas, 44, 54, inks.clay_dark)


## A heavy iron key: a ringed bow, a shaft and two wards.
static func _key(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(8, 10), Vector2i(6, 6), inks.gold)
	PixelCanvas.ellipse(canvas, Vector2i(8, 10), Vector2i(2, 2), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(14, 8, 16, 4), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(24, 12, 4, 6), inks.gold)
	PixelCanvas.fill(canvas, Rect2i(18, 12, 4, 4), inks.gold)
	PixelCanvas.px(canvas, 14, 8, inks.iron_light)


## A tied cloth bundle. Painted pale, because what it dropped tints it.
static func _drop(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(14, 14), Vector2i(12, 8), inks.bone)
	PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(8, 4), inks.veil_light)
	PixelCanvas.fill(canvas, Rect2i(10, 2, 8, 6), inks.bone)
	PixelCanvas.fill(canvas, Rect2i(8, 6, 12, 4), inks.cloth)
	PixelCanvas.px(canvas, 12, 4, inks.veil_light)


## A heap of coins tipped out on the floor, a few spilled off it, catching the light.
static func _gold(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(16, 13), Vector2i(12, 5), inks.gold)
	PixelCanvas.ellipse(canvas, Vector2i(15, 11), Vector2i(9, 4), inks.flame)
	PixelCanvas.ellipse(canvas, Vector2i(14, 8), Vector2i(5, 3), inks.flame)
	# Coins spilled off the heap: a lit face over a shaded edge.
	for spot in [Vector2i(3, 15), Vector2i(25, 14), Vector2i(22, 5)]:
		PixelCanvas.fill(canvas, Rect2i(spot, Vector2i(4, 2)), inks.flame)
		PixelCanvas.fill(canvas, Rect2i(spot + Vector2i(0, 2), Vector2i(4, 1)), inks.gold)
	for glint in [Vector2i(10, 9), Vector2i(17, 7), Vector2i(20, 11), Vector2i(13, 12)]:
		PixelCanvas.px(canvas, glint.x, glint.y, inks.flame_core)


# --- The way out, and the way down -----------------------------------------------


## A carved arch. Its veil is painted separately and drawn only while the gate is
## open, the same rule the braziers keep.
static func _portal(canvas: Image, inks: Inks) -> void:
	# Jambs and the step they stand on.
	PixelCanvas.box(
		canvas, Rect2i(2, 16, 24, 124), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.box(
		canvas, Rect2i(86, 16, 24, 124), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.box(
		canvas, Rect2i(2, 128, 108, 14), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	# Lintel, curved into the arch.
	PixelCanvas.box(
		canvas, Rect2i(2, 2, 108, 20), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	for step in 12:
		PixelCanvas.fill(canvas, Rect2i(26 + step, 22 + step, 6, 2), inks.stone_mid)
		PixelCanvas.fill(canvas, Rect2i(80 - step, 22 + step, 6, 2), inks.stone_mid)
	# Runes cut into the lintel, the same blue the veil burns.
	for rune in [24, 40, 56, 72, 88]:
		PixelCanvas.fill(canvas, Rect2i(rune, 8, 4, 8), inks.veil_deep)
		PixelCanvas.px(canvas, rune, 8, inks.veil)
	# The dark under the arch, so an unopened gate is a hole rather than a hole in
	# the world.
	PixelCanvas.fill(canvas, Rect2i(28, 28, 56, 100), inks.stone_deep)
	PixelCanvas.fill(canvas, Rect2i(28, 120, 56, 8), inks.outline)


## The light standing in the arch when the gate is open.
static func _veil(canvas: Image, inks: Inks) -> void:
	for y in canvas.get_height():
		for x in canvas.get_width():
			# Streaks running down the veil rather than a weave, so it reads as
			# something falling through the arch.
			var streak: int = (x + (y / 12) % 2 * 4) % 12
			var colour: Color = inks.veil_deep
			if streak == 0:
				colour = inks.veil
			elif streak == 6 and (y / 6) % 2 == 0:
				colour = inks.veil_light
			PixelCanvas.px(canvas, x, y, colour)
	# Brightest in the middle, where it is deepest.
	PixelCanvas.ellipse(canvas, Vector2i(36, 52), Vector2i(14, 24), inks.veil)
	PixelCanvas.ellipse(canvas, Vector2i(36, 52), Vector2i(6, 14), inks.veil_light)


## Steps going down into the dark, in a stone mouth.
static func _stairs(canvas: Image, inks: Inks) -> void:
	PixelCanvas.box(
		canvas, Rect2i(2, 2, 124, 140), inks.stone_light, inks.stone_mid, inks.stone_dark
	)
	PixelCanvas.fill(canvas, Rect2i(12, 12, 104, 124), inks.outline)
	# Five treads, each one narrower and darker than the one above it.
	var treads: Array[Color] = [
		inks.stone_light, inks.stone_light, inks.stone_mid, inks.stone_dark, inks.stone_deep
	]
	for step in treads.size():
		var inset: int = 16 + step * 8
		var top: int = 16 + step * 22
		PixelCanvas.fill(canvas, Rect2i(inset, top, 128 - inset * 4, 18), treads[step])
		PixelCanvas.fill(canvas, Rect2i(inset, top + 16, 128 - inset * 4, 2), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(52, 126, 24, 10), inks.outline)


## Caltrops scattered across the floor of a fortress passage: four-pointed iron, one point
## always up, catching the torchlight. Never spent: they are as dangerous the tenth time.
static func _caltrops(canvas: Image, inks: Inks) -> void:
	for spot in [
		Vector2i(14, 16),
		Vector2i(34, 12),
		Vector2i(50, 22),
		Vector2i(22, 34),
		Vector2i(42, 38),
		Vector2i(12, 50),
		Vector2i(32, 52),
		Vector2i(52, 48)
	]:
		PixelCanvas.line(canvas, spot + Vector2i(-4, -3), spot + Vector2i(4, 3), inks.iron)
		PixelCanvas.line(canvas, spot + Vector2i(-4, 3), spot + Vector2i(4, -3), inks.iron)
		PixelCanvas.fill(canvas, Rect2i(spot.x, spot.y - 4, 1, 4), inks.iron_light)


## A flame jet in the floor of the crypt: a round iron mouth in a ring of scorched stone.
## [param heat] is nought cold and dark, one glowing as it gathers, two roaring.
static func _jet(canvas: Image, inks: Inks, heat: int) -> void:
	var centre: Vector2i = Vector2i(28, 28)
	PixelCanvas.ellipse(canvas, centre, Vector2i(26, 26), inks.stone_mid)
	PixelCanvas.ellipse(canvas, centre, Vector2i(21, 21), inks.ash)
	PixelCanvas.ellipse(canvas, centre, Vector2i(14, 14), inks.iron_dark)
	var mouth: Color = [inks.stone_deep, inks.ember, inks.flame][heat]
	PixelCanvas.ellipse(canvas, centre, Vector2i(9, 9), mouth)
	for spoke in 6:
		var turn: float = TAU * float(spoke) / 6.0
		var tip: Vector2i = centre + Vector2i(Vector2(cos(turn), sin(turn)) * 13.0)
		PixelCanvas.line(canvas, centre, tip, inks.iron)
	if heat == 2:
		PixelCanvas.ellipse(canvas, centre, Vector2i(5, 5), inks.flame_core)
		for spot in [Vector2i(14, 12), Vector2i(42, 18), Vector2i(38, 44), Vector2i(12, 40)]:
			PixelCanvas.ellipse(canvas, spot, Vector2i(2, 2), inks.flame)


## A rift: a tear in the floor of the Void, a swirl of cold light round a black heart.
static func _rift(canvas: Image, inks: Inks) -> void:
	var centre: Vector2i = Vector2i(28, 28)
	PixelCanvas.ellipse(canvas, centre, Vector2i(25, 20), inks.veil_deep)
	for arm in 5:
		for step in 14:
			var turn: float = TAU * float(arm) / 5.0 + float(step) * 0.32
			var reach: float = 4.0 + float(step) * 1.5
			var at: Vector2i = (
				centre + Vector2i(Vector2(cos(turn) * reach, sin(turn) * reach * 0.8))
			)
			PixelCanvas.px(canvas, at.x, at.y, inks.veil if step % 3 else inks.veil_light)
	PixelCanvas.ellipse(canvas, centre, Vector2i(5, 4), inks.outline)


## The Void's gloom lying on the floor: a slick of black, stippled at its ragged edge.
static func _gloom(canvas: Image, inks: Inks) -> void:
	for y in canvas.get_height():
		for x in canvas.get_width():
			var off: Vector2 = Vector2(x - 32, y - 32) / 32.0
			var thick: float = (
				1.0 - off.length() + sin(float(x) * 0.3) * cos(float(y) * 0.27) * 0.15
			)
			var threshold: float = (float(BAYER[(y % 4) * 4 + x % 4]) + 0.5) / 16.0
			if thick * 1.6 < threshold:
				continue
			canvas.set_pixel(x, y, inks.outline if thick > 0.35 else inks.stone_deep)


## A ward of the Ancient City cut into its floor: a square in a circle, with an eye in it.
## Waiting, its lines are gilt; spent, they are burnt black.
static func _glyph(canvas: Image, inks: Inks, armed: bool) -> void:
	var centre: Vector2i = Vector2i(28, 28)
	var cut: Color = inks.gold if armed else inks.outline
	PixelCanvas.ellipse(canvas, centre, Vector2i(25, 25), inks.stone_mid)
	PixelCanvas.ellipse(canvas, centre, Vector2i(23, 23), cut)
	PixelCanvas.ellipse(canvas, centre, Vector2i(21, 21), inks.stone_mid)
	for corner in [Vector2i(-14, -14), Vector2i(14, -14), Vector2i(14, 14), Vector2i(-14, 14)]:
		var next: Vector2i = Vector2i(-corner.y, corner.x)
		PixelCanvas.line(canvas, centre + corner, centre + next, cut)
	PixelCanvas.ellipse(canvas, centre, Vector2i(7, 4), cut)
	PixelCanvas.ellipse(canvas, centre, Vector2i(2, 2), inks.outline)


## An inscription of the Ancient City: a worn floor tablet, lines of gilt script across it.
static func _inscription(canvas: Image, inks: Inks) -> void:
	PixelCanvas.fill(canvas, Rect2i(4, 6, 40, 36), inks.outline)
	PixelCanvas.fill(canvas, Rect2i(6, 8, 36, 32), inks.stone_mid)
	PixelCanvas.fill(canvas, Rect2i(6, 8, 36, 2), inks.stone_dark)
	for row in 5:
		var y: int = 13 + row * 5
		var x: int = 10
		while x < 38:
			var long: int = 2 + (x * 7 + row * 3) % 4
			PixelCanvas.fill(canvas, Rect2i(x, y, mini(long, 38 - x), 2), inks.gold)
			x += long + 2


## A curse sigil cut into the floor: a ring of runes round a star. Waiting, its runes are
## picked out in violet; spent, the stone is cracked across them and they are dull.
static func _sigil(canvas: Image, inks: Inks, armed: bool) -> void:
	var centre: Vector2i = Vector2i(28, 28)
	var cut: Color = inks.veil if armed else inks.stone_dark
	PixelCanvas.ellipse(canvas, centre, Vector2i(25, 25), inks.stone_mid)
	PixelCanvas.ellipse(canvas, centre, Vector2i(22, 22), inks.stone_dark)
	PixelCanvas.ellipse(canvas, centre, Vector2i(20, 20), inks.stone_mid)
	for point in 5:
		var a: float = TAU * float(point) / 5.0 - PI * 0.5
		var b: float = TAU * float(point + 2) / 5.0 - PI * 0.5
		PixelCanvas.line(
			canvas,
			centre + Vector2i(Vector2(cos(a), sin(a)) * 17.0),
			centre + Vector2i(Vector2(cos(b), sin(b)) * 17.0),
			cut
		)
	for rune in 10:
		var r: float = TAU * float(rune) / 10.0
		var at: Vector2i = centre + Vector2i(Vector2(cos(r), sin(r)) * 21.0)
		PixelCanvas.fill(canvas, Rect2i(at - Vector2i(1, 1), Vector2i(2, 3)), cut)
	if not armed:
		PixelCanvas.line(canvas, Vector2i(6, 14), Vector2i(48, 44), inks.outline)


## Where a web line is made fast: a knot of thread wound round a stub of rock.
static func _web_anchor(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(10, 10), Vector2i(7, 6), inks.stone_mid)
	for turn in 6:
		var a: float = TAU * float(turn) / 6.0
		PixelCanvas.line(
			canvas,
			Vector2i(10, 10),
			Vector2i(10, 10) + Vector2i(Vector2(cos(a), sin(a)) * 9.0),
			inks.veil_light
		)
	PixelCanvas.ellipse(canvas, Vector2i(10, 10), Vector2i(3, 3), inks.veil_light)


## Fire left burning on the floor: tongues of flame over scorched stone and coals.
static func _fire_patch(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(32, 32), Vector2i(28, 24), inks.ash)
	for spot in [
		Vector2i(18, 26),
		Vector2i(32, 18),
		Vector2i(46, 28),
		Vector2i(26, 40),
		Vector2i(40, 42),
		Vector2i(32, 32)
	]:
		PixelCanvas.ellipse(canvas, spot, Vector2i(6, 5), inks.ember)
		PixelCanvas.ellipse(canvas, spot + Vector2i(0, -1), Vector2i(4, 3), inks.flame)
		PixelCanvas.px(canvas, spot.x, spot.y - 2, inks.flame_core)


## An ember spat across a room: a knot of fire.
static func _ember(canvas: Image, inks: Inks) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(7, 7), inks.ember)
	PixelCanvas.ellipse(canvas, Vector2i(12, 12), Vector2i(5, 5), inks.flame)
	PixelCanvas.ellipse(canvas, Vector2i(11, 11), Vector2i(2, 2), inks.flame_core)


## A crossbow bolt in flight along heading [param heading] of eight: a dark shaft, an iron
## head and pale fletching behind.
static func _bolt(canvas: Image, inks: Inks, heading: int) -> void:
	var along: Vector2 = Vector2.RIGHT.rotated(TAU * float(heading) / 8.0)
	var centre: Vector2 = Vector2(12.0, 12.0)
	var tail: Vector2i = Vector2i((centre - along * 9.0).round())
	var head: Vector2i = Vector2i((centre + along * 9.0).round())
	PixelCanvas.line(canvas, tail, head, inks.wood)
	PixelCanvas.line(canvas, Vector2i((centre + along * 6.0).round()), head, inks.iron_light)
	PixelCanvas.line(canvas, tail, Vector2i((centre - along * 5.0).round()), inks.veil_light)


## A web across the floor of the abyss: spokes from a knot in the middle and rings of
## sticky thread between them, pale enough to catch a torch. Torn, a few broken spokes are
## left trailing and the rings are gone, so it reads by its shape as a sprung plate does.
static func _web(canvas: Image, inks: Inks, whole: bool) -> void:
	var centre: Vector2i = Vector2i(32, 32)
	for spoke in 8:
		var turn: float = TAU * float(spoke) / 8.0 + 0.2
		var reach: float = 29.0 if whole else (12.0 + float(spoke * 7 % 11))
		if not whole and spoke % 3 == 1:
			continue
		var tip: Vector2i = centre + Vector2i(Vector2(cos(turn), sin(turn)) * reach)
		PixelCanvas.line(canvas, centre, tip, inks.veil_light)
	if not whole:
		PixelCanvas.ellipse(canvas, centre, Vector2i(2, 2), inks.bone)
		return
	for ring in [9.0, 17.0, 25.0]:
		for spoke in 8:
			var a: float = TAU * float(spoke) / 8.0 + 0.2
			var b: float = TAU * float(spoke + 1) / 8.0 + 0.2
			var from: Vector2i = centre + Vector2i(Vector2(cos(a), sin(a)) * ring)
			var to: Vector2i = centre + Vector2i(Vector2(cos(b), sin(b)) * ring)
			PixelCanvas.line(canvas, from, to, inks.bone if ring > 20.0 else inks.veil_light)
	PixelCanvas.ellipse(canvas, centre, Vector2i(3, 3), inks.veil_light)


## A vent in the floor of the warrens: a round iron grate in a stone ring, slime bubbling
## up through it while it is ready to breathe out, dry and dark while it fills again.
static func _vent(canvas: Image, inks: Inks, armed: bool) -> void:
	PixelCanvas.ellipse(canvas, Vector2i(32, 32), Vector2i(30, 30), inks.stone_mid)
	PixelCanvas.ellipse(canvas, Vector2i(32, 32), Vector2i(26, 26), inks.stone_dark)
	PixelCanvas.ellipse(
		canvas, Vector2i(32, 32), Vector2i(22, 22), inks.slime if armed else inks.stone_deep
	)
	for bar in [16, 24, 32, 40, 48]:
		PixelCanvas.fill(
			canvas, Rect2i(bar - 1, 12, 3, 40), inks.iron_light if armed else inks.iron_dark
		)
	PixelCanvas.fill(canvas, Rect2i(12, 31, 40, 3), inks.iron if armed else inks.iron_dark)
	if armed:
		# Bubbles of the stuff working its way up between the bars.
		for spot in [Vector2i(20, 22), Vector2i(36, 40), Vector2i(44, 26), Vector2i(28, 46)]:
			PixelCanvas.ellipse(canvas, spot, Vector2i(2, 2), inks.slime_light)


## A cloud of the warrens' foul air, thinning at its edges: drawn over the floor where it
## hangs, so its reach is seen before it is breathed.
static func _gas(canvas: Image, inks: Inks) -> void:
	for y in canvas.get_height():
		for x in canvas.get_width():
			var off: Vector2 = Vector2(x - 32, y - 32) / 32.0
			var reach: float = off.length()
			if reach > 1.0:
				continue
			# Lumps of thicker air in the cloud, so it reads as a cloud and not a disc.
			var lump: float = sin(float(x) * 0.45) * cos(float(y) * 0.38) * 0.18
			var thick: float = clampf(1.0 - reach + lump, 0.0, 1.0)
			# Stippled rather than see-through, as everything in the atlas is solid or clear:
			# thinner towards the edge, where fewer of the pixels are laid.
			var threshold: float = (float(BAYER[(y % 4) * 4 + x % 4]) + 0.5) / 16.0
			if thick * 1.15 < threshold:
				continue
			canvas.set_pixel(x, y, inks.slime_light if thick > 0.62 else inks.slime)
