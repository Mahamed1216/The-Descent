class_name RemainsModels
extends RefCounted
## What lies on the floor, as models: the bones and skulls of whoever never left, a whole
## skeleton on its back, rubble, a drain's grate, a runner of carpet, a spider's eggs and the
## cocoon of something it caught.
##
## Their pictures lie flat on the floor (a prop with no footprint is laid flat, see
## `FloorBuilder`), so each is built lying on y nought and centred on its anchor, the middle
## of the floor its picture covers, rather than standing on the front edge of a footprint as
## furniture does. Bone is the carved stone tinted ivory, as the skulls on a bone shelf are.

## Every kind built here.
const KINDS: Array[StringName] = [
	&"bones", &"skull_pile", &"skeleton", &"rubble", &"grate", &"runner", &"egg_cluster", &"cocoon"
]

const STONE: StringName = PropModels.STONE
const IRON: StringName = PropModels.IRON
## The walls' own stone, which is what rubble has fallen from.
const WALL: StringName = &"wall"
const WAX: StringName = PropModels.WAX
const CLOTH: StringName = &"cloth"

## Faded red wool, and the paler weave round its edge.
const WOOL: Color = Color(0.5, 0.16, 0.13)
const BORDER: Color = Color(0.72, 0.5, 0.3)
## Spider silk, and the eggs it is spun round.
const SILK: Color = Color(0.86, 0.85, 0.8)
const EGG: Color = Color(0.92, 0.88, 0.7)
## Stone broken from the walls: some of it darker, some paler.
const RUBBLE_TINTS: Array[Color] = [Color(0.85, 0.82, 0.78), Color(0.62, 0.6, 0.58)]

## How thick a thighbone is, in metres across its knuckle.
const BONE_RADIUS: float = 0.034


## Adds [param kind] to [param m].
static func build(kind: StringName, m: ModelMeshes.Builder) -> void:
	match kind:
		&"bones":
			_bones(m)
		&"skull_pile":
			_skull_pile(m)
		&"skeleton":
			_skeleton(m)
		&"rubble":
			_rubble(m)
		&"grate":
			_grate(m)
		&"runner":
			_runner(m)
		&"egg_cluster":
			_egg_cluster(m)
		&"cocoon":
			_cocoon(m)


## A long bone [param length] metres long lying on the floor through [param centre], turned
## [param yaw] radians from lying east and west, [param thick] times as thick as a thighbone.
static func bone(
	m: ModelMeshes.Builder, centre: Vector3, length: float, yaw: float, thick: float = 1.0
) -> void:
	var r: float = BONE_RADIUS * thick
	var profile: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(r * 0.8, 0.004),
			Vector2(r, r * 0.9),
			Vector2(r * 0.6, r * 2.2),
			Vector2(r * 0.55, length * 0.5),
			Vector2(r * 0.6, length - r * 2.2),
			Vector2(r, length - r * 0.9),
			Vector2(r * 0.8, length - 0.004),
			Vector2(0.0, length),
		]
	)
	var lying: Transform3D = ModelMeshes.at(
		Vector3(centre.x, centre.y + r, centre.z), Vector3(0.0, yaw, PI * 0.5)
	)
	m.lathe(STONE, profile, lying * _at(0.0, -length * 0.5, 0.0), 8, PropModels.IVORY)


## An egg's or a cocoon's outline, [param length] long and [param radius] at its widest, from
## one end to the other.
static func ovoid(length: float, radius: float, steps: int = 8) -> PackedVector2Array:
	var profile: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
	for step in range(1, steps):
		var turn: float = PI * float(step) / float(steps)
		profile.append(Vector2(sin(turn) * radius, (1.0 - cos(turn)) * 0.5 * length))
	profile.append(Vector2(0.0, length))
	return profile


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## A scatter of long bones round a skull, as the dead come apart.
static func _bones(m: ModelMeshes.Builder) -> void:
	bone(m, Vector3(-0.16, 0.0, 0.04), 0.46, 0.3)
	bone(m, Vector3(0.14, 0.0, -0.1), 0.4, -0.5)
	bone(m, Vector3(0.24, 0.0, 0.16), 0.3, 1.2, 0.8)
	bone(m, Vector3(-0.3, 0.0, -0.14), 0.26, 2.1, 0.7)
	bone(m, Vector3(0.02, 0.0, 0.2), 0.22, -1.4, 0.6)
	FurnitureModels.skull(m, Vector3(0.36, 0.0, -0.02), 0.15, -0.6)


## Skulls heaped three and two, with long bones under them.
static func _skull_pile(m: ModelMeshes.Builder) -> void:
	bone(m, Vector3(0.0, 0.0, -0.12), 0.5, 0.1)
	bone(m, Vector3(0.05, 0.0, 0.1), 0.44, -0.25, 0.9)
	for index in 3:
		var x: float = -0.2 + 0.2 * float(index)
		FurnitureModels.skull(
			m, Vector3(x, 0.0, 0.02 * float(index)), 0.17, (float(index) - 1.0) * 0.4
		)
	for index in 2:
		var x: float = -0.1 + 0.2 * float(index)
		FurnitureModels.skull(m, Vector3(x, 0.12, -0.03), 0.16, (float(index) - 0.5) * 0.7)


## A whole skeleton on its back, head to the west: skull, spine and ribs, pelvis, arms by its
## sides and legs out straight.
static func _skeleton(m: ModelMeshes.Builder) -> void:
	FurnitureModels.skull(m, Vector3(-0.8, 0.0, 0.0), 0.17, 0.0)
	for index in 10:
		var x: float = -0.66 + 0.064 * float(index)
		m.box(STONE, Vector3(0.045, 0.04, 0.05), _at(x, 0.02, 0.0), PropModels.IVORY)
	for index in 5:
		var x: float = -0.6 + 0.07 * float(index)
		var reach: float = 0.2 - 0.015 * float(index)
		for side in [-1.0, 1.0]:
			m.box(
				STONE,
				Vector3(0.022, 0.02, reach),
				_at(x, 0.06, side * reach * 0.45, Vector3(-side * 0.55, 0.0, 0.0)),
				PropModels.IVORY
			)
	m.box(STONE, Vector3(0.24, 0.02, 0.04), _at(-0.48, 0.13, 0.0), PropModels.IVORY)
	m.box(STONE, Vector3(0.14, 0.05, 0.3), _at(0.02, 0.025, 0.0), PropModels.IVORY)
	for side in [-1.0, 1.0]:
		bone(m, Vector3(-0.47, 0.0, side * 0.22), 0.28, side * 0.08, 0.7)
		bone(m, Vector3(-0.22, 0.0, side * 0.25), 0.24, side * 0.05, 0.55)
		m.box(STONE, Vector3(0.08, 0.025, 0.06), _at(-0.06, 0.0125, side * 0.26), PropModels.IVORY)
		bone(m, Vector3(0.3, 0.0, side * 0.1), 0.44, side * 0.03)
		bone(m, Vector3(0.72, 0.0, side * 0.11), 0.38, 0.0, 0.8)
		m.box(STONE, Vector3(0.1, 0.03, 0.07), _at(0.96, 0.015, side * 0.12), PropModels.IVORY)


## Stone fallen from a wall: blocks and chips of it, some on others.
static func _rubble(m: ModelMeshes.Builder) -> void:
	var stones: Array = [
		[Vector3(-0.38, 0.11, 0.02), Vector3(0.32, 0.22, 0.26), Vector3(0.1, 0.4, 0.05)],
		[Vector3(0.05, 0.09, -0.1), Vector3(0.28, 0.18, 0.3), Vector3(-0.08, -0.3, 0.1)],
		[Vector3(0.42, 0.07, 0.08), Vector3(0.24, 0.14, 0.2), Vector3(0.0, 0.9, -0.06)],
		[Vector3(-0.12, 0.26, -0.04), Vector3(0.2, 0.14, 0.18), Vector3(0.3, 0.2, 0.25)],
		[Vector3(0.2, 0.05, 0.22), Vector3(0.14, 0.1, 0.12), Vector3(0.0, 0.5, 0.2)],
		[Vector3(-0.2, 0.04, 0.24), Vector3(0.12, 0.08, 0.1), Vector3(0.1, -0.7, 0.0)],
		[Vector3(0.62, 0.035, -0.14), Vector3(0.1, 0.07, 0.09), Vector3(0.0, 0.3, 0.1)],
		[Vector3(-0.62, 0.03, -0.16), Vector3(0.09, 0.06, 0.08), Vector3(0.2, 1.1, 0.0)],
	]
	for index in stones.size():
		var stone: Array = stones[index]
		m.box(
			WALL,
			stone[1],
			_at(stone[0].x, stone[0].y, stone[0].z, stone[2]),
			RUBBLE_TINTS[index % RUBBLE_TINTS.size()]
		)


## A drain's grate: an iron frame barred both ways over the dark it drains into.
static func _grate(m: ModelMeshes.Builder) -> void:
	var size: float = 1.4
	var bar: float = 0.035
	m.box(STONE, Vector3(size - 0.06, 0.006, size - 0.06), _at(0.0, 0.003, 0.0), PropModels.HOLLOW)
	for side in [-1.0, 1.0]:
		m.box(
			IRON,
			Vector3(size, 0.04, 0.07),
			_at(0.0, 0.02, side * (size - 0.07) * 0.5),
			PropModels.SOOT
		)
		m.box(
			IRON,
			Vector3(0.07, 0.04, size - 0.14),
			_at(side * (size - 0.07) * 0.5, 0.02, 0.0),
			PropModels.SOOT
		)
	for index in 7:
		var across: float = -0.54 + 0.18 * float(index)
		m.box(IRON, Vector3(bar, 0.03, size - 0.1), _at(across, 0.015, 0.0), PropModels.SOOT)
		m.box(IRON, Vector3(size - 0.1, 0.02, bar), _at(0.0, 0.03, across), PropModels.SOOT)


## A long runner of faded wool laid along a hall, its edge woven paler and its ends fringed.
static func _runner(m: ModelMeshes.Builder) -> void:
	var width: float = 1.5
	var length: float = 5.4
	m.box(CLOTH, Vector3(width, 0.012, length), _at(0.0, 0.006, 0.0), WOOL)
	for side in [-1.0, 1.0]:
		m.box(
			CLOTH,
			Vector3(0.09, 0.004, length - 0.1),
			_at(side * (width * 0.5 - 0.1), 0.014, 0.0),
			BORDER
		)
		m.box(
			CLOTH,
			Vector3(width - 0.29, 0.004, 0.09),
			_at(0.0, 0.014, side * (length * 0.5 - 0.1)),
			BORDER
		)
		for index in 24:
			var x: float = -width * 0.5 + 0.04 + (width - 0.08) * float(index) / 23.0
			m.box(
				CLOTH,
				Vector3(0.025, 0.006, 0.09),
				_at(x, 0.003, side * (length * 0.5 + 0.04)),
				BORDER
			)


## A clutch of a spider's eggs on a pad of silk, some leaning on the others.
static func _egg_cluster(m: ModelMeshes.Builder) -> void:
	m.lathe(CLOTH, ovoid(0.05, 0.6, 6), _at(0.0, -0.022, 0.0, Vector3(0.0, 0.0, 0.0)), 14, SILK)
	var eggs: Array = [
		[Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), 1.0],
		[Vector3(0.22, 0.0, 0.05), Vector3(0.3, 0.0, -0.3), 0.9],
		[Vector3(-0.2, 0.0, 0.1), Vector3(-0.2, 0.0, 0.35), 0.95],
		[Vector3(0.05, 0.0, -0.22), Vector3(-0.35, 0.0, 0.1), 0.85],
		[Vector3(-0.08, 0.0, 0.26), Vector3(0.4, 0.0, 0.2), 0.8],
		[Vector3(0.3, 0.0, -0.18), Vector3(0.2, 0.0, -0.45), 0.75],
		[Vector3(-0.34, 0.0, -0.12), Vector3(-0.25, 0.0, 0.5), 0.8],
		[Vector3(0.12, 0.18, 0.04), Vector3(0.6, 0.4, 0.0), 0.7],
	]
	for egg: Array in eggs:
		var size: float = egg[2]
		m.lathe(
			WAX, ovoid(0.28 * size, 0.1 * size), _at(egg[0].x, egg[0].y, egg[0].z, egg[1]), 10, EGG
		)


## Something a spider caught, wound in silk and left lying: long, bound round in bands.
static func _cocoon(m: ModelMeshes.Builder) -> void:
	var length: float = 1.7
	var lying: Transform3D = _at(length * 0.5, 0.24, 0.0, Vector3(0.0, 0.0, PI * 0.5))
	m.lathe(CLOTH, ovoid(length, 0.24, 10), lying, 12, SILK)
	for at in [0.25, 0.45, 0.62, 0.8]:
		var radius: float = sin(PI * at) * 0.24 + 0.012
		var band: PackedVector2Array = PackedVector2Array(
			[
				Vector2(radius - 0.02, -0.02),
				Vector2(radius, -0.02),
				Vector2(radius, 0.02),
				Vector2(radius - 0.02, 0.02),
			]
		)
		m.lathe(CLOTH, band, lying * _at(0.0, length * at, 0.0), 12, SILK)
