class_name DetailFrames
extends RefCounted
## Turns a generated picture of a character into a frame of the detailed sheets the world
## is drawn from: the same figure as its pixel frame, in full colour and at several times
## the size.
##
## The pixel frames [SpritePipeline] makes were cut for a world drawn in pixel art, and the
## world is drawn in 3D now (decision 0020). A figure snapped to twenty four colours with a
## hard edge reads as a sprite pasted onto a rendered room. These frames keep what the
## pictures were generated as, a rendered figure, and leave every pixel step out: no
## palette, no shades, no hardened alpha and no outline.
##
## Four steps, in this order:
##
## 1. **Cut the background and trim**, exactly as the pixel frames are.
## 2. **Unmatte.** A generated figure's edge is blended into the white it was drawn on.
##    Lifted off it, that blend is a pale rim round the figure, which shows against a dark
##    floor. It is taken back out, and the edge is left as soft as the blend was.
## 3. **Scale smoothly**, by one scale shared across the set, with the colours under the
##    clear pixels carried out from the figure first, so the filter never pulls the
##    background in round the silhouette.
## 4. **Brighten** over the range the pixel frames were measured in, so the two are one
##    character drawn at two sizes.
##
## Pure image work, like [SpritePipeline].

## How far into a figure's edge the background is looked for, in the picture's own pixels.
## Generated figures are anti aliased over one or two.
const RING: int = 2

## How far apart a figure's colour and its background must be before one can be told from
## the other in a blend of the two. Closer than this, the edge is left as it is.
const CONTRAST: float = 0.15


## Every frame of one animation, [param height] pixels tall, brightened over [param
## values]. [param background] is the colour the pictures were generated against, or
## clear when nothing is known of it, and then the edges are left as they come.
static func frames(
	sources: Array[Image], height: int, values: Vector2, background: Color = Color(0, 0, 0, 0)
) -> Array[Image]:
	var trimmed: Array[Image] = []
	var tallest: int = 1
	for source in sources:
		var lifted: Image = SpritePipeline.trim(SpritePipeline.cut_background(source))
		trimmed.append(unmatte(lifted, background))
		tallest = maxi(tallest, lifted.get_height())

	var scale: float = float(height) / float(tallest)
	var scaled: Array[Image] = []
	for image in trimmed:
		image.fix_alpha_edges()
		image.resize(
			maxi(1, roundi(float(image.get_width()) * scale)),
			maxi(1, roundi(float(image.get_height()) * scale)),
			Image.INTERPOLATE_LANCZOS
		)
		scaled.append(SpritePipeline.stretch(image, values))
	return scaled


## [param source] with [param background] taken back out of the edge of its figure.
##
## Each pixel within [param ring] of a clear one is read as a blend of the figure's own
## colour near it and the background, and is split back into the two: the figure's colour,
## and how much of the pixel it covered, which becomes the pixel's alpha. A pixel already
## the figure's colour covers all of itself and is left alone, so only the blend changes.
static func unmatte(source: Image, background: Color, ring: int = RING) -> Image:
	var image: Image = Image.new()
	image.copy_from(source)
	image.convert(Image.FORMAT_RGBA8)
	if background.a <= 0.0 or ring <= 0:
		return image

	var size: Vector2i = image.get_size()
	var seen: PackedByteArray = image.get_data()
	var made: PackedByteArray = seen.duplicate()
	var depth: PackedByteArray = _depths(seen, size, ring)
	var behind: Vector3 = Vector3(background.r, background.g, background.b)
	for index in depth.size():
		if depth[index] == 0 or depth[index] > ring:
			continue
		var at: Vector2i = Vector2i(index % size.x, index / size.x)
		var figure: Vector3 = _figure_near(seen, depth, size, at, ring + 1, behind)
		var away: Vector3 = figure - behind
		if away.length() < CONTRAST:
			continue
		var colour: Vector3 = _colour_at(seen, index)
		var cover: float = clampf((colour - behind).dot(away) / away.length_squared(), 0.0, 1.0)
		var unmixed: Vector3 = figure
		if cover > 0.0:
			unmixed = ((colour - behind * (1.0 - cover)) / cover).clamp(Vector3.ZERO, Vector3.ONE)
		var kept: Vector3 = figure.lerp(unmixed, cover)
		made[index * 4] = roundi(kept.x * 255.0)
		made[index * 4 + 1] = roundi(kept.y * 255.0)
		made[index * 4 + 2] = roundi(kept.z * 255.0)
		made[index * 4 + 3] = roundi(float(seen[index * 4 + 3]) * cover)
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, made)


## How far each pixel is from a clear one, counting a diagonal as one step: nought for a
## clear pixel, one for the edge of the figure, and [param ring] + 1 for anything deeper
## than [param ring]. Beyond the picture's edge counts as clear.
static func _depths(data: PackedByteArray, size: Vector2i, ring: int) -> PackedByteArray:
	var depth: PackedByteArray = PackedByteArray()
	depth.resize(size.x * size.y)
	depth.fill(ring + 1)
	for index in depth.size():
		if data[index * 4 + 3] == 0:
			depth[index] = 0

	var front: PackedInt32Array = PackedInt32Array()
	for index in depth.size():
		if depth[index] != 0 and _touches_clear(depth, size, index):
			front.append(index)
	for index in front:
		depth[index] = 1

	var bounds: Rect2i = Rect2i(Vector2i.ZERO, size)
	for step in range(2, ring + 1):
		var next: PackedInt32Array = PackedInt32Array()
		for index in front:
			var at: Vector2i = Vector2i(index % size.x, index / size.x)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var near: Vector2i = at + Vector2i(dx, dy)
					if not bounds.has_point(near):
						continue
					var other: int = near.y * size.x + near.x
					if depth[other] > step:
						depth[other] = step
						next.append(other)
		front = next
	return depth


## Whether the pixel at [param index] has a clear pixel, or the edge of the picture, among
## its eight neighbours.
static func _touches_clear(depth: PackedByteArray, size: Vector2i, index: int) -> bool:
	var x: int = index % size.x
	var y: int = index / size.x
	if x == 0 or y == 0 or x == size.x - 1 or y == size.y - 1:
		return true
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if depth[index + dy * size.x + dx] == 0:
				return true
	return false


## The figure's own colour near [param at]: the mean of the pixels within [param reach]
## deep enough that no background reached them, or where the figure is too thin to have
## any, the one least like the background.
static func _figure_near(
	data: PackedByteArray,
	depth: PackedByteArray,
	size: Vector2i,
	at: Vector2i,
	reach: int,
	behind: Vector3
) -> Vector3:
	var total: Vector3 = Vector3.ZERO
	var counted: int = 0
	var unlike: Vector3 = behind
	var furthest: float = -1.0
	for y in range(maxi(0, at.y - reach), mini(size.y, at.y + reach + 1)):
		for x in range(maxi(0, at.x - reach), mini(size.x, at.x + reach + 1)):
			var index: int = y * size.x + x
			if depth[index] == 0:
				continue
			var colour: Vector3 = _colour_at(data, index)
			if depth[index] >= reach:
				total += colour
				counted += 1
			elif counted == 0 and colour.distance_squared_to(behind) > furthest:
				furthest = colour.distance_squared_to(behind)
				unlike = colour
	return total / float(counted) if counted > 0 else unlike


static func _colour_at(data: PackedByteArray, index: int) -> Vector3:
	return Vector3(data[index * 4], data[index * 4 + 1], data[index * 4 + 2]) / 255.0
