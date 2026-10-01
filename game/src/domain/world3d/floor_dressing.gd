class_name FloorDressing
extends RefCounted
## Where the stains and the remains lie on a floor: blood splashed, pooled and dragged,
## grime and slime, and the bones of whoever never left.
##
## Nothing here is anything the game plays by. No stain hides a trap and no bone is loot:
## it is only what a floor looks like after the dead have been at it, which the painted
## tiles showed in 2D and the stone of the 3D floor did not. How much of it a room gets
## is the room template's own [member RoomDefinition.decal_density], and what kind is its
## [member RoomDefinition.stains], so a slaughterhouse is bloodier than a corridor and the
## Plague Warrens run green.
##
## Laid from the floor's seed, so the same seed always dresses the same floor, and only
## ever on open floor: never on a wall, in a pit or on a bridge.

## Fresh blood, old blood, grime and slime, before thickness darkens them.
const BLOOD: Color = Color(0.16, 0.012, 0.01)
const OLD_BLOOD: Color = Color(0.09, 0.03, 0.02)
const GRIME: Color = Color(0.09, 0.075, 0.06)
const SLIME: Color = Color(0.17, 0.26, 0.04)

## Stains laid for each square metre of floor, times the share of it the room says is
## stained.
const STAINS_PER_AREA: float = 0.7

## Patches of grime laid for each square metre of floor in every room, however clean:
## old floors are dirty, and dirt breaks up the repeat of the stone.
const GRIME_PER_AREA: float = 0.02

## How often each shape is laid, by [enum DecalPainter.Shape].
const SHAPE_WEIGHTS: Array[float] = [5.0, 1.5, 2.0, 1.5, 3.0]

## How wide each shape is laid, in metres: least and most, by [enum DecalPainter.Shape].
const SHAPE_SIZES: Array[Vector2] = [
	Vector2(1.1, 1.9), Vector2(1.3, 2.2), Vector2(1.6, 2.6), Vector2(1.2, 1.8), Vector2(1.6, 3.0)
]

## The painted remains a room may have lying in it, and how often each is chosen.
const REMAINS: Array[StringName] = [&"bones", &"skull_pile", &"skeleton"]
const REMAINS_WEIGHTS: Array[float] = [3.0, 1.0, 1.0]

## How many times a stain looks for open floor before it is given up.
const TRIES: int = 6


## One stain: where its middle lies in pixels on the plane, how wide it is in metres, how
## it is turned, which cell of the stain atlas it is, its colour, how wet it is and how
## strongly it shows.
class Stain:
	extends RefCounted

	var position: Vector2 = Vector2.ZERO
	var size: float = 1.0
	var angle: float = 0.0
	var cell: int = 0
	var colour: Color = Color.WHITE
	var wetness: float = 0.0
	var strength: float = 1.0


## Something dead, lying where it fell: which painted prop it is, where, and whether it is
## drawn mirrored.
class Remains:
	extends RefCounted

	var position: Vector2 = Vector2.ZERO
	var kind: StringName = &""
	var flip: bool = false


var stains: Array[Stain] = []
var remains: Array[Remains] = []


## The dressing of [param plan], whose rooms are built with [param config] and whose stone
## is [param shape].
static func lay(plan: FloorPlan, config: FloorConfig, shape: FloorShape) -> FloorDressing:
	var dressing: FloorDressing = FloorDressing.new()
	var grid: GroundGrid = GroundGrid.new(shape)
	var rng: DeterministicRng = DeterministicRng.new(plan.plan_seed).derive("dressing")
	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		var interior: Rect2 = RoomGeometry.interior(plan.cell_size, config.wall_thickness)
		interior.position += plan.cell_origin(room.cell)
		dressing._dress(room.definition, interior, grid, rng.derive("room:%d" % index))
	return dressing


func _dress(
	definition: RoomDefinition, interior: Rect2, grid: GroundGrid, rng: DeterministicRng
) -> void:
	var density: float = definition.decal_density
	var area: float = (
		interior.get_area() / (WorldSpace.PIXELS_PER_METRE * WorldSpace.PIXELS_PER_METRE)
	)
	var count: int = roundi(area * density * STAINS_PER_AREA)
	if density > 0.0:
		count += rng.next_int(0, 1)
	var grime: int = roundi(area * GRIME_PER_AREA)
	var slime: bool = definition.stains == TileLayout.Stains.SLIME_AND_BLOOD
	var weights: PackedFloat32Array = PackedFloat32Array(SHAPE_WEIGHTS)
	for number in count + grime:
		var own: DeterministicRng = rng.derive("stain:%d" % number)
		var shape: DecalPainter.Shape = own.pick_weighted_index(weights) as DecalPainter.Shape
		if number >= count:
			shape = DecalPainter.Shape.GRIME
		var sizes: Vector2 = SHAPE_SIZES[shape]
		var size: float = own.next_float(sizes.x, sizes.y)
		var at: Vector2 = _open_floor(interior, grid, size, own)
		if not at.is_finite():
			continue
		var stain: Stain = Stain.new()
		stain.position = at
		stain.size = size
		stain.angle = own.next_float(0.0, TAU)
		var cells: Array[int] = DecalPainter.cells_of(shape)
		stain.cell = cells[own.next_int(0, cells.size() - 1)]
		_colour(stain, shape, slime, own)
		stains.append(stain)

	# The dead: a quiet room perhaps a scatter of bones, a bloody one a body or three.
	var chance: float = clampf(density * 6.0, 0.25, 0.85)
	var kinds: PackedFloat32Array = PackedFloat32Array(REMAINS_WEIGHTS)
	for number in 3:
		if not rng.derive("remains:%d" % number).chance(chance / float(number + 1)):
			continue
		var own: DeterministicRng = rng.derive("remains_at:%d" % number)
		var at: Vector2 = _open_floor(interior, grid, 1.2, own)
		if not at.is_finite():
			continue
		var body: Remains = Remains.new()
		body.position = at
		body.kind = REMAINS[own.pick_weighted_index(kinds)]
		body.flip = own.chance(0.5)
		remains.append(body)


## A colour, wetness and strength for [param stain], a [param shape] in a room that runs
## with slime when [param slime].
static func _colour(
	stain: Stain, shape: DecalPainter.Shape, slime: bool, rng: DeterministicRng
) -> void:
	if shape == DecalPainter.Shape.GRIME:
		stain.colour = GRIME
		stain.wetness = 0.05
		stain.strength = rng.next_float(0.5, 0.8)
		return
	stain.strength = rng.next_float(0.75, 1.0)
	if slime and rng.chance(0.5):
		stain.colour = SLIME
		stain.wetness = rng.next_float(0.6, 0.9)
	elif rng.chance(0.35):
		stain.colour = OLD_BLOOD
		stain.wetness = rng.next_float(0.05, 0.25)
	else:
		stain.colour = BLOOD
		stain.wetness = rng.next_float(0.5, 1.0)


## Somewhere in [param interior] where a stain [param size] metres across lies wholly on
## open floor, or nowhere after [constant TRIES] looks.
static func _open_floor(
	interior: Rect2, grid: GroundGrid, size: float, rng: DeterministicRng
) -> Vector2:
	var reach: float = size * 0.35 * WorldSpace.PIXELS_PER_METRE
	for attempt in TRIES:
		var at: Vector2 = Vector2(
			rng.next_float(interior.position.x + reach, interior.end.x - reach),
			rng.next_float(interior.position.y + reach, interior.end.y - reach)
		)
		if is_open_floor(grid, at, reach):
			return at
	return Vector2.INF


## Whether the ground at [param at], and [param reach] pixels either way along both axes,
## is open floor.
static func is_open_floor(grid: GroundGrid, at: Vector2, reach: float) -> bool:
	for offset: Vector2 in [
		Vector2.ZERO,
		Vector2(reach, reach),
		Vector2(-reach, reach),
		Vector2(reach, -reach),
		Vector2(-reach, -reach),
	]:
		if grid.kind_at(grid.tile_at(at + offset)) != GroundGrid.Kind.FLOOR:
			return false
	return true
