class_name HungModels
extends RefCounted
## What hangs on the walls, as models: banners, chains, shields, a gibbet cage and the
## sconces that light the corridors.
##
## Each is built with its back against the wall at z nought, facing south into the room, at
## the height it would really hang. The 3D view finds the face of the wall nearest the thing's
## anchor and hangs it there, turned to face the room, so a sconce in a corridor running north
## and south hangs on its side wall rather than across the passage.

## Every kind built here.
const KINDS: Array[StringName] = [&"banner", &"chain", &"shield", &"cage", &"sconce"]

const WOOD: StringName = PropModels.WOOD
const IRON: StringName = PropModels.IRON
const CLOTH: StringName = &"cloth"

## A banner's dye and its device.
const CRIMSON: Color = Color(0.62, 0.13, 0.11)
const GILT: Color = Color(0.95, 0.72, 0.3)

## How far out from the wall a sconce holds its torch, and how high its fire burns, in
## metres: where its light burns, a corridor sconce standing half a metre off its wall and its
## light at [constant LightView.SCONCE_HEIGHT].
const SCONCE_REACH: float = 0.5
const SCONCE_FIRE: float = 2.0
const SCONCE_FIRE_WIDTH: float = 0.26


## Adds [param kind] to [param m], and notes on [param made] that it hangs, and any fire.
static func build(kind: StringName, m: ModelMeshes.Builder, made: PropModels.PropModel) -> void:
	made.hung = true
	match kind:
		&"banner":
			_banner(m)
		&"chain":
			_chain(m)
		&"shield":
			_shield(m)
		&"cage":
			_cage(m)
		&"sconce":
			_sconce(m)
			made.flames = [Vector3(0.0, SCONCE_FIRE, SCONCE_REACH)]
			made.flame_width = SCONCE_FIRE_WIDTH


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## A crimson banner with a gilt cross, hung from an iron rod on two brackets, its tail cut in
## a notch.
static func _banner(m: ModelMeshes.Builder) -> void:
	m.box(IRON, Vector3(1.05, 0.04, 0.04), _at(0.0, 2.58, 0.09))
	for x in [-0.42, 0.42]:
		m.box(IRON, Vector3(0.04, 0.04, 0.09), _at(x, 2.58, 0.045))
	var cloth: PackedVector2Array = PackedVector2Array(
		[
			Vector2(-0.46, 2.6),
			Vector2(0.46, 2.6),
			Vector2(0.46, 0.95),
			Vector2(0.0, 1.2),
			Vector2(-0.46, 0.95),
		]
	)
	m.extrude(CLOTH, cloth, 0.025, _at(0.0, 0.0, 0.11), CRIMSON)
	m.box(CLOTH, Vector3(0.07, 0.78, 0.01), _at(0.0, 1.92, 0.128), GILT)
	m.box(CLOTH, Vector3(0.4, 0.07, 0.01), _at(0.0, 2.08, 0.128), GILT)


## A ring of iron, [param radius] round and [param thickness] thick, standing up facing the
## room when [param facing], or edge on to it.
static func _link(
	m: ModelMeshes.Builder, at: Vector3, radius: float, thickness: float, facing: bool
) -> void:
	var tube: PackedVector2Array = PackedVector2Array()
	for step in 7:
		var turn: float = -PI * 0.5 + TAU * float(step) / 6.0
		tube.append(Vector2(radius + cos(turn) * thickness, sin(turn) * thickness))
	var stand: Vector3 = Vector3(PI * 0.5, 0.0, 0.0) if facing else Vector3(0.0, 0.0, PI * 0.5)
	m.lathe(IRON, tube, ModelMeshes.at(at, stand), 8)


## A chain hung from a staple high on the wall, ending in an open manacle.
static func _chain(m: ModelMeshes.Builder) -> void:
	m.box(IRON, Vector3(0.12, 0.08, 0.05), _at(0.0, 2.72, 0.025))
	var top: float = 2.66
	var step: float = 0.075
	var links: int = 20
	for index in links:
		_link(m, Vector3(0.0, top - step * float(index), 0.07), 0.042, 0.011, index % 2 == 0)
	_link(m, Vector3(0.0, top - step * float(links) - 0.06, 0.07), 0.09, 0.016, true)


## A heater shield, crimson with a gilt cross and a dark iron rim, hung on a peg.
static func _shield(m: ModelMeshes.Builder) -> void:
	var outline: PackedVector2Array = PackedVector2Array(
		[
			Vector2(-0.4, 2.4),
			Vector2(0.4, 2.4),
			Vector2(0.4, 1.95),
			Vector2(0.32, 1.72),
			Vector2(0.15, 1.53),
			Vector2(0.0, 1.46),
			Vector2(-0.15, 1.53),
			Vector2(-0.32, 1.72),
			Vector2(-0.4, 1.95),
		]
	)
	m.extrude(IRON, outline, 0.05, _at(0.0, 0.0, 0.05), PropModels.SOOT)
	var face: PackedVector2Array = PackedVector2Array()
	for point in outline:
		face.append(Vector2(point.x * 0.9, 1.93 + (point.y - 1.93) * 0.9))
	m.extrude(WOOD, face, 0.02, _at(0.0, 0.0, 0.08), CRIMSON.lightened(0.15))
	m.box(CLOTH, Vector3(0.08, 0.66, 0.01), _at(0.0, 1.92, 0.095), GILT)
	m.box(CLOTH, Vector3(0.52, 0.08, 0.01), _at(0.0, 2.1, 0.095), GILT)


## A gibbet cage hung by a chain from an iron arm, a skull lying in it.
static func _cage(m: ModelMeshes.Builder) -> void:
	var out: float = 0.62
	m.box(IRON, Vector3(0.08, 0.3, 0.05), _at(0.0, 2.7, 0.025))
	m.box(IRON, Vector3(0.05, 0.05, out), _at(0.0, 2.8, out * 0.5))
	for index in 4:
		_link(m, Vector3(0.0, 2.72 - 0.07 * float(index), out), 0.035, 0.009, index % 2 == 0)
	var bottom: float = 1.35
	var top: float = 2.3
	var radius: float = 0.26
	for y in [bottom, top, (bottom + top) * 0.5]:
		m.lathe(IRON, _ring(radius, 0.015), _at(0.0, y, out), 12)
	for step in 8:
		var turn: float = TAU * float(step) / 8.0
		var bar: Vector3 = ModelMeshes.turned(Vector2(radius, 0.0), turn)
		m.box(
			IRON, Vector3(0.025, top - bottom, 0.025), _at(bar.x, (bottom + top) * 0.5, out + bar.z)
		)
	m.lathe(
		IRON,
		PackedVector2Array([Vector2(radius, 0.0), Vector2(0.05, 0.22), Vector2(0.0, 0.24)]),
		_at(0.0, top, out),
		12
	)
	m.lathe(
		IRON,
		PackedVector2Array(
			[Vector2(0.0, 0.0), Vector2(radius, 0.0), Vector2(radius, 0.02), Vector2(0.0, 0.02)]
		),
		_at(0.0, bottom - 0.02, out),
		12
	)
	FurnitureModels.skull(m, Vector3(0.05, bottom, out), 0.16, 0.4)


## A ring lying round [param radius], [param thickness] thick, centred on its own height.
static func _ring(radius: float, thickness: float) -> PackedVector2Array:
	var ring: PackedVector2Array = PackedVector2Array()
	for step in 7:
		var turn: float = -PI * 0.5 + TAU * float(step) / 6.0
		ring.append(Vector2(radius + cos(turn) * thickness, sin(turn) * thickness))
	return ring


## An iron sconce: a plate on the wall and an arm holding a cup with a torch in it, its fire
## burning where the corridor's light does.
static func _sconce(m: ModelMeshes.Builder) -> void:
	m.box(IRON, Vector3(0.14, 0.34, 0.03), _at(0.0, 1.72, 0.015), PropModels.SOOT)
	var from: Vector3 = Vector3(0.0, 1.66, 0.03)
	var to: Vector3 = Vector3(0.0, 1.82, SCONCE_REACH)
	var run: Vector3 = to - from
	var arm: Basis = Basis(Quaternion(Vector3.FORWARD, run.normalized()))
	m.box(
		IRON,
		Vector3(0.035, 0.035, run.length()),
		Transform3D(arm, (from + to) * 0.5),
		PropModels.SOOT
	)
	m.lathe(
		IRON,
		PackedVector2Array(
			[
				Vector2(0.0, 0.0),
				Vector2(0.03, 0.0),
				Vector2(0.075, 0.12),
				Vector2(0.06, 0.12),
				Vector2(0.0, 0.04)
			]
		),
		_at(0.0, 1.78, SCONCE_REACH),
		10,
		PropModels.SOOT
	)
	m.lathe(
		WOOD,
		PackedVector2Array([Vector2(0.03, 0.0), Vector2(0.03, 0.12), Vector2(0.0, 0.12)]),
		_at(0.0, 1.82, SCONCE_REACH),
		8,
		PropModels.FRAME
	)
	m.lathe(
		CLOTH,
		PackedVector2Array(
			[Vector2(0.04, 0.0), Vector2(0.05, 0.05), Vector2(0.045, 0.06), Vector2(0.0, 0.065)]
		),
		_at(0.0, SCONCE_FIRE - 0.065, SCONCE_REACH),
		8,
		PropModels.HOLLOW
	)
