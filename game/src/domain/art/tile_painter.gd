class_name TilePainter
extends RefCounted
## Paints the catacomb tileset: floor slabs, wall faces, wall caps and edge lines.
##
## Painted by code rather than drawn by hand, so the tileset is a deterministic
## function of a seed and the locked [Palette]. Changing how a wall looks is a
## reviewable change to this file, not an unreviewable change to a binary, and a
## palette update repaints every tile onto the new colours.
##
## Every colour is asked for by intent, a named ink, and snapped to the nearest
## palette entry. Nothing painted here can be off palette, whatever the palette
## turns out to contain.
##
## The look follows `art_reference/`: pale square slabs with shaded lower edges and
## dark mortar, walls seen in three quarter view as a lip of dressed cap stones over a
## coursed brick face, and chunky blue grey blocks on top of every wall run. Tiles
## are painted fully lit. Darkness is the lighting system's job, never the tile's,
## so the same slab reads warm under a torch and cold under dark vision.
##
## A wall that faces open floor is two tiles tall on screen: [constant FACE_UPPER]
## carries the cap lip and the first course, [constant FACE_LOWER] the rest of the
## face down to the floor. Both sit inside the wall's own rectangle, which is what
## keeps the painted wall and the wall that blocks sight the same shape.

const TILE: int = 32

## Atlas layout, the contract between this painter and whatever lays the tiles.
const COLUMNS: int = 16
const ROWS: int = 4
const FLOOR_ROW: int = 0
const FLOOR_VARIANTS: int = 8
const WALL_ROW: int = 1
const WALL_VARIANTS: int = 4
const FACE_LOWER: int = 0
const FACE_UPPER: int = 4
const CAP: int = 8
const EDGE_ROW: int = 2

## Pits, floor decals and bridges share the last row. A pit is not floor: it has a
## lip where the floor above falls away into it, and blackness below. Decals are
## transparent and laid over floor tiles. Planks are floor over a chasm.
const PIT_ROW: int = 3
const PIT_LIP: int = 0
const PIT: int = 1
const DECAL: int = 2
const BLOOD_VARIANTS: int = 3
const GRIME_VARIANTS: int = 2
const SLIME: int = 7
const SLIME_VARIANTS: int = 2

## Bridge planks, laid across the way a body walks, with a rope rail down each
## outer edge. Three tiles of each direction: the middle of the bridge and its two
## edges, so a bridge is railed along the chasm and open at the ends.
const PLANK_EAST_WEST: int = 9
const PLANK_NORTH_SOUTH: int = 12
const PLANK_PLAIN: int = 0

## The rail on the north edge of an east-west bridge, or the west edge of a
## north-south one.
const PLANK_RAIL_LOW: int = 1

## The rail on the opposite edge: south, or east.
const PLANK_RAIL_HIGH: int = 2

## How often a plank's seam repeats, in pixels. Divides the tile, so a run of
## planks has no seam wider or narrower than the rest.
const PLANK_PITCH: int = 8

## Edge mask bits: which neighbouring tiles are open ground rather than wall.
const OPEN_NORTH: int = 1
const OPEN_EAST: int = 2
const OPEN_SOUTH: int = 4
const OPEN_WEST: int = 8

## Height of a brick course on a wall face, mortar included.
const COURSE: int = 10

## How long a brick is. Two to a tile, with the courses above and below offset by
## half of one, so a run of face reads as bonded masonry rather than as a grid.
const BRICK: int = 16


## The colours a painter reaches for, resolved against a palette once.
class Inks:
	extends RefCounted

	var void_black: Color
	var gap: Color
	var stone_deep: Color
	var stone_dark: Color
	var stone_cold: Color
	var stone_warm_dark: Color
	var stone_mid: Color
	var stone_light: Color
	var grime: Color
	var blood_dark: Color
	var blood: Color
	var moss: Color
	var poison_dark: Color
	var poison: Color
	var poison_light: Color
	var wood_dark: Color
	var wood: Color
	var wood_light: Color
	var rope: Color

	func _init(palette: Palette) -> void:
		void_black = palette.nearest(Color("#070708"))
		gap = palette.nearest(Color("#13171f"))
		stone_deep = palette.nearest(Color("#25252f"))
		stone_dark = palette.nearest(Color("#333843"))
		stone_cold = palette.nearest(Color("#38485d"))
		stone_warm_dark = palette.nearest(Color("#3b3430"))
		stone_mid = palette.nearest(Color("#5b565b"))
		stone_light = palette.nearest(Color("#878586"))
		grime = palette.nearest(Color("#382a20"))
		blood_dark = palette.nearest(Color("#29090b"))
		blood = palette.nearest(Color("#59281c"))
		moss = palette.nearest(Color("#383010"))
		poison_dark = palette.nearest(Color("#2f4c09"))
		poison = palette.nearest(Color("#618c08"))
		poison_light = palette.nearest(Color("#8bb00d"))
		wood_dark = palette.nearest(Color("#382a20"))
		wood = palette.nearest(Color("#5b4426"))
		wood_light = palette.nearest(Color("#765546"))
		rope = palette.nearest(Color("#8f6e4f"))


## Paints the whole atlas.
static func paint(palette: Palette, seed_value: int) -> Image:
	var inks: Inks = Inks.new(palette)
	var rng: DeterministicRng = DeterministicRng.new(seed_value)
	var atlas: Image = Image.create(COLUMNS * TILE, ROWS * TILE, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	for variant in FLOOR_VARIANTS:
		var floor_rng: DeterministicRng = rng.derive("floor%d" % variant)
		_paint_floor(atlas, _cell(variant, FLOOR_ROW), variant, inks, floor_rng)
	for variant in WALL_VARIANTS:
		var origin: Vector2i = _cell(FACE_LOWER + variant, WALL_ROW)
		_paint_face_lower(atlas, origin, inks, rng.derive("lower%d" % variant))
		origin = _cell(FACE_UPPER + variant, WALL_ROW)
		_paint_face_upper(atlas, origin, inks, rng.derive("upper%d" % variant))
		_paint_cap(atlas, _cell(CAP + variant, WALL_ROW), inks, rng.derive("cap%d" % variant))
	for mask in 16:
		_paint_edges(atlas, _cell(mask, EDGE_ROW), mask, inks)
	_paint_pit_lip(atlas, _cell(PIT_LIP, PIT_ROW), inks)
	_paint_pit(atlas, _cell(PIT, PIT_ROW), inks, rng.derive("pit"))
	for variant in BLOOD_VARIANTS:
		var blood_rng: DeterministicRng = rng.derive("blood%d" % variant)
		_paint_blood(atlas, _cell(DECAL + variant, PIT_ROW), inks, blood_rng)
	for variant in GRIME_VARIANTS:
		var grime_rng: DeterministicRng = rng.derive("grime%d" % variant)
		_paint_grime(atlas, _cell(DECAL + BLOOD_VARIANTS + variant, PIT_ROW), inks, grime_rng)
	for variant in SLIME_VARIANTS:
		var slime_rng: DeterministicRng = rng.derive("slime%d" % variant)
		_paint_slime(atlas, _cell(SLIME + variant, PIT_ROW), inks, slime_rng)
	for rail in 3:
		_paint_planks(atlas, _cell(PLANK_EAST_WEST + rail, PIT_ROW), inks, true, rail)
		_paint_planks(atlas, _cell(PLANK_NORTH_SOUTH + rail, PIT_ROW), inks, false, rail)
	return atlas


static func floor_coords(variant: int) -> Vector2i:
	return Vector2i(absi(variant) % FLOOR_VARIANTS, FLOOR_ROW)


static func face_lower_coords(variant: int) -> Vector2i:
	return Vector2i(FACE_LOWER + absi(variant) % WALL_VARIANTS, WALL_ROW)


static func face_upper_coords(variant: int) -> Vector2i:
	return Vector2i(FACE_UPPER + absi(variant) % WALL_VARIANTS, WALL_ROW)


static func cap_coords(variant: int) -> Vector2i:
	return Vector2i(CAP + absi(variant) % WALL_VARIANTS, WALL_ROW)


static func edge_coords(mask: int) -> Vector2i:
	return Vector2i(mask & 15, EDGE_ROW)


static func pit_lip_coords() -> Vector2i:
	return Vector2i(PIT_LIP, PIT_ROW)


static func pit_coords() -> Vector2i:
	return Vector2i(PIT, PIT_ROW)


static func blood_coords(variant: int) -> Vector2i:
	return Vector2i(DECAL + absi(variant) % BLOOD_VARIANTS, PIT_ROW)


static func grime_coords(variant: int) -> Vector2i:
	return Vector2i(DECAL + BLOOD_VARIANTS + absi(variant) % GRIME_VARIANTS, PIT_ROW)


static func slime_coords(variant: int) -> Vector2i:
	return Vector2i(SLIME + absi(variant) % SLIME_VARIANTS, PIT_ROW)


## A plank tile for a bridge running east to west, or north to south, with
## [param rail] one of [constant PLANK_PLAIN], [constant PLANK_RAIL_LOW] or
## [constant PLANK_RAIL_HIGH].
static func plank_coords(east_west: bool, rail: int) -> Vector2i:
	var base: int = PLANK_EAST_WEST if east_west else PLANK_NORTH_SOUTH
	return Vector2i(base + clampi(rail, PLANK_PLAIN, PLANK_RAIL_HIGH), PIT_ROW)


static func _cell(column: int, row: int) -> Vector2i:
	return Vector2i(column * TILE, row * TILE)


# --- Floor --------------------------------------------------------------------


## A square slab with mortar on its right and bottom edges, so slabs laid side by
## side share one mortar line rather than doubling it.
##
## The surface is pale stone with soft blotches of wear, thresholded from value
## noise so they come out as clusters. Pale because a torch multiplies it: the
## references' lit floor averages (146, 105, 63), which the torch colour reaches
## from this grey and falls well short of from anything darker.
static func _paint_floor(
	atlas: Image, origin: Vector2i, variant: int, inks: Inks, rng: DeterministicRng
) -> void:
	var noise: PackedFloat32Array = _value_noise(rng, 5)
	var face: Color = inks.stone_light
	var worn: Color = inks.stone_mid
	var wear: float = 0.2
	match variant:
		6:
			# A darker slab among pale ones, for the patchwork the references have.
			face = inks.stone_mid
			worn = inks.stone_warm_dark
			wear = 0.22
		7:
			worn = inks.grime
			wear = 0.3

	for y in TILE:
		for x in TILE:
			var colour: Color = worn if _noise_at(noise, x, y) < wear else face
			atlas.set_pixel(origin.x + x, origin.y + y, colour)

	# The lower and right edges fall away into shadow, then the mortar.
	for i in range(1, TILE - 1):
		atlas.set_pixel(origin.x + i, origin.y + TILE - 2, inks.stone_mid)
		atlas.set_pixel(origin.x + TILE - 2, origin.y + i, inks.stone_mid)
	for i in TILE:
		atlas.set_pixel(origin.x + i, origin.y + TILE - 1, inks.stone_warm_dark)
		atlas.set_pixel(origin.x + TILE - 1, origin.y + i, inks.stone_warm_dark)
	atlas.set_pixel(origin.x + TILE - 1, origin.y + TILE - 1, inks.stone_deep)

	for i in 2:
		var pit: Vector2i = Vector2i(rng.next_int(1, TILE - 4), rng.next_int(1, TILE - 4))
		atlas.set_pixelv(origin + pit, inks.stone_warm_dark)

	if variant == 5:
		_paint_crack(atlas, origin, inks, rng)


## A short crack running in from the slab's edge, wandering rather than stepping.
static func _paint_crack(atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng) -> void:
	var point: Vector2 = Vector2(0.0, float(rng.next_int(8, 20)))
	var heading: float = rng.next_float(-0.5, 0.5)
	for step in rng.next_int(14, 20):
		var pixel: Vector2i = Vector2i(point.round())
		if pixel.x < 0 or pixel.y < 1 or pixel.x > TILE - 3 or pixel.y > TILE - 3:
			break
		atlas.set_pixelv(origin + pixel, inks.stone_deep if step < 4 else inks.stone_warm_dark)
		heading = clampf(heading + rng.next_float(-0.6, 0.6), -1.0, 1.0)
		point += Vector2(1.0, heading)


# --- Walls --------------------------------------------------------------------


## The upper half of a wall face: a lip of cap stones seen from above, the
## shadow under their overhang, and the first course of brick.
static func _paint_face_upper(
	atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng
) -> void:
	_fill(atlas, Rect2i(origin, Vector2i(TILE, TILE)), inks.gap)
	# Four cap stones across the lip rather than two, and a two pixel shadow under
	# their overhang: at this tile size there is room to see the stones are cut.
	for stone in 4:
		_paint_block(atlas, origin, Rect2i(stone * 8, 0, 8, 17), inks, rng)
	_fill(atlas, Rect2i(origin + Vector2i(0, 17), Vector2i(TILE, 2)), inks.void_black)
	_paint_course(atlas, origin, 19, 8, inks, rng)
	_paint_course(atlas, origin, 19 + COURSE, 0, inks, rng)


## The lower half of a wall face: three more courses and the dark line where the
## wall meets the floor.
static func _paint_face_lower(
	atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng
) -> void:
	_fill(atlas, Rect2i(origin, Vector2i(TILE, TILE)), inks.stone_deep)
	_paint_course(atlas, origin, 0, 0, inks, rng)
	_paint_course(atlas, origin, COURSE, 8, inks, rng)
	_paint_course(atlas, origin, COURSE * 2, 0, inks, rng)
	_fill(atlas, Rect2i(origin + Vector2i(0, TILE - 1), Vector2i(TILE, 1)), inks.void_black)


## One course of bricks eight pixels long, starting at row [param top], with its
## vertical joints at [param seam] and eight pixels on. Courses alternate their
## seams, so a run of face reads as bonded masonry rather than a grid of tiles.
##
## Only a brick that lies wholly inside the tile may change shade. One that runs
## over the tile edge would be painted half in one variant and half in another.
##
## Mid grey rather than near black. A torch beside a face in the references lights
## it to about (72, 51, 37), which takes stone about as pale as these bricks; the
## tops of walls are what stay dark.
static func _paint_course(
	atlas: Image, origin: Vector2i, top: int, seam: int, inks: Inks, rng: DeterministicRng
) -> void:
	var height: int = mini(COURSE, TILE - top)
	for brick in 2:
		var start: int = seam + brick * BRICK
		var whole: bool = start + BRICK <= TILE
		var body: Color = inks.stone_dark
		var lit: Color = inks.stone_mid
		if whole and rng.chance(0.3):
			body = inks.stone_mid
			lit = inks.stone_light

		for step in BRICK:
			var x: int = (start + step) % TILE
			for row in height:
				var colour: Color = body
				if row == 0:
					colour = inks.stone_deep
				elif row == 1:
					colour = lit
				elif row == COURSE - 2:
					colour = inks.stone_deep
				elif row == COURSE - 1:
					colour = inks.gap
				if step == 0:
					colour = inks.gap
				atlas.set_pixel(origin.x + x, origin.y + top + row, colour)


## Blocks seen from above on top of a wall run, in two offset rows.
static func _paint_cap(atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng) -> void:
	_fill(atlas, Rect2i(origin, Vector2i(TILE, TILE)), inks.gap)
	_paint_block(atlas, origin, Rect2i(0, 0, 16, 16), inks, rng)
	_paint_block(atlas, origin, Rect2i(16, 0, 16, 16), inks, rng)
	_paint_block(atlas, origin, Rect2i(8, 16, 16, 16), inks, rng)
	# The block straddling the tile edge is painted in two halves, in the plain
	# body shade so the halves agree.
	_paint_block(atlas, origin, Rect2i(24, 16, 8, 16), inks, null)
	_paint_block(atlas, origin, Rect2i(0, 16, 8, 16), inks, null)


## One dressed stone: lit top edge, shaded right and lower edges, corners knocked
## off, a one pixel gap to its neighbours. A null [param rng] paints the plain
## shade with no weathering, for stones cut by the tile edge.
static func _paint_block(
	atlas: Image, origin: Vector2i, block: Rect2i, inks: Inks, rng: DeterministicRng
) -> void:
	var inner: Rect2i = Rect2i(block.position, block.size - Vector2i.ONE)
	if inner.size.x < 1 or inner.size.y < 2:
		return

	var body: Color = inks.stone_dark
	if rng != null and rng.chance(0.35):
		body = inks.stone_cold

	var left: int = inner.position.x
	var top: int = inner.position.y
	var right: int = inner.end.x - 1
	var bottom: int = inner.end.y - 1
	for y in range(top, bottom + 1):
		for x in range(left, right + 1):
			var colour: Color = body
			if y == top:
				colour = inks.stone_mid
			elif y == bottom:
				colour = inks.stone_deep
			atlas.set_pixel(origin.x + x, origin.y + y, colour)

	if rng == null:
		return
	atlas.set_pixel(origin.x + left, origin.y + top, inks.gap)
	atlas.set_pixel(origin.x + right, origin.y + top, inks.gap)
	atlas.set_pixel(origin.x + left, origin.y + bottom, inks.gap)
	atlas.set_pixel(origin.x + right, origin.y + bottom, inks.gap)
	if right - left > 2:
		atlas.set_pixel(
			origin.x + rng.next_int(left + 1, right - 1), origin.y + top, inks.stone_light
		)


## Transparent tiles carrying only the outline where a wall meets open ground.
## Laid over a wall tile, so sixteen of them outline every wall shape without
## sixteen variants of every wall.
static func _paint_edges(atlas: Image, origin: Vector2i, mask: int, inks: Inks) -> void:
	for i in TILE:
		if mask & OPEN_NORTH:
			atlas.set_pixel(origin.x + i, origin.y, inks.void_black)
			if i > 0 and i < TILE - 1:
				atlas.set_pixel(origin.x + i, origin.y + 1, inks.stone_light)
		if mask & OPEN_SOUTH:
			atlas.set_pixel(origin.x + i, origin.y + TILE - 1, inks.void_black)
		if mask & OPEN_WEST:
			atlas.set_pixel(origin.x, origin.y + i, inks.void_black)
			atlas.set_pixel(origin.x + 1, origin.y + i, inks.stone_deep)
		if mask & OPEN_EAST:
			atlas.set_pixel(origin.x + TILE - 1, origin.y + i, inks.void_black)
			atlas.set_pixel(origin.x + TILE - 2, origin.y + i, inks.stone_deep)


# --- Pits and decals --------------------------------------------------------------


## The top row of a pit: the floor's edge, a short fall of broken stone, and
## blackness below it. Only the row the player looks down into gets a lip.
static func _paint_pit_lip(atlas: Image, origin: Vector2i, inks: Inks) -> void:
	for y in TILE:
		var colour: Color = inks.void_black
		if y < 2:
			colour = inks.stone_light
		elif y < 8:
			colour = inks.stone_dark
		elif y < 14:
			colour = inks.stone_deep
		elif y < 20:
			colour = inks.gap
		for x in TILE:
			atlas.set_pixel(origin.x + x, origin.y + y, colour)
	# Uneven broken edge, so a pit does not read as a painted rectangle. Three
	# ragged lines rather than two: the fall is twice as deep as it was and a
	# single step down it would read as a painted band.
	for x in range(0, TILE, 5):
		atlas.set_pixel(origin.x + x, origin.y + 8, inks.stone_dark)
		if x + 2 < TILE:
			atlas.set_pixel(origin.x + x + 2, origin.y + 14, inks.stone_deep)
		if x + 3 < TILE:
			atlas.set_pixel(origin.x + x + 3, origin.y + 20, inks.gap)


## The depths of a pit: black, with the odd glint of something far below.
static func _paint_pit(atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng) -> void:
	atlas.fill_rect(Rect2i(origin, Vector2i(TILE, TILE)), inks.void_black)
	for i in 3:
		atlas.set_pixel(
			origin.x + rng.next_int(1, TILE - 2), origin.y + rng.next_int(1, TILE - 2), inks.gap
		)


## A splash of old blood: a dark heart, a lighter edge and scattered droplets,
## clear everywhere else so the slab shows through.
static func _paint_blood(atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng) -> void:
	var noise: PackedFloat32Array = _value_noise(rng, 4)
	var centre: Vector2 = Vector2(rng.next_float(6.0, 10.0), rng.next_float(6.0, 10.0))
	for y in TILE:
		for x in TILE:
			var falloff: float = 1.0 - Vector2(x, y).distance_to(centre) / 7.0
			var weight: float = falloff + (_noise_at(noise, x, y) - 0.5) * 0.6
			if weight > 0.45:
				atlas.set_pixel(origin.x + x, origin.y + y, inks.blood_dark)
			elif weight > 0.25:
				atlas.set_pixel(origin.x + x, origin.y + y, inks.blood)
	for i in 4:
		var drop: Vector2i = Vector2i(rng.next_int(0, TILE - 1), rng.next_int(0, TILE - 1))
		atlas.set_pixelv(origin + drop, inks.blood)


## Grime and moss gathered in a slab's corners and joints.
static func _paint_grime(atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng) -> void:
	var noise: PackedFloat32Array = _value_noise(rng, 4)
	for y in TILE:
		for x in TILE:
			var value: float = _noise_at(noise, x, y)
			if value > 0.8:
				atlas.set_pixel(origin.x + x, origin.y + y, inks.moss)
			elif value > 0.7:
				atlas.set_pixel(origin.x + x, origin.y + y, inks.grime)
	for i in 3:
		var fleck: Vector2i = Vector2i(rng.next_int(0, TILE - 1), rng.next_int(0, TILE - 1))
		atlas.set_pixelv(origin + fleck, inks.grime)


## Alchemical slime: a pool of poison green with a brighter heart, clear at its
## edges so the slab underneath still reads as stone.
static func _paint_slime(atlas: Image, origin: Vector2i, inks: Inks, rng: DeterministicRng) -> void:
	var noise: PackedFloat32Array = _value_noise(rng, 4)
	for y in TILE:
		for x in TILE:
			var value: float = _noise_at(noise, x, y)
			if value > 0.78:
				atlas.set_pixel(origin.x + x, origin.y + y, inks.poison_light)
			elif value > 0.6:
				atlas.set_pixel(origin.x + x, origin.y + y, inks.poison)
			elif value > 0.5:
				atlas.set_pixel(origin.x + x, origin.y + y, inks.poison_dark)
	for i in 3:
		var drop: Vector2i = Vector2i(rng.next_int(0, TILE - 1), rng.next_int(0, TILE - 1))
		atlas.set_pixelv(origin + drop, inks.poison_dark)


## A tile of bridge: boards laid across the way a body walks, and on an edge tile,
## the rope rail that keeps it off the chasm.
##
## Solid, because a bridge is what a body stands on. The seams repeat on a pitch
## that divides the tile, so a run of planks has no seam out of step with the rest.
static func _paint_planks(
	atlas: Image, origin: Vector2i, inks: Inks, east_west: bool, rail: int
) -> void:
	for y in TILE:
		for x in TILE:
			# Along the boards for one direction, across them for the other.
			var across: int = x if east_west else y
			var along: int = y if east_west else x
			var colour: Color = inks.wood
			if across % PLANK_PITCH == 0:
				colour = inks.wood_dark
			elif across % PLANK_PITCH == 1:
				colour = inks.wood_light
			elif along % 7 == 3:
				colour = inks.wood_dark
			atlas.set_pixel(origin.x + x, origin.y + y, colour)

	if rail == PLANK_PLAIN:
		return

	# The rail sits on the tile's outer edge: north or west for the low rail, south
	# or east for the high one.
	var edge: int = 0 if rail == PLANK_RAIL_LOW else TILE - 3
	for offset in 3:
		var line: int = edge + offset
		for step in TILE:
			var colour: Color = inks.rope if offset == 1 else inks.wood_dark
			if offset == 2 and step % PLANK_PITCH != 0:
				continue
			var point: Vector2i = Vector2i(step, line) if east_west else Vector2i(line, step)
			atlas.set_pixelv(origin + point, colour)


# --- Helpers ------------------------------------------------------------------


static func _fill(atlas: Image, rect: Rect2i, colour: Color) -> void:
	atlas.fill_rect(rect, colour)


## Random values on a coarse grid of [param step] pixels across one tile, for
## [method _noise_at] to interpolate.
static func _value_noise(rng: DeterministicRng, step: int) -> PackedFloat32Array:
	var size: int = TILE / step + 2
	var grid: PackedFloat32Array = PackedFloat32Array()
	grid.resize(size * size + 1)
	for index in size * size:
		grid[index] = rng.next_float(0.0, 1.0)
	grid[size * size] = float(step)
	return grid


static func _noise_at(grid: PackedFloat32Array, x: int, y: int) -> float:
	var step: int = int(grid[grid.size() - 1])
	var size: int = TILE / step + 2
	var gx: int = x / step
	var gy: int = y / step
	var fx: float = float(x % step) / float(step)
	var fy: float = float(y % step) / float(step)
	var top: float = lerpf(grid[gy * size + gx], grid[gy * size + gx + 1], fx)
	var bottom: float = lerpf(grid[(gy + 1) * size + gx], grid[(gy + 1) * size + gx + 1], fx)
	return lerpf(top, bottom, fy)
