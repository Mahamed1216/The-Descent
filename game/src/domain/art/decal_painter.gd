class_name DecalPainter
extends RefCounted
## Paints the stains laid over the 3D floor: blood splattered, pooled, dragged and sprayed,
## and patches of grime, as shapes each stain is coloured when it is laid.
##
## A stain is a shape and a thickness, not a colour. The red of fresh blood, the brown of
## old blood and grime and the green of the Plague Warrens' slime are all the same shapes
## tinted differently, so one atlas serves every floor. Thickness darkens a stain towards
## its middle and makes a wet one shine.
##
## Sixteen cells of 256 pixels, each with a clear border so a stain never bleeds into its
## neighbour however far the texture is shrunk. Everything comes from the seed.

## The kinds of stain there are.
enum Shape { SPLATTER, POOL, SMEAR, SPRAY, GRIME }

## Where the atlas is kept.
const ATLAS: String = "res://assets/materials/stains.png"

## Pixels across one cell, and cells across and down the atlas.
const CELL: int = 256
const COLUMNS: int = 4

## Which shape each cell holds, in order.
const SHAPES: Array[Shape] = [
	Shape.SPLATTER,
	Shape.SPLATTER,
	Shape.SPLATTER,
	Shape.SPLATTER,
	Shape.POOL,
	Shape.POOL,
	Shape.POOL,
	Shape.SMEAR,
	Shape.SMEAR,
	Shape.SMEAR,
	Shape.SPRAY,
	Shape.SPRAY,
	Shape.GRIME,
	Shape.GRIME,
	Shape.GRIME,
	Shape.GRIME,
]

## Clear pixels kept round every stain inside its cell.
const MARGIN: float = 10.0


## Paints the whole atlas from [param seed_value]: thickness in the colour channels and
## how much of the floor the stain covers in alpha.
static func paint(seed_value: int = 1) -> Image:
	var size: int = CELL * COLUMNS
	var atlas: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	var rng: DeterministicRng = DeterministicRng.new(seed_value).derive("stains")
	for index in SHAPES.size():
		var cover: PackedFloat32Array = PackedFloat32Array()
		cover.resize(CELL * CELL)
		var thick: PackedFloat32Array = PackedFloat32Array()
		thick.resize(CELL * CELL)
		var own: DeterministicRng = rng.derive("cell:%d" % index)
		match SHAPES[index]:
			Shape.SPLATTER:
				_splatter(cover, thick, own)
			Shape.POOL:
				_pool(cover, thick, own)
			Shape.SMEAR:
				_smear(cover, thick, own)
			Shape.SPRAY:
				_spray(cover, thick, own)
			_:
				_grime(cover, thick, own)
		var origin: Vector2i = Vector2i(index % COLUMNS, index / COLUMNS) * CELL
		for y in CELL:
			for x in CELL:
				var at: int = y * CELL + x
				var a: float = clampf(cover[at], 0.0, 1.0)
				if a <= 0.0:
					continue
				var t: float = clampf(thick[at], 0.0, 1.0)
				atlas.set_pixel(origin.x + x, origin.y + y, Color(t, t, t, a))
	return atlas


## The cell [param index] of the atlas, in pixels.
static func cell_of(index: int) -> Rect2i:
	return Rect2i(Vector2i(index % COLUMNS, index / COLUMNS) * CELL, Vector2i(CELL, CELL))


## Every cell holding a stain of [param shape].
static func cells_of(shape: Shape) -> Array[int]:
	var cells: Array[int] = []
	for index in SHAPES.size():
		if SHAPES[index] == shape:
			cells.append(index)
	return cells


## A splash where something bled out: a ragged blob, and droplets flung from it, the
## nearer ones drawn out into streaks pointing away.
static func _splatter(
	cover: PackedFloat32Array, thick: PackedFloat32Array, rng: DeterministicRng
) -> void:
	var centre: Vector2 = Vector2(CELL, CELL) * 0.5
	var radius: float = rng.next_float(34.0, 52.0)
	var lobes: PackedFloat32Array = _lobes(rng, 7, 0.28)
	_blob(cover, thick, centre, radius, lobes, 0.9)
	for drop in rng.next_int(18, 34):
		var angle: float = rng.next_float(0.0, TAU)
		var reach: float = radius * rng.next_float(1.05, 2.3)
		var at: Vector2 = centre + Vector2.RIGHT.rotated(angle) * reach
		var size: float = rng.next_float(1.2, 5.5) * (1.0 if reach > radius * 1.6 else 1.3)
		var tail: float = size * rng.next_float(0.2, 2.0)
		_capsule(cover, thick, at, at + Vector2.RIGHT.rotated(angle) * tail, size, 0.6)


## A pool: one wide, smooth-edged blob, thick all through and darker at its rim.
static func _pool(
	cover: PackedFloat32Array, thick: PackedFloat32Array, rng: DeterministicRng
) -> void:
	var centre: Vector2 = Vector2(CELL, CELL) * 0.5
	var radius: float = rng.next_float(80.0, 104.0)
	_blob(cover, thick, centre, radius, _lobes(rng, 5, 0.18), 1.0)
	# A second lobe run off to one side, where the floor slopes.
	var side: Vector2 = centre + Vector2.RIGHT.rotated(rng.next_float(0.0, TAU)) * radius * 0.55
	_blob(cover, thick, side, radius * 0.45, _lobes(rng, 5, 0.25), 0.9)


## Something dragged: a curved streak, wide where it began and thinning to its end, with
## the grain of whatever was dragged through it.
static func _smear(
	cover: PackedFloat32Array, thick: PackedFloat32Array, rng: DeterministicRng
) -> void:
	var start: Vector2 = Vector2(MARGIN + 20.0, CELL * 0.5 + rng.next_float(-40.0, 40.0))
	var finish: Vector2 = Vector2(CELL - MARGIN - 20.0, CELL * 0.5 + rng.next_float(-40.0, 40.0))
	var bend: Vector2 = (start + finish) * 0.5 + Vector2(0.0, rng.next_float(-50.0, 50.0))
	var width: float = rng.next_float(20.0, 30.0)
	var steps: int = 60
	var previous: Vector2 = start
	for step in range(1, steps + 1):
		var t: float = float(step) / float(steps)
		var point: Vector2 = start.lerp(bend, t).lerp(bend.lerp(finish, t), t)
		var here: float = width * lerpf(1.0, 0.25, t)
		_capsule(cover, thick, previous, point, here, lerpf(0.8, 0.35, t))
		previous = point
	# Streaks along it: the grain of the drag.
	for streak in 10:
		var offset: float = rng.next_float(-0.8, 0.8)
		var along: float = rng.next_float(0.0, 0.6)
		var from: Vector2 = start.lerp(bend, along).lerp(bend.lerp(finish, along), along)
		var to: Vector2 = from + (finish - start).normalized() * rng.next_float(40.0, 120.0)
		var lift: Vector2 = Vector2(0.0, offset * width)
		_capsule(cover, thick, from + lift, to + lift * 0.6, rng.next_float(1.5, 3.0), 0.9)


## Spray: a fan of fine droplets flung one way.
static func _spray(
	cover: PackedFloat32Array, thick: PackedFloat32Array, rng: DeterministicRng
) -> void:
	var origin: Vector2 = Vector2(MARGIN + 30.0, CELL * 0.5)
	var heading: float = rng.next_float(-0.3, 0.3)
	for drop in rng.next_int(70, 110):
		var angle: float = heading + rng.next_float(-0.55, 0.55)
		var reach: float = rng.next_float(10.0, CELL - MARGIN * 2.0 - 40.0)
		var at: Vector2 = origin + Vector2.RIGHT.rotated(angle) * reach
		var size: float = rng.next_float(1.5, 5.5) * lerpf(1.4, 0.6, reach / float(CELL))
		_capsule(cover, thick, at, at + Vector2.RIGHT.rotated(angle) * size * 1.8, size, 0.55)


## Grime: a soft, patchy blot, thin all over.
static func _grime(
	cover: PackedFloat32Array, thick: PackedFloat32Array, rng: DeterministicRng
) -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = rng.next_int(0, 1_000_000)
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var centre: Vector2 = Vector2(CELL, CELL) * 0.5
	var radius: float = CELL * 0.5 - MARGIN
	for y in CELL:
		for x in CELL:
			var distance: float = Vector2(x, y).distance_to(centre) / radius
			if distance >= 1.0:
				continue
			var n: float = noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var a: float = smoothstep(0.45, 0.75, n) * (1.0 - smoothstep(0.55, 1.0, distance))
			var at: int = y * CELL + x
			cover[at] = maxf(cover[at], a * 0.8)
			thick[at] = maxf(thick[at], a * 0.3)


## How ragged a blob's edge is, as radius multipliers for [param count] lobes round it.
static func _lobes(rng: DeterministicRng, count: int, depth: float) -> PackedFloat32Array:
	var lobes: PackedFloat32Array = PackedFloat32Array()
	for index in count:
		lobes.append(1.0 + rng.next_float(-depth, depth))
	return lobes


## A blob of [param radius] round [param centre], its edge wobbling by [param lobes],
## [param depth] thick at its middle.
static func _blob(
	cover: PackedFloat32Array,
	thick: PackedFloat32Array,
	centre: Vector2,
	radius: float,
	lobes: PackedFloat32Array,
	depth: float
) -> void:
	var reach: int = ceili(radius * 1.4)
	for y in range(maxi(0, int(centre.y) - reach), mini(CELL, int(centre.y) + reach)):
		for x in range(maxi(0, int(centre.x) - reach), mini(CELL, int(centre.x) + reach)):
			var offset: Vector2 = Vector2(x, y) - centre
			var turn: float = fposmod(offset.angle(), TAU) / TAU * float(lobes.size())
			var low: int = int(turn) % lobes.size()
			var high: int = (low + 1) % lobes.size()
			var edge: float = (
				radius * lerpf(lobes[low], lobes[high], smoothstep(0.0, 1.0, turn - floorf(turn)))
			)
			var inside: float = 1.0 - offset.length() / edge
			if inside <= 0.0:
				continue
			_mark(
				cover,
				thick,
				x,
				y,
				clampf(inside * 6.0, 0.0, 1.0),
				depth * clampf(inside * 2.0, 0.3, 1.0)
			)


## A stroke from [param from] to [param to], [param radius] wide, [param depth] thick.
static func _capsule(
	cover: PackedFloat32Array,
	thick: PackedFloat32Array,
	from: Vector2,
	to: Vector2,
	radius: float,
	depth: float
) -> void:
	var low: Vector2 = (
		Vector2(minf(from.x, to.x), minf(from.y, to.y)) - Vector2.ONE * (radius + 1.0)
	)
	var high: Vector2 = (
		Vector2(maxf(from.x, to.x), maxf(from.y, to.y)) + Vector2.ONE * (radius + 1.0)
	)
	for y in range(maxi(0, int(low.y)), mini(CELL, int(high.y) + 1)):
		for x in range(maxi(0, int(low.x)), mini(CELL, int(high.x) + 1)):
			var point: Vector2 = Vector2(x, y)
			var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(point, from, to)
			var inside: float = 1.0 - point.distance_to(nearest) / maxf(radius, 0.5)
			if inside <= 0.0:
				continue
			_mark(cover, thick, x, y, clampf(inside * 3.0, 0.0, 1.0), depth * inside)


static func _mark(
	cover: PackedFloat32Array, thick: PackedFloat32Array, x: int, y: int, a: float, t: float
) -> void:
	if x < MARGIN or y < MARGIN or x >= CELL - MARGIN or y >= CELL - MARGIN:
		return
	var at: int = y * CELL + x
	cover[at] = maxf(cover[at], a)
	thick[at] = maxf(thick[at], t)
