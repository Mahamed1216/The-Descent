class_name HeldModels
extends RefCounted
## What a delver holds, as models: the pitch torch and the bone lantern in the off hand, and
## the two shields, carried or raised.
##
## Each is built standing on its foot at y nought, its front facing south, at the size of the
## real thing; [member PropModels.PropModel.height] says how tall. The cast are leaning cards,
## so the 3D view stands a held model where the camera sees the hand on the card, upright, at
## the card's depth and at the card's scale, rather than at a hand's height in the room; see
## `CardView`. Named as [ItemPainter] names their icons.

## Every kind built here.
const KINDS: Array[StringName] = [&"pitch_torch", &"bone_lantern", &"grave_shield", &"bone_buckler"]

const WOOD: StringName = PropModels.WOOD
const IRON: StringName = PropModels.IRON
const STONE: StringName = PropModels.STONE
const WAX: StringName = PropModels.WAX
const CLOTH: StringName = &"cloth"

## Pitch-soaked rag wound round a torch's head.
const PITCH: Color = Color(0.62, 0.3, 0.2)
## A lantern's glass: pale, glowing while its light burns behind it.
const LANTERN_GLASS: Color = Color(1.0, 0.86, 0.62)

## Where a torch's fire burns on it, and how wide, in metres before it is scaled.
const TORCH_FIRE: Vector3 = Vector3(0.0, 0.6, 0.0)
const TORCH_FIRE_WIDTH: float = 0.14


## Adds [param kind] to [param m], and notes on [param made] that it is held, how tall it is
## and any fire.
static func build(kind: StringName, m: ModelMeshes.Builder, made: PropModels.PropModel) -> void:
	made.held = true
	match kind:
		&"pitch_torch":
			_torch(m)
			made.height = 0.63
			made.flames = [TORCH_FIRE]
			made.flame_width = TORCH_FIRE_WIDTH
		&"bone_lantern":
			_lantern(m)
			made.height = 0.5
		&"grave_shield":
			_kite(m)
			made.height = 0.95
		&"bone_buckler":
			_buckler(m)
			made.height = 0.62


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## A pitch torch: a wooden shaft, an iron band, and a head of rag soaked in pitch.
static func _torch(m: ModelMeshes.Builder) -> void:
	var shaft: PackedVector2Array = PackedVector2Array(
		[Vector2(0.018, 0.0), Vector2(0.024, 0.48), Vector2(0.0, 0.48)]
	)
	m.lathe(WOOD, shaft, Transform3D.IDENTITY, 8)
	var band: PackedVector2Array = PackedVector2Array(
		[Vector2(0.02, 0.42), Vector2(0.032, 0.42), Vector2(0.032, 0.46), Vector2(0.02, 0.46)]
	)
	m.lathe(IRON, band, Transform3D.IDENTITY, 8)
	var head: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.026, 0.45),
			Vector2(0.05, 0.48),
			Vector2(0.056, 0.56),
			Vector2(0.046, 0.62),
			Vector2(0.0, 0.63),
		]
	)
	m.lathe(CLOTH, head, Transform3D.IDENTITY, 10, PITCH)


## A lantern framed in bone: a round foot, four posts round a pane of glass, a cap and a
## ring to carry it by.
static func _lantern(m: ModelMeshes.Builder) -> void:
	var foot: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.11, 0.0), Vector2(0.11, 0.04), Vector2(0.0, 0.045)]
	)
	m.lathe(STONE, foot, Transform3D.IDENTITY, 12, PropModels.IVORY)
	m.box(WAX, Vector3(0.15, 0.27, 0.15), _at(0.0, 0.18, 0.0), LANTERN_GLASS)
	for x in [-0.085, 0.085]:
		for z in [-0.085, 0.085]:
			m.box(STONE, Vector3(0.028, 0.3, 0.028), _at(x, 0.19, z), PropModels.IVORY)
	var cap: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.12, 0.0),
			Vector2(0.11, 0.03),
			Vector2(0.03, 0.1),
			Vector2(0.0, 0.11)
		]
	)
	m.lathe(STONE, cap, _at(0.0, 0.33, 0.0), 12, PropModels.IVORY)
	var ring: PackedVector2Array = PackedVector2Array()
	for step in 7:
		var turn: float = -PI * 0.5 + TAU * float(step) / 6.0
		ring.append(Vector2(0.045 + cos(turn) * 0.009, sin(turn) * 0.009))
	m.lathe(IRON, ring, _at(0.0, 0.47, 0.0, Vector3(PI * 0.5, 0.0, 0.0)), 8)


## The grave shield: a tall heater of planks in an iron rim, banded and bossed in iron.
static func _kite(m: ModelMeshes.Builder) -> void:
	var outline: PackedVector2Array = PackedVector2Array(
		[
			Vector2(-0.31, 0.95),
			Vector2(0.31, 0.95),
			Vector2(0.31, 0.45),
			Vector2(0.22, 0.22),
			Vector2(0.1, 0.07),
			Vector2(0.0, 0.0),
			Vector2(-0.1, 0.07),
			Vector2(-0.22, 0.22),
			Vector2(-0.31, 0.45),
		]
	)
	m.extrude(IRON, outline, 0.05, Transform3D.IDENTITY, PropModels.SOOT)
	var face: PackedVector2Array = PackedVector2Array()
	for point in outline:
		face.append(Vector2(point.x * 0.9, 0.5 + (point.y - 0.5) * 0.92))
	m.extrude(WOOD, face, 0.02, _at(0.0, 0.0, 0.03))
	m.box(IRON, Vector3(0.58, 0.045, 0.012), _at(0.0, 0.66, 0.045), PropModels.SOOT)
	var boss: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.075, 0.0), Vector2(0.06, 0.035), Vector2(0.0, 0.05)]
	)
	m.lathe(IRON, boss, _at(0.0, 0.55, 0.04, Vector3(PI * 0.5, 0.0, 0.0)), 12)


## The bone buckler: a round shield of planks, rimmed and bossed in iron.
static func _buckler(m: ModelMeshes.Builder) -> void:
	var radius: float = 0.31
	var stand: Transform3D = _at(0.0, radius, 0.0, Vector3(PI * 0.5, 0.0, 0.0))
	var board: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, -0.02),
			Vector2(radius - 0.02, -0.02),
			Vector2(radius - 0.02, 0.02),
			Vector2(0.0, 0.03)
		]
	)
	m.lathe(WOOD, board, stand, 16)
	var rim: PackedVector2Array = PackedVector2Array(
		[
			Vector2(radius - 0.03, -0.025),
			Vector2(radius, -0.025),
			Vector2(radius, 0.03),
			Vector2(radius - 0.03, 0.03),
		]
	)
	m.lathe(IRON, rim, stand, 16, PropModels.SOOT)
	var boss: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.08, 0.02), Vector2(0.065, 0.06), Vector2(0.0, 0.075)]
	)
	m.lathe(IRON, boss, stand, 12)
