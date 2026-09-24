class_name Relief
extends RefCounted
## Normal maps for art that is painted flat, so a light can tell which way it faces.
##
## Every pixel in this game is painted flat and shaded by hand from the upper left.
## A 2D light knows nothing of that. Without a normal map it lights each pixel as if
## it faced straight out of the screen, so a torch carried past a brick wall
## brightens it evenly, and a character is a cut-out whichever side the fire is on.
## A normal map says which way each pixel faces. The renderer then lights the side
## of a stone that faces the fire and lets the far side fall away, and both change
## as the fire moves. That is most of what made the pre-rendered sprites of the old
## isometric RPGs read as solid.
##
## The art comes in two kinds, and each gets its height a different way:
##
## - **Surfaces**, the tileset, are built of stones with joints between them, so each
##   stone is a bevelled plateau: level across its face, falling into its mortar. See
##   [method surface_heights].
## - **Objects**, the props, fixtures and characters, are raised from their silhouette
##   into a rounded body, with their own painted shading as detail on its surface. See
##   [method object_heights].
##
## Height is only ever the means to a normal. Nothing here changes a colour, and a
## normal only changes how much light a lit pixel takes, never whether it is lit: what
## darkness conceals is still decided by a light's reach and the walls in its way.
##
## Heights are in pixels, so a slope of one is a surface at forty five degrees.

## A pixel facing straight out of the screen, as a normal map stores it.
const FLAT: Color = Color(0.5, 0.5, 1.0, 1.0)

## Alpha at or above this is part of a sprite. The same threshold the sprite cleanup
## hardens to, so nothing painted is treated as clear or the other way round.
const SOLID_ALPHA: float = 0.5


## The colour a normal map stores [param normal] as.
##
## [param normal] is in screen space: x to the right, y down the screen, z out of it.
## Godot reads a 2D normal map green up, the OpenGL way round, and turns it onto the
## screen's y down itself, so green is stored flipped. Measured rather than assumed:
## a sprite tilted north by this encoding is lit by a light to its north and not by
## one to its south, and a mirrored sprite's normals are mirrored with it.
static func encode(normal: Vector3) -> Color:
	var unit: Vector3 = Vector3(0.0, 0.0, 1.0)
	if not normal.is_zero_approx():
		unit = normal.normalized()
	return Color(unit.x * 0.5 + 0.5, -unit.y * 0.5 + 0.5, unit.z * 0.5 + 0.5, 1.0)


## The screen space normal a normal map colour stands for.
static func decode(colour: Color) -> Vector3:
	return Vector3(colour.r * 2.0 - 1.0, -(colour.g * 2.0 - 1.0), colour.b * 2.0 - 1.0).normalized()


## The normal of every pixel of a [param size] field of [param heights], from the slope
## across its neighbours.
##
## [param wrap] joins each edge of the field to the opposite one, for a tile that is
## laid beside copies of itself. Otherwise the field is taken to carry on at the height
## of its own edge, so the border of an area neither rises nor falls.
static func normals_of(
	heights: PackedFloat32Array, size: Vector2i, wrap: bool = false
) -> PackedVector3Array:
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			var east: float = (
				_at(heights, size, x + 1, y - 1, wrap)
				+ 2.0 * _at(heights, size, x + 1, y, wrap)
				+ _at(heights, size, x + 1, y + 1, wrap)
			)
			var west: float = (
				_at(heights, size, x - 1, y - 1, wrap)
				+ 2.0 * _at(heights, size, x - 1, y, wrap)
				+ _at(heights, size, x - 1, y + 1, wrap)
			)
			var south: float = (
				_at(heights, size, x - 1, y + 1, wrap)
				+ 2.0 * _at(heights, size, x, y + 1, wrap)
				+ _at(heights, size, x + 1, y + 1, wrap)
			)
			var north: float = (
				_at(heights, size, x - 1, y - 1, wrap)
				+ 2.0 * _at(heights, size, x, y - 1, wrap)
				+ _at(heights, size, x + 1, y - 1, wrap)
			)
			# A Sobel slope, which is the mean difference across the pixel.
			var slope: Vector2 = Vector2(east - west, south - north) / 8.0
			normals[y * size.x + x] = Vector3(-slope.x, -slope.y, 1.0).normalized()
	return normals


## [param normals] written into [param target] over [param area], one pixel each.
##
## Pixels [param solid] leaves out are written flat, because they are clear in the art
## and a light never reads them; a normal map that is flat wherever there is nothing
## to light is also one a person can read.
static func write(
	target: Image,
	area: Rect2i,
	normals: PackedVector3Array,
	solid: PackedByteArray = PackedByteArray()
) -> void:
	for y in area.size.y:
		for x in area.size.x:
			var index: int = y * area.size.x + x
			var colour: Color = FLAT
			if solid.is_empty() or solid[index] != 0:
				colour = encode(normals[index])
			target.set_pixel(area.position.x + x, area.position.y + y, colour)


# --- Objects --------------------------------------------------------------------


## The normal map for every sprite of [param albedo] within [param areas], or within the
## whole image when there are none.
##
## Each area is worked on its own, and its border counts as clear, so an area should
## hold its sprites with at least one clear pixel around them. Everything outside every
## area is flat.
static func object_map(
	albedo: Image, roundness: float, detail: float, areas: Array[Rect2i] = []
) -> Image:
	var map: Image = Image.create(
		albedo.get_width(), albedo.get_height(), false, Image.FORMAT_RGBA8
	)
	map.fill(FLAT)
	var worked: Array[Rect2i] = areas
	if worked.is_empty():
		worked = [Rect2i(Vector2i.ZERO, albedo.get_size())]
	for area in worked:
		var clipped: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, albedo.get_size()))
		if not clipped.has_area():
			continue
		var heights: PackedFloat32Array = object_heights(albedo, clipped, roundness, detail)
		write(map, clipped, normals_of(heights, clipped.size), solid_in(albedo, clipped))
	return map


## Heights for the sprites in [param area] of [param albedo].
##
## Each sprite is raised from its silhouette into a body whose edge rounds over
## [param roundness] pixels, like a sleeve or the lip of an urn, and whose middle is
## level. Its own painting then rises and falls over that by up to [param detail]
## pixels, light where it is painted light and sunk where it is painted dark: a fold in
## a cloak, the rim of a shield, the socket of an eye.
##
## The silhouette does most of the work, because it is the one thing about a sprite
## that is certain. Shape from shading alone is a guess made by the painting's own
## light, which comes from the upper left, and it would put a groove down every
## shadowed side.
static func object_heights(
	albedo: Image, area: Rect2i, roundness: float, detail: float
) -> PackedFloat32Array:
	var size: Vector2i = area.size
	var solid: PackedByteArray = solid_in(albedo, area)
	var distance: PackedFloat32Array = distance_to_clear(solid, size)
	var shade: PackedFloat32Array = _smoothed_shade(albedo, area, solid)

	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size.x * size.y)
	for index in heights.size():
		if solid[index] == 0:
			continue
		heights[index] = dome(distance[index], roundness) + shade[index] * detail
	return heights


## How high a rounded edge stands [param distance] pixels in from the silhouette.
##
## A quarter circle [param roundness] pixels across: steep at the very edge, where a
## body turns away from the viewer, and level by the time it is [param roundness] in.
## The edge pixel itself sits half a pixel in, which is where its middle is.
static func dome(distance: float, roundness: float) -> float:
	if roundness <= 0.0:
		return 0.0
	var inward: float = clampf((distance - 0.5) / roundness, 0.0, 1.0)
	return roundness * sqrt(1.0 - (1.0 - inward) * (1.0 - inward))


## One byte per pixel of [param area]: one where the art is painted, zero where it is
## clear.
static func solid_in(albedo: Image, area: Rect2i) -> PackedByteArray:
	var solid: PackedByteArray = PackedByteArray()
	solid.resize(area.size.x * area.size.y)
	for y in area.size.y:
		for x in area.size.x:
			var alpha: float = albedo.get_pixel(area.position.x + x, area.position.y + y).a
			solid[y * area.size.x + x] = 1 if alpha >= SOLID_ALPHA else 0
	return solid


## How far each solid pixel is from the nearest clear one, in pixels, taking everything
## beyond the field's edge as clear.
##
## A chamfer distance, three for a step along an axis and four for a diagonal, swept
## once forwards and once back. It is within a few percent of the true distance, which
## is far closer than a pixel of relief can show, and it costs two passes rather than a
## search around every pixel.
static func distance_to_clear(solid: PackedByteArray, size: Vector2i) -> PackedFloat32Array:
	var far: int = 1 << 24
	var steps: PackedInt32Array = PackedInt32Array()
	steps.resize(size.x * size.y)
	for index in steps.size():
		steps[index] = far if solid[index] != 0 else 0

	for y in size.y:
		for x in size.x:
			var index: int = y * size.x + x
			if steps[index] == 0:
				continue
			var best: int = steps[index]
			best = mini(best, _step(steps, size, x - 1, y) + 3)
			best = mini(best, _step(steps, size, x, y - 1) + 3)
			best = mini(best, _step(steps, size, x - 1, y - 1) + 4)
			best = mini(best, _step(steps, size, x + 1, y - 1) + 4)
			steps[index] = best
	for y in range(size.y - 1, -1, -1):
		for x in range(size.x - 1, -1, -1):
			var index: int = y * size.x + x
			if steps[index] == 0:
				continue
			var best: int = steps[index]
			best = mini(best, _step(steps, size, x + 1, y) + 3)
			best = mini(best, _step(steps, size, x, y + 1) + 3)
			best = mini(best, _step(steps, size, x + 1, y + 1) + 4)
			best = mini(best, _step(steps, size, x - 1, y + 1) + 4)
			steps[index] = best

	var distance: PackedFloat32Array = PackedFloat32Array()
	distance.resize(steps.size())
	for index in steps.size():
		distance[index] = float(steps[index]) / 3.0
	return distance


## Each solid pixel's brightness, averaged with its solid neighbours.
##
## Averaged because a single pixel's shade is a single pixel's slope, and at this size
## a lone dark pixel would put a pit in the middle of a breastplate. Clear neighbours
## take no part, so the edge of a sprite is not darkened by the nothing beside it.
static func _smoothed_shade(
	albedo: Image, area: Rect2i, solid: PackedByteArray
) -> PackedFloat32Array:
	var size: Vector2i = area.size
	var shade: PackedFloat32Array = PackedFloat32Array()
	shade.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			if solid[y * size.x + x] != 0:
				var pixel: Color = albedo.get_pixel(area.position.x + x, area.position.y + y)
				shade[y * size.x + x] = Palette.luminance(pixel)

	var smoothed: PackedFloat32Array = PackedFloat32Array()
	smoothed.resize(shade.size())
	for y in size.y:
		for x in size.x:
			if solid[y * size.x + x] == 0:
				continue
			var total: float = 0.0
			var count: int = 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx: int = x + dx
					var ny: int = y + dy
					if nx < 0 or ny < 0 or nx >= size.x or ny >= size.y:
						continue
					if solid[ny * size.x + nx] == 0:
						continue
					total += shade[ny * size.x + nx]
					count += 1
			smoothed[y * size.x + x] = total / float(count)
	return smoothed


# --- Surfaces -------------------------------------------------------------------


## Heights for one tile of stones.
##
## [param joints] marks the mortar, a byte per pixel. Every other pixel is stone, and
## stands [param rise] pixels proud of the joints once it is [param bevel] pixels clear
## of them, rounding down into them nearer than that. Where the stone is painted darker
## than its own face it is sunk by up to [param dent] pixels, and where it is painted
## lighter it is raised by as much: a crack, a worn hollow, the lit lip of a brick.
##
## The face is the colour the stone is painted in most, so a dark slab and a pale one
## are both level, and only what is painted into them rises or falls.
##
## [param wrap] measures the distance to a joint across the tile's edges as if the tile
## were laid beside copies of itself, which is how a slab gets a bevel on the sides
## whose mortar belongs to the slab next door.
static func surface_heights(
	tile: Image,
	joints: PackedByteArray,
	bevel: float,
	rise: float,
	dent: float,
	wrap: Vector2i = Vector2i.ONE
) -> PackedFloat32Array:
	var size: Vector2i = tile.get_size()
	var face: float = _face_shade(tile, joints)
	var reach: int = ceili(bevel) + 1

	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			var index: int = y * size.x + x
			if joints[index] != 0:
				continue
			var near: float = _nearest_joint(joints, size, x, y, reach, wrap)
			var height: float = rise * dome(near, bevel) / maxf(bevel, 0.001)
			var shade: float = Palette.luminance(tile.get_pixel(x, y))
			var relative: float = clampf((shade - face) / maxf(face, 0.05), -1.0, 1.0)
			heights[index] = height + relative * dent
	return heights


## A byte per pixel of [param tile], one where it is painted darker than
## [param darkest] and so reads as a joint.
static func joints_darker_than(tile: Image, darkest: float) -> PackedByteArray:
	var joints: PackedByteArray = PackedByteArray()
	joints.resize(tile.get_width() * tile.get_height())
	for y in tile.get_height():
		for x in tile.get_width():
			var pixel: Color = tile.get_pixel(x, y)
			var dark: bool = pixel.a >= SOLID_ALPHA and Palette.luminance(pixel) < darkest
			joints[y * tile.get_width() + x] = 1 if dark else 0
	return joints


## [param normals] turned about the screen's x axis by [param angle] radians, from
## facing out of the screen towards facing down it.
##
## For the face of a wall. The art draws walls in three quarter view, so a wall face is
## a surface standing upright and facing south, towards the bottom of the screen: a
## fire in the room in front of it lights it, and one behind it does not. Turned, a
## brick's bevels turn with it, so the top of a brick still catches light from above.
static func tilt_south(normal: Vector3, angle: float) -> Vector3:
	var turned: Vector3 = Vector3(
		normal.x,
		normal.y * cos(angle) + normal.z * sin(angle),
		-normal.y * sin(angle) + normal.z * cos(angle)
	)
	return turned.normalized()


## The brightness a tile's stone is mostly painted in, over everything but its joints.
static func _face_shade(tile: Image, joints: PackedByteArray) -> float:
	var counts: Dictionary = {}
	for y in tile.get_height():
		for x in tile.get_width():
			if joints[y * tile.get_width() + x] != 0:
				continue
			var key: int = tile.get_pixel(x, y).to_rgba32()
			counts[key] = counts.get(key, 0) + 1
	if counts.is_empty():
		return 0.5
	var best: int = counts.keys()[0]
	for key: int in counts.keys():
		if counts[key] > counts[best] or (counts[key] == counts[best] and key < best):
			best = key
	return Palette.luminance(Color.hex(best))


## Distance from (x, y) to the nearest joint, searched no further than [param reach].
static func _nearest_joint(
	joints: PackedByteArray, size: Vector2i, x: int, y: int, reach: int, wrap: Vector2i
) -> float:
	var nearest: float = float(reach)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var nx: int = x + dx
			var ny: int = y + dy
			if wrap.x != 0:
				nx = posmod(nx, size.x)
			elif nx < 0 or nx >= size.x:
				continue
			if wrap.y != 0:
				ny = posmod(ny, size.y)
			elif ny < 0 or ny >= size.y:
				continue
			if joints[ny * size.x + nx] != 0:
				nearest = minf(nearest, Vector2(dx, dy).length())
	return nearest


# --- Helpers --------------------------------------------------------------------------


static func _at(heights: PackedFloat32Array, size: Vector2i, x: int, y: int, wrap: bool) -> float:
	if wrap:
		return heights[posmod(y, size.y) * size.x + posmod(x, size.x)]
	return heights[clampi(y, 0, size.y - 1) * size.x + clampi(x, 0, size.x - 1)]


## A chamfer count at (x, y), with everything beyond the field clear.
static func _step(steps: PackedInt32Array, size: Vector2i, x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= size.x or y >= size.y:
		return 0
	return steps[y * size.x + x]
