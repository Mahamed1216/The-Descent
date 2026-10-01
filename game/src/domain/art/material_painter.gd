class_name MaterialPainter
extends RefCounted
## Paints the surfaces of the 3D floor: flagstones, wall blocks, the tops of walls,
## planks, iron and the rock at the bottom of a pit, and what the furniture standing on it
## is made of: carved stone, clay and candle wax.
##
## Each is three textures: the colour of the surface, which way each point of it faces,
## and how rough it is. The relief does most of the work. A flagstone is a plateau with a
## worn bevel down into its joint, a torch catches the bevel on the side facing it, and
## the far side falls into shadow; that raking light is where the depth in the concept art
## comes from. Colour is kept cold and dark so the light supplies the warmth, as decision
## 0016 settled for the painted tiles.
##
## Everything tiles. Stones are laid in courses that wrap round both edges, and noise is
## taken from seamless images, so a surface repeats without a seam. Everything comes from
## the seed, so the same seed paints the same stone.

## Metres of surface one repeat of each material covers.
const METRES: Dictionary = {
	&"flagstone": 8.0,
	&"wall": 4.0,
	&"wall_top": 4.0,
	&"planks": 2.0,
	&"iron": 1.0,
	&"rock": 4.0,
	&"carved": 2.0,
	&"clay": 1.0,
	&"wax": 0.5,
	&"cloth": 0.5,
}

## Pixels across each material's textures.
const SIZES: Dictionary = {
	&"flagstone": 1024,
	&"wall": 512,
	&"wall_top": 512,
	&"planks": 256,
	&"iron": 128,
	&"rock": 256,
	&"carved": 256,
	&"clay": 256,
	&"wax": 128,
	&"cloth": 256,
}

## How far the surface of a stone rises out of its joint, in metres.
const STONE_RISE: float = 0.02


## The three textures of one material.
class Painted:
	extends RefCounted

	var albedo: Image = null
	var normal: Image = null
	var roughness: Image = null


## One course of stones: where it starts and how tall it is, in texels, where its first
## joint falls along the row, and every stone's width after that, which together fill the
## row exactly.
class Course:
	extends RefCounted

	var top: float = 0.0
	var height: float = 0.0
	var phase: float = 0.0
	var starts: PackedFloat32Array = PackedFloat32Array()
	var widths: PackedFloat32Array = PackedFloat32Array()


## How a surface of stones in courses is laid and coloured.
class Masonry:
	extends RefCounted

	## Course heights and stone widths, in metres.
	var course: Vector2 = Vector2(0.5, 0.9)
	var width: Vector2 = Vector2(0.6, 1.2)
	## Half the joint, and the bevel from joint up to face, in metres.
	var joint: float = 0.025
	var bevel: float = 0.07
	## The stone colours stones are chosen between, and how far each strays from them.
	var colours: Array[Color] = []
	var spread: float = 0.06
	var joint_colour: Color = Color(0.06, 0.06, 0.065)
	## Share of stones cracked across, and share gone altogether, leaving rubble.
	var cracked: float = 0.18
	var missing: float = 0.0
	## How round a stone's corners are worn, in metres, from least to most.
	var rounding: Vector2 = Vector2(0.02, 0.06)
	## Share of the surface worn smooth and damp enough to shine.
	var damp: float = 0.25
	## How strongly the edges wander, in metres.
	var wander: float = 0.03


## Paints [param kind] from [param seed_value]. Kinds are the keys of [constant METRES].
static func paint(kind: StringName, seed_value: int = 1) -> Painted:
	var size: int = SIZES.get(kind, 256)
	var metres: float = METRES.get(kind, 4.0)
	var rng: DeterministicRng = DeterministicRng.new(seed_value).derive(String(kind))
	match kind:
		&"flagstone":
			return _stones(size, metres, _flagstones(), rng)
		&"wall":
			return _stones(size, metres, _wall_blocks(), rng)
		&"wall_top":
			return _stones(size, metres, _wall_tops(), rng)
		&"planks":
			return _planks(size, metres, rng)
		&"iron":
			return _iron(size, metres, rng)
		&"carved":
			return _carved(size, metres, rng)
		&"clay":
			return _clay(size, metres, rng)
		&"wax":
			return _wax(size, metres, rng)
		&"cloth":
			return _cloth(size, metres, rng)
		_:
			return _rock(size, metres, rng)


## The floor: squarish slabs of cold grey stone worn round at the corners, a few cracked,
## the odd one gone to rubble, and some worn damp enough to shine.
static func _flagstones() -> Masonry:
	var laid: Masonry = Masonry.new()
	laid.course = Vector2(0.6, 1.1)
	laid.width = Vector2(0.6, 1.3)
	laid.joint = 0.035
	laid.bevel = 0.1
	laid.colours = [
		Color(0.46, 0.45, 0.44),
		Color(0.36, 0.36, 0.37),
		Color(0.30, 0.32, 0.37),
		Color(0.40, 0.35, 0.30),
		Color(0.22, 0.22, 0.23),
	]
	laid.spread = 0.07
	laid.cracked = 0.25
	laid.missing = 0.03
	laid.rounding = Vector2(0.03, 0.11)
	laid.damp = 0.3
	laid.wander = 0.035
	return laid


## Walls: long dressed blocks in level courses, darker and bluer than the floor.
static func _wall_blocks() -> Masonry:
	var laid: Masonry = Masonry.new()
	laid.course = Vector2(0.5, 0.7)
	laid.width = Vector2(0.9, 1.7)
	laid.joint = 0.02
	laid.bevel = 0.05
	laid.colours = [
		Color(0.27, 0.27, 0.30),
		Color(0.24, 0.25, 0.28),
		Color(0.30, 0.28, 0.27),
	]
	laid.spread = 0.05
	laid.cracked = 0.1
	laid.damp = 0.2
	laid.wander = 0.015
	return laid


## The tops of walls, seen from above: rough capping stones, darker again.
static func _wall_tops() -> Masonry:
	var laid: Masonry = Masonry.new()
	laid.course = Vector2(0.35, 0.6)
	laid.width = Vector2(0.35, 0.8)
	laid.joint = 0.02
	laid.bevel = 0.06
	laid.colours = [Color(0.20, 0.20, 0.22), Color(0.23, 0.22, 0.22), Color(0.18, 0.19, 0.21)]
	laid.cracked = 0.3
	laid.damp = 0.1
	laid.wander = 0.04
	return laid


## Stones in courses, as [param laid] describes, [param size] texels across
## [param metres] metres.
static func _stones(size: int, metres: float, laid: Masonry, rng: DeterministicRng) -> Painted:
	var per_metre: float = float(size) / metres
	var courses: Array[Course] = _lay_courses(size, per_metre, laid, rng)
	var row_of: PackedInt32Array = _row_lookup(courses, size)

	var warp_x: PackedFloat32Array = _noise(size, rng, metres * 2.5, 2)
	var warp_y: PackedFloat32Array = _noise(size, rng, metres * 2.5, 2)
	var mottle: PackedFloat32Array = _noise(size, rng, metres * 1.6, 4)
	var grain: PackedFloat32Array = _noise(size, rng, metres * 9.0, 3)
	var chips: PackedFloat32Array = _noise(size, rng, metres * 6.0, 3)
	var grime: PackedFloat32Array = _noise(size, rng, metres * 0.5, 3)
	var wet: PackedFloat32Array = _noise(size, rng, metres * 0.6, 2)

	# Every stone's own colour, tilt and crack, drawn up front so a stone looks the same
	# wherever in it a pixel falls.
	var stones: Array[Dictionary] = []
	for course in courses:
		for index in course.widths.size():
			stones.append(_stone_traits(laid, rng, course, index))
	var first_stone: PackedInt32Array = PackedInt32Array()
	var counted: int = 0
	for course in courses:
		first_stone.append(counted)
		counted += course.widths.size()

	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)

	var joint: float = laid.joint * per_metre
	var bevel: float = laid.bevel * per_metre
	var wander: float = laid.wander * per_metre
	var span: float = float(size)
	for y in size:
		for x in size:
			var at: int = y * size + x
			var px: float = fposmod(float(x) + (warp_x[at] - 0.5) * 2.0 * wander, span)
			var py: float = fposmod(float(y) + (warp_y[at] - 0.5) * 2.0 * wander, span)
			var row: int = row_of[int(py) % size]
			var course: Course = courses[row]
			var along: float = fposmod(px - course.phase, span)
			var stone: int = _stone_at(course, along)
			var traits: Dictionary = stones[first_stone[row] + stone]
			var local: Vector2 = Vector2(along - course.starts[stone], py - course.top)
			var extent: Vector2 = Vector2(course.widths[stone], course.height)
			var edge: float = _inside_rounded(local, extent, float(traits["round"]) * per_metre)
			# Chipped edges: the bevel starts early wherever the chip noise is high.
			edge -= maxf(0.0, chips[at] - 0.6) * bevel * 1.6

			var height: float = 0.0
			var colour: Color = laid.joint_colour
			var roughness: float = 0.95
			if traits["missing"] and edge > 0.0:
				# A stone gone, and the hole it left half full of grit.
				height = -STONE_RISE * 0.4 + grain[at] * STONE_RISE * 0.6
				colour = Color(0.12, 0.11, 0.1).lerp(Color(0.2, 0.18, 0.16), grain[at])
			elif edge > joint:
				var inside: float = edge - joint
				# A worn arris at the edge, and a broad rounding across the whole face, so
				# a light rolls over a stone rather than stopping at its rim.
				var rise: float = smoothstep(0.0, bevel * 0.5, inside)
				var pillow: float = smoothstep(0.0, bevel * 3.0, inside)
				var tilt: Vector2 = traits["tilt"]
				height = (
					STONE_RISE * (0.3 + 0.35 * rise + 0.35 * pillow)
					+ float(traits["lift"])
					+ tilt.dot(local / extent - Vector2(0.5, 0.5)) * 0.004
					+ (grain[at] - 0.5) * 0.004
					+ (mottle[at] - 0.5) * 0.003
				)
				var base: Color = traits["colour"]
				var shade: float = 0.82 + mottle[at] * 0.28 + (grain[at] - 0.5) * 0.12
				# Grime settles into the worn edge and into low patches.
				shade *= lerpf(0.72, 1.0, rise) * lerpf(0.78, 1.0, grime[at])
				colour = Color(base.r * shade, base.g * shade, base.b * shade)
				roughness = 0.74 + grain[at] * 0.16
				var crack: float = _crack_depth(traits, local)
				if crack > 0.0:
					height -= crack * STONE_RISE * 0.8
					colour = colour.lerp(laid.joint_colour, crack * 0.85)
					roughness = lerpf(roughness, 0.95, crack)
				var dampness: float = smoothstep(1.0 - laid.damp, 1.0, wet[at])
				if dampness > 0.0:
					colour = colour.darkened(0.18 * dampness)
					roughness = lerpf(roughness, 0.32, dampness)
			else:
				height = (grain[at] - 0.5) * 0.002
				colour = laid.joint_colour.lerp(Color(0.1, 0.09, 0.08), grime[at] * 0.5)
			heights[at] = height
			_put(albedo, at, colour)
			_put(rough, at, Color(roughness, roughness, roughness))

	return _finish(size, albedo, rough, heights, metres, 1.0)


## Rows of stones filling [param size] texels exactly, top to bottom, each filled with
## stones end to end, starting at a phase of its own so joints never line up.
static func _lay_courses(
	size: int, per_metre: float, laid: Masonry, rng: DeterministicRng
) -> Array[Course]:
	var courses: Array[Course] = []
	var span: float = float(size)
	var top: float = 0.0
	while top < span - 0.5:
		var height: float = rng.next_float(laid.course.x, laid.course.y) * per_metre
		# A last course too thin to be a stone joins the one before it.
		if span - (top + height) < laid.course.x * per_metre * 0.5:
			height = span - top
		var course: Course = Course.new()
		course.top = top
		course.height = height
		course.phase = rng.next_float(0.0, span)
		var along: float = 0.0
		while along < span - 0.5:
			var width: float = rng.next_float(laid.width.x, laid.width.y) * per_metre
			if span - (along + width) < laid.width.x * per_metre * 0.5:
				width = span - along
			course.starts.append(along)
			course.widths.append(width)
			along += width
		courses.append(course)
		top += height
	return courses


## Which course each row of texels falls in.
static func _row_lookup(courses: Array[Course], size: int) -> PackedInt32Array:
	var lookup: PackedInt32Array = PackedInt32Array()
	lookup.resize(size)
	var row: int = 0
	for y in size:
		while row < courses.size() - 1 and float(y) >= courses[row].top + courses[row].height:
			row += 1
		lookup[y] = row
	return lookup


## Which stone of [param course] a point [param along] its row falls in.
static func _stone_at(course: Course, along: float) -> int:
	var low: int = 0
	var high: int = course.starts.size() - 1
	while low < high:
		var middle: int = (low + high + 1) / 2
		if course.starts[middle] <= along:
			low = middle
		else:
			high = middle - 1
	return low


## A stone's own colour and tilt, and the crack across it if it has one: two points in
## its own texels, and how wide the crack is.
static func _stone_traits(
	laid: Masonry, rng: DeterministicRng, course: Course, index: int
) -> Dictionary:
	var base: Color = laid.colours[rng.next_int(0, laid.colours.size() - 1)]
	var stray: float = rng.next_float(-laid.spread, laid.spread)
	var colour: Color = Color(
		clampf(base.r + stray + rng.next_float(-0.015, 0.015), 0.0, 1.0),
		clampf(base.g + stray, 0.0, 1.0),
		clampf(base.b + stray + rng.next_float(-0.015, 0.015), 0.0, 1.0)
	)
	var traits: Dictionary = {
		"colour": colour,
		"tilt": Vector2(rng.next_float(-1.0, 1.0), rng.next_float(-1.0, 1.0)),
		# Some stones have sunk a little and some stand proud.
		"lift": rng.next_float(-0.004, 0.004),
		"round": rng.next_float(laid.rounding.x, laid.rounding.y),
		"missing": rng.chance(laid.missing),
		"crack": false,
	}
	if rng.chance(laid.cracked):
		var extent: Vector2 = Vector2(course.widths[index], course.height)
		traits["crack"] = true
		traits["from"] = Vector2(rng.next_float(0.0, extent.x), 0.0)
		traits["to"] = Vector2(rng.next_float(0.0, extent.x), extent.y)
		traits["bend"] = Vector2(rng.next_float(0.2, 0.8) * extent.x, extent.y * 0.5)
		traits["width"] = rng.next_float(1.2, 2.4)
	return traits


## How deep the crack across a stone is at [param local], from 0 off it to 1 in it.
static func _crack_depth(traits: Dictionary, local: Vector2) -> float:
	if not traits["crack"]:
		return 0.0
	var width: float = traits["width"]
	var bend: Vector2 = traits["bend"]
	var near: float = minf(
		_distance_to_segment(local, traits["from"], bend),
		_distance_to_segment(local, bend, traits["to"])
	)
	return clampf(1.0 - near / width, 0.0, 1.0)


## How far [param local] lies inside a stone [param extent] across with corners worn
## round by [param radius], all in texels; negative outside it.
static func _inside_rounded(local: Vector2, extent: Vector2, radius: float) -> float:
	var half: Vector2 = extent * 0.5
	var worn: float = minf(radius, minf(half.x, half.y))
	var beyond: Vector2 = (local - half).abs() - (half - Vector2(worn, worn))
	var outside: float = (
		Vector2(maxf(beyond.x, 0.0), maxf(beyond.y, 0.0)).length()
		+ minf(maxf(beyond.x, beyond.y), 0.0)
		- worn
	)
	return -outside


static func _distance_to_segment(point: Vector2, from: Vector2, to: Vector2) -> float:
	var along: Vector2 = to - from
	var length_squared: float = along.length_squared()
	if length_squared < 0.0001:
		return point.distance_to(from)
	var share: float = clampf((point - from).dot(along) / length_squared, 0.0, 1.0)
	return point.distance_to(from + along * share)


## Upright boards with grain running along them and dark gaps between, for doors,
## bridges and crates.
static func _planks(size: int, metres: float, rng: DeterministicRng) -> Painted:
	var per_metre: float = float(size) / metres
	var board: float = 0.22 * per_metre
	var gap: float = 0.012 * per_metre
	var boards: int = maxi(1, roundi(float(size) / board))
	board = float(size) / float(boards)
	var shades: PackedFloat32Array = PackedFloat32Array()
	for index in boards:
		shades.append(rng.next_float(0.8, 1.15))

	var streaks: PackedFloat32Array = _stretched_noise(size, rng, Vector2(metres * 14.0, metres))
	var knots: PackedFloat32Array = _noise(size, rng, metres * 5.0, 2)
	var wear: PackedFloat32Array = _noise(size, rng, metres * 1.2, 3)

	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)
	var wood: Color = Color(0.25, 0.16, 0.10)
	for y in size:
		for x in size:
			var at: int = y * size + x
			var index: int = mini(boards - 1, int(float(x) / board))
			var across: float = float(x) - float(index) * board
			var edge: float = minf(across, board - across)
			var height: float = 0.0
			var colour: Color = Color(0.04, 0.03, 0.025)
			var roughness: float = 0.95
			if edge > gap:
				var rise: float = smoothstep(0.0, gap * 3.0, edge - gap)
				var grain_line: float = streaks[at]
				height = 0.006 * rise + (grain_line - 0.5) * 0.0015
				var shade: float = shades[index] * (0.72 + grain_line * 0.45)
				shade *= lerpf(0.7, 1.0, rise) * lerpf(0.8, 1.05, wear[at])
				if knots[at] > 0.8:
					shade *= 0.6
				colour = Color(wood.r * shade, wood.g * shade, wood.b * shade)
				roughness = 0.7 + grain_line * 0.2
			heights[at] = height
			_put(albedo, at, colour)
			_put(rough, at, Color(roughness, roughness, roughness))
	return _finish(size, albedo, rough, heights, metres, 1.0)


## Dark iron, pitted and rusted at the edges of its patches.
static func _iron(size: int, metres: float, rng: DeterministicRng) -> Painted:
	var pits: PackedFloat32Array = _noise(size, rng, metres * 10.0, 3)
	var rust: PackedFloat32Array = _noise(size, rng, metres * 2.5, 4)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)
	for at in size * size:
		var rusted: float = smoothstep(0.55, 0.8, rust[at])
		var colour: Color = Color(0.13, 0.13, 0.14).lerp(Color(0.32, 0.16, 0.08), rusted)
		colour = colour.darkened(maxf(0.0, pits[at] - 0.6))
		heights[at] = (pits[at] - 0.5) * 0.0012 - rusted * 0.0006
		_put(albedo, at, colour)
		var roughness: float = lerpf(0.42 + pits[at] * 0.2, 0.9, rusted)
		_put(rough, at, Color(roughness, roughness, roughness))
	return _finish(size, albedo, rough, heights, metres, 1.0)


## Broken rock for the walls and floor of a pit.
static func _rock(size: int, metres: float, rng: DeterministicRng) -> Painted:
	var lumps: PackedFloat32Array = _noise(size, rng, metres * 2.0, 5)
	var fine: PackedFloat32Array = _noise(size, rng, metres * 8.0, 3)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)
	for at in size * size:
		var shade: float = 0.6 + lumps[at] * 0.5 + (fine[at] - 0.5) * 0.2
		_put(albedo, at, Color(0.13 * shade, 0.12 * shade, 0.12 * shade))
		heights[at] = lumps[at] * 0.05 + fine[at] * 0.008
		_put(rough, at, Color(0.92, 0.92, 0.92))
	return _finish(size, albedo, rough, heights, metres, 1.0)


## Dressed stone for coffins, tombs and statues: paler than the walls, worked smooth,
## mottled where the stone varies, and scored with fine tool marks.
static func _carved(size: int, metres: float, rng: DeterministicRng) -> Painted:
	var mottle: PackedFloat32Array = _noise(size, rng, metres * 2.5, 4)
	var grain: PackedFloat32Array = _noise(size, rng, metres * 24.0, 2)
	var marks: PackedFloat32Array = _stretched_noise(
		size, rng, Vector2(metres * 30.0, metres * 2.0)
	)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)
	for at in size * size:
		var shade: float = 0.82 + (mottle[at] - 0.5) * 0.35 + (grain[at] - 0.5) * 0.12
		shade -= smoothstep(0.62, 0.8, marks[at]) * 0.08
		_put(albedo, at, Color(0.46 * shade, 0.45 * shade, 0.44 * shade))
		heights[at] = (grain[at] - 0.5) * 0.0012 - smoothstep(0.62, 0.8, marks[at]) * 0.0008
		var roughness: float = 0.78 + grain[at] * 0.14
		_put(rough, at, Color(roughness, roughness, roughness))
	return _finish(size, albedo, rough, heights, metres, 1.0)


## Fired clay: warm terracotta, flecked, faintly ringed where it was thrown on the wheel.
## Turned shapes lay their texture up their profile, so the rings run round the pot.
static func _clay(size: int, metres: float, rng: DeterministicRng) -> Painted:
	var mottle: PackedFloat32Array = _noise(size, rng, metres * 4.0, 3)
	var flecks: PackedFloat32Array = _noise(size, rng, metres * 60.0, 1)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)
	var rings: float = 26.0
	for y in size:
		var ring: float = sin(float(y) / float(size) * TAU * rings)
		for x in size:
			var at: int = y * size + x
			var shade: float = 0.85 + (mottle[at] - 0.5) * 0.3 + ring * 0.025
			if flecks[at] > 0.78:
				shade *= 0.72
			_put(albedo, at, Color(0.42 * shade, 0.2 * shade, 0.11 * shade))
			heights[at] = ring * 0.0007 + (flecks[at] - 0.5) * 0.0003
			var roughness: float = 0.8 + mottle[at] * 0.12
			_put(rough, at, Color(roughness, roughness, roughness))
	return _finish(size, albedo, rough, heights, metres, 1.0)


## Candle wax: a pale, slightly waxy cream, smooth, with softer runs down it.
static func _wax(size: int, metres: float, rng: DeterministicRng) -> Painted:
	var runs: PackedFloat32Array = _stretched_noise(size, rng, Vector2(metres * 12.0, metres))
	var soft: PackedFloat32Array = _noise(size, rng, metres * 3.0, 2)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)
	for at in size * size:
		var shade: float = 0.9 + (soft[at] - 0.5) * 0.12 + (runs[at] - 0.5) * 0.1
		_put(albedo, at, Color(0.76 * shade, 0.7 * shade, 0.56 * shade))
		heights[at] = (runs[at] - 0.5) * 0.0015
		var roughness: float = 0.42 + soft[at] * 0.15
		_put(rough, at, Color(roughness, roughness, roughness))
	return _finish(size, albedo, rough, heights, metres, 1.0)


## Coarse woven cloth for banners and wrappings: undyed, so the tint it is drawn with is its
## colour, with the over and under of its threads raised and its weave faded in patches.
static func _cloth(size: int, metres: float, rng: DeterministicRng) -> Painted:
	var fade: PackedFloat32Array = _noise(size, rng, metres * 6.0, 3)
	var grime: PackedFloat32Array = _noise(size, rng, metres * 2.0, 2)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	var albedo: PackedByteArray = PackedByteArray()
	albedo.resize(size * size * 4)
	var rough: PackedByteArray = PackedByteArray()
	rough.resize(size * size * 4)
	# Threads per texture, a whole number so the weave tiles.
	var threads: float = 64.0
	for y in size:
		var across: float = float(y) / float(size) * threads
		for x in size:
			var at: int = y * size + x
			var along: float = float(x) / float(size) * threads
			var warp: float = 0.5 + 0.5 * sin(along * TAU)
			var weft: float = 0.5 + 0.5 * sin(across * TAU)
			# Over and under: which thread is on top swaps every crossing.
			var over: bool = (int(along) + int(across)) % 2 == 0
			var thread: float = warp if over else weft
			var shade: float = 0.78 + thread * 0.18 - (grime[at] - 0.5) * 0.25 + fade[at] * 0.08
			_put(albedo, at, Color(0.62 * shade, 0.58 * shade, 0.53 * shade))
			heights[at] = thread * 0.0006
			var roughness: float = 0.9 + fade[at] * 0.08
			_put(rough, at, Color(roughness, roughness, roughness))
	return _finish(size, albedo, rough, heights, metres, 1.0)


## The three textures from their pixels, with the normals worked out from
## [param heights], in metres over a surface [param metres] across.
static func _finish(
	size: int,
	albedo: PackedByteArray,
	rough: PackedByteArray,
	heights: PackedFloat32Array,
	metres: float,
	strength: float
) -> Painted:
	var painted: Painted = Painted.new()
	painted.albedo = Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, albedo)
	painted.roughness = Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, rough)
	painted.normal = normal_map(heights, size, metres / float(size), strength)
	return painted


## A normal map for [param heights], a square field [param size] across whose texels are
## [param texel] metres apart, wrapping at its edges.
##
## Written the way Godot reads a normal map in 3D: red towards the right of the texture,
## green towards its top.
static func normal_map(
	heights: PackedFloat32Array, size: int, texel: float, strength: float = 1.0
) -> Image:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size * size * 4)
	var scale: float = strength / (8.0 * texel)
	for y in size:
		var up: int = ((y - 1 + size) % size) * size
		var row: int = y * size
		var down: int = ((y + 1) % size) * size
		for x in size:
			var left: int = (x - 1 + size) % size
			var right: int = (x + 1) % size
			var east: float = (
				heights[up + right] + 2.0 * heights[row + right] + heights[down + right]
			)
			var west: float = heights[up + left] + 2.0 * heights[row + left] + heights[down + left]
			var south: float = (
				heights[down + left] + 2.0 * heights[down + x] + heights[down + right]
			)
			var north: float = heights[up + left] + 2.0 * heights[up + x] + heights[up + right]
			# Rising to the right tips the surface left; rising down the texture tips it up.
			var normal: Vector3 = (
				Vector3(-(east - west) * scale, (south - north) * scale, 1.0).normalized()
			)
			var at: int = (row + x) * 4
			bytes[at] = roundi((normal.x * 0.5 + 0.5) * 255.0)
			bytes[at + 1] = roundi((normal.y * 0.5 + 0.5) * 255.0)
			bytes[at + 2] = roundi((normal.z * 0.5 + 0.5) * 255.0)
			bytes[at + 3] = 255
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes)


## Seamless noise from 0 to 1, [param size] texels across, with about [param features]
## blobs across the whole image, summed over [param octaves].
static func _noise(
	size: int, rng: DeterministicRng, features: float, octaves: int
) -> PackedFloat32Array:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = rng.next_int(0, 1_000_000)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = maxf(features, 0.5) / float(size)
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	var image: Image = noise.get_seamless_image(size, size, false, false, 0.1, true)
	return _channel(image)


## Seamless noise stretched along the texture's height, for wood grain: [param features]
## gives about how many streaks there are across it and along it.
##
## Made as round noise in an image squashed to that proportion, then stretched back to
## square, which draws every blob out into a streak.
static func _stretched_noise(
	size: int, rng: DeterministicRng, features: Vector2
) -> PackedFloat32Array:
	var tall: int = maxi(8, roundi(float(size) * features.y / maxf(features.x, 0.01)))
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = rng.next_int(0, 1_000_000)
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = maxf(features.x, 0.5) / float(size)
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	var image: Image = noise.get_seamless_image(size, tall, false, false, 0.1, true)
	image.resize(size, size, Image.INTERPOLATE_BILINEAR)
	return _channel(image)


## The first channel of [param image], one value from 0 to 1 per pixel.
static func _channel(image: Image) -> PackedFloat32Array:
	image.convert(Image.FORMAT_RF)
	return image.get_data().to_float32_array()


static func _put(bytes: PackedByteArray, at: int, colour: Color) -> void:
	var index: int = at * 4
	bytes[index] = clampi(roundi(colour.r * 255.0), 0, 255)
	bytes[index + 1] = clampi(roundi(colour.g * 255.0), 0, 255)
	bytes[index + 2] = clampi(roundi(colour.b * 255.0), 0, 255)
	bytes[index + 3] = 255
