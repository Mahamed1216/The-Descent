class_name CityCreatureModels
extends RefCounted
## The Ancient City's creatures as models built in code, in the same hand as [CreatureModels],
## which lays out their heights and strides and hands each one here. Kept apart only so neither
## file grows past what can be read at a sitting. The revenant guard is a soldier of the
## fortress's build in gilt, and is built there.

const BONE: StringName = CreatureModels.BONE
const FUR: StringName = CreatureModels.FUR
const FLESH: StringName = CreatureModels.FLESH
const IRON: StringName = CreatureModels.IRON

## A sentinel's worked stone, the gilt let into it, and the white-gold of its eyes.
const SENTINEL_STONE: Color = Color(0.62, 0.58, 0.5)
const SENTINEL_GILT: Color = Color(1.3, 1.05, 0.5)
const SENTINEL_EYE: Color = Color(2.2, 1.9, 1.1)

## A lamplighter's robe, its pale hands, and the lamp it carries.
const LAMPLIGHTER_ROBE: Color = Color(0.5, 0.42, 0.3)
const LAMPLIGHTER_HANDS: Color = Color(0.82, 0.76, 0.66)
const LAMP: Color = Color(2.2, 1.9, 1.0)


## Adds [param id]'s parts to [param parts]; nothing for a creature it does not know.
static func build(id: StringName, parts: Array[CreatureModels.Part]) -> void:
	match id:
		&"ancient_sentinel":
			_sentinel(parts)
		&"lamplighter":
			_lamplighter(parts)


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## An ancient sentinel: a golem of worked stone half as tall again as a delver, a block of a
## chest banded with gilt, a head with a slit of white-gold light for eyes, and arms like
## pillars ending in fists. Asleep it stands as still as the statues it is set among.
static func _sentinel(parts: Array[CreatureModels.Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	body.box(BONE, Vector3(0.62, 0.62, 0.42), _at(0.0, 0.32, 0.0), SENTINEL_STONE)
	body.box(BONE, Vector3(0.46, 0.3, 0.36), _at(0.0, -0.08, 0.0), SENTINEL_STONE.darkened(0.15))
	for face in [-1.0, 1.0]:
		body.box(IRON, Vector3(0.64, 0.05, 0.02), _at(0.0, 0.44, face * 0.215), SENTINEL_GILT)
	body.box(IRON, Vector3(0.12, 0.12, 0.02), _at(0.0, 0.3, 0.215), SENTINEL_GILT)
	body.box(BONE, Vector3(0.3, 0.28, 0.3), _at(0.0, 0.78, 0.02), SENTINEL_STONE)
	body.box(BONE, Vector3(0.22, 0.03, 0.02), _at(0.0, 0.8, 0.175), SENTINEL_EYE)
	for side in [-1.0, 1.0]:
		body.box(
			BONE, Vector3(0.22, 0.18, 0.3), _at(side * 0.4, 0.56, 0.0), SENTINEL_STONE.darkened(0.1)
		)
	CreatureModels._add(parts, body, Vector3(0.0, 0.62, 0.0), CreatureModels.Role.BODY)

	for side in [-1.0, 1.0]:
		var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
		CreatureModels._limb(leg, BONE, 0.58, 0.2, SENTINEL_STONE.darkened(0.2))
		leg.box(BONE, Vector3(0.24, 0.08, 0.3), _at(0.0, -0.58, 0.04), SENTINEL_STONE.darkened(0.3))
		CreatureModels._add(
			parts,
			leg,
			Vector3(side * 0.16, 0.6, 0.0),
			CreatureModels.Role.LEG,
			0.0 if side < 0.0 else 0.5
		)

	for side in [-1.0, 1.0]:
		var arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
		CreatureModels._limb(arm, BONE, 0.62, 0.17, SENTINEL_STONE)
		arm.box(IRON, Vector3(0.19, 0.04, 0.19), _at(0.0, -0.3, 0.0), SENTINEL_GILT)
		arm.box(BONE, Vector3(0.22, 0.22, 0.22), _at(0.0, -0.7, 0.0), SENTINEL_STONE.darkened(0.1))
		CreatureModels._add(
			parts,
			arm,
			Vector3(side * 0.42, 1.12, 0.0),
			CreatureModels.Role.ARM,
			0.5 if side < 0.0 else 0.0,
			side
		)


## A lamplighter: a robed keeper of the city's lamps, still at its work, hood drawn low, a long
## pole held out before it with a lamp of white-gold burning at the end. The lamp is the
## light it carries; the pole is how it throws its lances.
static func _lamplighter(parts: Array[CreatureModels.Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	var robe: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, -0.9),
			Vector2(0.32, -0.9),
			Vector2(0.24, -0.4),
			Vector2(0.2, 0.2),
			Vector2(0.18, 0.5),
			Vector2(0.1, 0.6),
			Vector2(0.0, 0.62),
		]
	)
	body.lathe(FUR, robe, Transform3D.IDENTITY, 12, LAMPLIGHTER_ROBE)
	body.box(FUR, Vector3(0.05, 1.2, 0.02), _at(0.0, -0.2, 0.21), CreatureModels.GOLD)
	body.lathe(FUR, CreatureModels._hood(), _at(0.0, 0.56, 0.0), 10, LAMPLIGHTER_ROBE.darkened(0.3))
	body.box(FUR, Vector3(0.12, 0.1, 0.02), _at(0.0, 0.68, 0.14), Color.BLACK)
	CreatureModels._add(parts, body, Vector3(0.0, 0.9, 0.0), CreatureModels.Role.BODY)

	var level: Basis = Basis(Vector3.RIGHT, CreatureModels.AIM_RAISE)
	var pole_arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
	CreatureModels._limb(pole_arm, FUR, 0.58, 0.07, LAMPLIGHTER_ROBE)
	pole_arm.box(FLESH, Vector3(0.06, 0.07, 0.06), _at(0.0, -0.6, 0.0), LAMPLIGHTER_HANDS)
	var fist: Vector3 = Vector3(0.0, -0.62, 0.0)
	var forward: Transform3D = Transform3D(level, fist)
	pole_arm.box(
		PropModels.WOOD, Vector3(0.03, 0.03, 1.3), forward * _at(0.0, 0.0, 0.5), CreatureModels.HAFT
	)
	pole_arm.box(
		IRON, Vector3(0.14, 0.03, 0.03), forward * _at(0.0, 0.0, 1.14), CreatureModels.GOLD
	)
	pole_arm.lathe(
		FLESH, RemainsModels.ovoid(0.18, 0.07, 6), forward * _at(0.0, -0.18, 1.14), 8, LAMP
	)
	CreatureModels._add(
		parts, pole_arm, Vector3(-0.24, 1.38, 0.04), CreatureModels.Role.AIM, 0.5, -1.0
	)
	var free_arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
	CreatureModels._limb(free_arm, FUR, 0.58, 0.07, LAMPLIGHTER_ROBE)
	free_arm.box(FLESH, Vector3(0.06, 0.07, 0.06), _at(0.0, -0.6, 0.0), LAMPLIGHTER_HANDS)
	CreatureModels._add(
		parts, free_arm, Vector3(0.24, 1.38, 0.04), CreatureModels.Role.ARM, 0.0, 1.0
	)
