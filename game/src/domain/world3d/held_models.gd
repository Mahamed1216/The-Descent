class_name HeldModels
extends RefCounted
## What the cast hold, as models: the pitch torch and the bone lantern, the two shields, the
## four weapons a delver wields, and the gear the creatures carry.
##
## Each is built standing on its foot at y nought, its front facing south, at the size of the
## real thing; [member PropModels.PropModel.height] says how tall, and its grip where a hand
## closes on it. A character drawn as a leaning card has its torch and shield stood where the
## camera sees the hand on the card, upright, at the card's depth and at the card's scale,
## rather than at a hand's height in the room; see `CardView`. A character drawn as a model
## holds them in its hands; see `CharacterView`. Named as [ItemPainter] names their icons.

## How a held thing is carried.
enum Carry {
	## Gripped in a fist, pointing out of it: a torch, a blade, a haft.
	GRIPPED,
	## Strapped along a forearm, held upright and facing away from the body: a shield.
	STRAPPED,
	## Hung from a hand or a belt by a ring, hanging straight down: a lantern.
	HUNG,
}

## What a delver holds in the off hand, which the 2D world draws as an icon in the hand.
const KINDS: Array[StringName] = [
	&"pitch_torch", &"bone_lantern", &"lamp_of_the_ancients", &"grave_shield", &"bone_buckler"
]

## The weapons a delver wields. A card has its weapon painted into the figure, so these are
## only ever held by a model.
const WEAPONS: Array[StringName] = [
	&"bone_dagger",
	&"iron_sword",
	&"rusted_axe",
	&"iron_hammer",
	&"blacksteel_longsword",
	&"drakefang_blade",
	&"voidglass_dagger",
	&"sunblade",
	&"hunting_bow",
	&"ash_staff",
]

## What the creatures carry that their models lack; see [CharacterModels].
const GEAR: Array[StringName] = [&"warrior_cleaver", &"round_shield"]

const WOOD: StringName = PropModels.WOOD
const IRON: StringName = PropModels.IRON
const STONE: StringName = PropModels.STONE
const WAX: StringName = PropModels.WAX
const CLOTH: StringName = &"cloth"

## Pitch-soaked rag wound round a torch's head.
const PITCH: Color = Color(0.62, 0.3, 0.2)
## A lantern's glass: pale, glowing while its light burns behind it.
const LANTERN_GLASS: Color = Color(1.0, 0.86, 0.62)
## Iron kept bright, rusted red, and leather wound round a grip.
const STEEL: Color = Color(1.25, 1.25, 1.3)
const RUST: Color = Color(0.72, 0.46, 0.32)
const LEATHER: Color = Color(0.36, 0.26, 0.2)

## How tall the hunting bow stands from tip to tip, and how far its stave bows forward of the
## string at its middle, in metres. Decision 0070.
const BOW_HEIGHT: float = 1.2

## How tall the ash staff stands, in metres, from its foot to the stone at its head.
const STAFF_HEIGHT: float = 1.55
## The stone's glow: a little light kept, not given. Decision 0071.
const STAFF_STONE: Color = Color(0.7, 0.85, 1.4)
const BOW_BULGE: float = 0.13

## Where a torch's fire burns on it, and how wide, in metres before it is scaled.
const TORCH_FIRE: Vector3 = Vector3(0.0, 0.6, 0.0)
const TORCH_FIRE_WIDTH: float = 0.14


## Whether [param kind] is built here.
static func builds(kind: StringName) -> bool:
	return KINDS.has(kind) or WEAPONS.has(kind) or GEAR.has(kind)


## Every kind built here.
static func all_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = KINDS.duplicate()
	kinds.append_array(WEAPONS)
	kinds.append_array(GEAR)
	return kinds


## Adds [param kind] to [param m], and notes on [param made] that it is held, how tall it is,
## how it is carried and where it is gripped, and any fire.
static func build(kind: StringName, m: ModelMeshes.Builder, made: PropModels.PropModel) -> void:
	made.held = true
	made.carry = Carry.GRIPPED
	match kind:
		&"pitch_torch":
			_torch(m)
			made.height = 0.63
			made.grip = Vector3(0.0, 0.19, 0.0)
			made.flames = [TORCH_FIRE]
			made.flame_width = TORCH_FIRE_WIDTH
		&"bone_lantern":
			_lantern(m)
			made.height = 0.5
			made.carry = Carry.HUNG
			made.grip = Vector3(0.0, 0.5, 0.0)
		&"lamp_of_the_ancients":
			_ancient_lamp(m)
			made.height = 0.46
			made.carry = Carry.HUNG
			made.grip = Vector3(0.0, 0.46, 0.0)
		&"grave_shield":
			_kite(m)
			made.height = 0.95
			made.carry = Carry.STRAPPED
			made.grip = Vector3(0.0, 0.55, -0.025)
		&"bone_buckler":
			_buckler(m)
			made.height = 0.62
			made.carry = Carry.STRAPPED
			made.grip = Vector3(0.0, 0.31, -0.025)
		_:
			_build_arms(kind, m, made)


static func _build_arms(
	kind: StringName, m: ModelMeshes.Builder, made: PropModels.PropModel
) -> void:
	match kind:
		&"bone_dagger":
			_dagger(m)
			made.height = 0.38
			made.grip = Vector3(0.0, 0.07, 0.0)
		&"iron_sword":
			_sword(m)
			made.height = 0.95
			made.grip = Vector3(0.0, 0.1, 0.0)
		&"blacksteel_longsword":
			_longsword(m)
			made.height = 1.18
			made.grip = Vector3(0.0, 0.14, 0.0)
		&"drakefang_blade":
			_drakefang(m)
			made.height = 1.0
			made.grip = Vector3(0.0, 0.1, 0.0)
		&"voidglass_dagger":
			_voidglass(m)
			made.height = 0.42
			made.grip = Vector3(0.0, 0.07, 0.0)
		&"sunblade":
			_sunblade(m)
			made.height = 1.0
			made.grip = Vector3(0.0, 0.1, 0.0)
		&"rusted_axe":
			_axe(m)
			made.height = 0.8
			made.grip = Vector3(0.0, 0.13, 0.0)
		&"iron_hammer":
			_hammer(m)
			made.height = 0.86
			made.grip = Vector3(0.0, 0.13, 0.0)
		&"warrior_cleaver":
			_cleaver(m)
			made.height = 0.92
			made.grip = Vector3(0.0, 0.09, 0.0)
		&"ash_staff":
			_staff(m)
			made.height = STAFF_HEIGHT
			made.grip = Vector3(0.0, STAFF_HEIGHT * 0.55, 0.0)
		&"hunting_bow":
			_bow(m)
			made.height = BOW_HEIGHT
			made.grip = Vector3(0.0, BOW_HEIGHT * 0.5, BOW_BULGE)
		&"round_shield":
			_round_shield(m)
			made.height = 0.76
			made.carry = Carry.STRAPPED
			made.grip = Vector3(0.0, 0.38, -0.03)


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


## A grip wound in leather between a pommel and a guard, from [param bottom] to [param top]
## metres up, [param radius] thick.
static func _grip(m: ModelMeshes.Builder, bottom: float, top: float, radius: float) -> void:
	var wound: PackedVector2Array = PackedVector2Array(
		[
			Vector2(radius, bottom),
			Vector2(radius * 1.12, (bottom + top) * 0.5),
			Vector2(radius, top)
		]
	)
	m.lathe(CLOTH, wound, Transform3D.IDENTITY, 8, LEATHER)


## A blade cut flat from [param outline] and [param thickness] thick, its flats facing north
## and south.
static func _blade(
	m: ModelMeshes.Builder,
	finish: StringName,
	outline: PackedVector2Array,
	thickness: float,
	tint: Color
) -> void:
	m.extrude(finish, outline, thickness, Transform3D.IDENTITY, tint)


## The bone dagger: a blade of ground bone on a bound grip, guarded with a knuckle of bone.
static func _dagger(m: ModelMeshes.Builder) -> void:
	var knob: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.02, 0.005), Vector2(0.022, 0.02), Vector2(0.0, 0.03)]
	)
	m.lathe(STONE, knob, Transform3D.IDENTITY, 8, PropModels.IVORY)
	_grip(m, 0.025, 0.11, 0.013)
	m.box(STONE, Vector3(0.075, 0.02, 0.028), _at(0.0, 0.12, 0.0), PropModels.IVORY)
	_blade(
		m,
		STONE,
		PackedVector2Array(
			[
				Vector2(-0.018, 0.13),
				Vector2(0.018, 0.13),
				Vector2(0.014, 0.3),
				Vector2(0.0, 0.38),
				Vector2(-0.012, 0.31),
			]
		),
		0.011,
		PropModels.IVORY
	)


## The iron sword: a straight double-edged blade, a bar of a guard, a wound grip and a round
## pommel.
static func _sword(m: ModelMeshes.Builder) -> void:
	var pommel: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.026, 0.008), Vector2(0.03, 0.025), Vector2(0.0, 0.045)]
	)
	m.lathe(IRON, pommel, Transform3D.IDENTITY, 10, PropModels.SOOT)
	_grip(m, 0.04, 0.16, 0.015)
	m.box(IRON, Vector3(0.2, 0.024, 0.03), _at(0.0, 0.172, 0.0), PropModels.SOOT)
	_blade(
		m,
		IRON,
		PackedVector2Array(
			[
				Vector2(-0.026, 0.184),
				Vector2(0.026, 0.184),
				Vector2(0.02, 0.86),
				Vector2(0.0, 0.95),
				Vector2(-0.02, 0.86),
			]
		),
		0.009,
		STEEL
	)


## The blacksteel longsword: a long dark blade, a gilt guard, a long grip for two hands and
## a gilt pommel.
static func _longsword(m: ModelMeshes.Builder) -> void:
	var gilt: Color = Color(1.25, 0.98, 0.45)
	var blacksteel: Color = Color(0.42, 0.43, 0.5)
	var pommel: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.03, 0.008), Vector2(0.034, 0.028), Vector2(0.0, 0.05)]
	)
	m.lathe(IRON, pommel, Transform3D.IDENTITY, 10, gilt)
	_grip(m, 0.045, 0.24, 0.016)
	m.box(IRON, Vector3(0.26, 0.028, 0.034), _at(0.0, 0.25, 0.0), gilt)
	_blade(
		m,
		IRON,
		PackedVector2Array(
			[
				Vector2(-0.03, 0.264),
				Vector2(0.03, 0.264),
				Vector2(0.022, 1.08),
				Vector2(0.0, 1.18),
				Vector2(-0.022, 1.08),
			]
		),
		0.01,
		blacksteel
	)


## The drakefang blade: a curved fang of ivory, its edge gone the colour of embers, on a
## wrapped grip with a guard of bone.
static func _drakefang(m: ModelMeshes.Builder) -> void:
	var ivory: Color = Color(1.1, 1.0, 0.82)
	var ember: Color = Color(1.9, 0.75, 0.25)
	_grip(m, 0.03, 0.17, 0.016)
	m.box(STONE, Vector3(0.16, 0.03, 0.04), _at(0.0, 0.18, 0.0), ivory.darkened(0.25))
	_blade(
		m,
		STONE,
		PackedVector2Array(
			[
				Vector2(-0.03, 0.195),
				Vector2(0.03, 0.195),
				Vector2(0.05, 0.6),
				Vector2(0.03, 0.92),
				Vector2(-0.01, 1.0),
				Vector2(-0.015, 0.6),
			]
		),
		0.012,
		ivory
	)
	m.box(WAX, Vector3(0.008, 0.6, 0.02), _at(0.04, 0.55, 0.0, Vector3(0.0, 0.0, -0.05)), ember)


## The voidglass dagger: a short black blade with a violet edge, on a wrapped grip.
static func _voidglass(m: ModelMeshes.Builder) -> void:
	_grip(m, 0.02, 0.12, 0.014)
	m.box(IRON, Vector3(0.1, 0.02, 0.03), _at(0.0, 0.13, 0.0), PropModels.SOOT)
	_blade(
		m,
		STONE,
		PackedVector2Array(
			[
				Vector2(-0.022, 0.14),
				Vector2(0.022, 0.14),
				Vector2(0.012, 0.38),
				Vector2(0.0, 0.42),
				Vector2(-0.012, 0.38)
			]
		),
		0.008,
		Color(0.12, 0.1, 0.16)
	)
	m.box(WAX, Vector3(0.006, 0.24, 0.012), _at(0.02, 0.27, 0.0), Color(1.2, 0.75, 1.9))


## The Sunblade: a gilt hilt and a blade of pale gold that burns with its own white light.
static func _sunblade(m: ModelMeshes.Builder) -> void:
	var gilt: Color = Color(1.4, 1.1, 0.5)
	var pommel: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.03, 0.01), Vector2(0.034, 0.03), Vector2(0.0, 0.05)]
	)
	m.lathe(IRON, pommel, Transform3D.IDENTITY, 10, gilt)
	_grip(m, 0.045, 0.17, 0.016)
	m.box(IRON, Vector3(0.26, 0.03, 0.04), _at(0.0, 0.18, 0.0), gilt)
	_blade(
		m,
		WAX,
		PackedVector2Array(
			[
				Vector2(-0.03, 0.195),
				Vector2(0.03, 0.195),
				Vector2(0.024, 0.9),
				Vector2(0.0, 1.0),
				Vector2(-0.024, 0.9)
			]
		),
		0.01,
		Color(2.2, 2.0, 1.3)
	)


## The Lamp of the Ancients: a gilt lamp, a dome of glass burning white-gold, a ring to hang
## it by.
static func _ancient_lamp(m: ModelMeshes.Builder) -> void:
	var gilt: Color = Color(1.4, 1.1, 0.5)
	var foot: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.1, 0.05), Vector2(0.0, 0.05)]
	)
	m.lathe(IRON, foot, Transform3D.IDENTITY, 12, gilt)
	m.lathe(WAX, RemainsModels.ovoid(0.24, 0.085, 8), _at(0.0, 0.05, 0.0), 12, Color(2.2, 1.9, 1.1))
	m.box(IRON, Vector3(0.012, 0.16, 0.012), _at(0.0, 0.36, 0.0), gilt)
	m.box(IRON, Vector3(0.08, 0.012, 0.012), _at(0.0, 0.45, 0.0), gilt)


## The rusted axe: a bearded head of pitted iron on an ash haft.
static func _axe(m: ModelMeshes.Builder) -> void:
	var haft: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.02, 0.0), Vector2(0.017, 0.78), Vector2(0.0, 0.8)]
	)
	m.lathe(WOOD, haft, Transform3D.IDENTITY, 8)
	m.box(IRON, Vector3(0.05, 0.11, 0.045), _at(0.0, 0.7, 0.0), RUST)
	_blade(
		m,
		IRON,
		PackedVector2Array(
			[
				Vector2(0.02, 0.74),
				Vector2(0.12, 0.79),
				Vector2(0.2, 0.8),
				Vector2(0.21, 0.66),
				Vector2(0.17, 0.57),
				Vector2(0.11, 0.6),
				Vector2(0.02, 0.66),
			]
		),
		0.018,
		RUST
	)


## The hunting bow: a stave bent forward in twelve pieces, thick at the grip and thin at the tips,
## its string straight behind from tip to tip, and a leather grip wound round its middle.
static func _bow(m: ModelMeshes.Builder) -> void:
	var pieces: int = 12
	for index in pieces:
		var low: Vector3 = _stave_at(float(index) / float(pieces))
		var high: Vector3 = _stave_at(float(index + 1) / float(pieces))
		var along: Vector3 = high - low
		var middle: float = (float(index) + 0.5) / float(pieces)
		var thick: float = lerpf(0.018, 0.034, sin(PI * middle))
		m.box(
			WOOD,
			Vector3(thick, along.length() + 0.004, thick),
			_at(
				0.0,
				(low.y + high.y) * 0.5,
				(low.z + high.z) * 0.5,
				Vector3(atan2(along.z, along.y), 0.0, 0.0)
			),
			LEATHER
		)
	m.box(
		CLOTH,
		Vector3(0.004, BOW_HEIGHT - 0.04, 0.004),
		_at(0.0, BOW_HEIGHT * 0.5, 0.0),
		PropModels.IVORY
	)
	var wound: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.022, BOW_HEIGHT * 0.5 - 0.07),
			Vector2(0.026, BOW_HEIGHT * 0.5),
			Vector2(0.022, BOW_HEIGHT * 0.5 + 0.07)
		]
	)
	m.lathe(CLOTH, wound, _at(0.0, 0.0, BOW_BULGE), 8, LEATHER)


## The ash staff: a pale shaft tapering to its foot, a knot of root at its head closed round a
## stone, and a binding where the hand goes.
static func _staff(m: ModelMeshes.Builder) -> void:
	var shaft: PackedVector2Array = PackedVector2Array(
		[Vector2(0.014, 0.0), Vector2(0.02, STAFF_HEIGHT - 0.12), Vector2(0.0, STAFF_HEIGHT - 0.12)]
	)
	m.lathe(WOOD, shaft, Transform3D.IDENTITY, 8, PropModels.IVORY)
	for index in 3:
		var turn: float = TAU * float(index) / 3.0
		m.box(
			WOOD,
			Vector3(0.018, 0.13, 0.018),
			_at(
				cos(turn) * 0.035,
				STAFF_HEIGHT - 0.07,
				sin(turn) * 0.035,
				Vector3(sin(turn) * 0.35, 0.0, -cos(turn) * 0.35)
			),
			LEATHER
		)
	var stone: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, STAFF_HEIGHT - 0.1),
			Vector2(0.032, STAFF_HEIGHT - 0.075),
			Vector2(0.03, STAFF_HEIGHT - 0.035),
			Vector2(0.0, STAFF_HEIGHT),
		]
	)
	m.lathe(STONE, stone, Transform3D.IDENTITY, 8, STAFF_STONE)
	var wound: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.022, STAFF_HEIGHT * 0.5),
			Vector2(0.026, STAFF_HEIGHT * 0.55),
			Vector2(0.022, STAFF_HEIGHT * 0.6),
		]
	)
	m.lathe(CLOTH, wound, Transform3D.IDENTITY, 8, LEATHER)


## Where the bow's stave is at [param t] of the way from its lower tip to its upper one.
static func _stave_at(t: float) -> Vector3:
	return Vector3(0.0, BOW_HEIGHT * t, BOW_BULGE * sin(PI * t))


## The iron hammer: a squared head of iron, banded to a stout haft.
static func _hammer(m: ModelMeshes.Builder) -> void:
	var haft: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.022, 0.0), Vector2(0.02, 0.8), Vector2(0.0, 0.8)]
	)
	m.lathe(WOOD, haft, Transform3D.IDENTITY, 8)
	m.box(IRON, Vector3(0.27, 0.12, 0.12), _at(0.0, 0.8, 0.0), PropModels.SOOT)
	for x in [-0.12, 0.12]:
		m.box(IRON, Vector3(0.025, 0.13, 0.13), _at(x, 0.8, 0.0))
	m.box(IRON, Vector3(0.05, 0.08, 0.05), _at(0.0, 0.7, 0.0), PropModels.SOOT)


## The warrior's cleaver: a long, square-ended slab of a blade, notched near its end and
## brown with rust, on a short wound grip.
static func _cleaver(m: ModelMeshes.Builder) -> void:
	var knob: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.024, 0.006), Vector2(0.022, 0.025), Vector2(0.0, 0.03)]
	)
	m.lathe(IRON, knob, Transform3D.IDENTITY, 8, PropModels.SOOT)
	_grip(m, 0.025, 0.17, 0.017)
	m.box(IRON, Vector3(0.11, 0.025, 0.035), _at(0.01, 0.18, 0.0), PropModels.SOOT)
	_blade(
		m,
		IRON,
		PackedVector2Array(
			[
				Vector2(-0.035, 0.19),
				Vector2(0.06, 0.19),
				Vector2(0.075, 0.8),
				Vector2(0.075, 0.92),
				Vector2(0.02, 0.92),
				Vector2(0.02, 0.86),
				Vector2(-0.01, 0.86),
				Vector2(-0.01, 0.92),
				Vector2(-0.04, 0.92),
			]
		),
		0.012,
		RUST
	)


## The warrior's shield: a broad round of iron-faced boards, rimmed, riveted and bossed.
static func _round_shield(m: ModelMeshes.Builder) -> void:
	var radius: float = 0.38
	var stand: Transform3D = _at(0.0, radius, 0.0, Vector3(PI * 0.5, 0.0, 0.0))
	var board: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, -0.025),
			Vector2(radius - 0.025, -0.025),
			Vector2(radius - 0.025, 0.02),
			Vector2(0.0, 0.03)
		]
	)
	m.lathe(IRON, board, stand, 20, RUST)
	var rim: PackedVector2Array = PackedVector2Array(
		[
			Vector2(radius - 0.035, -0.03),
			Vector2(radius, -0.03),
			Vector2(radius, 0.035),
			Vector2(radius - 0.035, 0.035),
		]
	)
	m.lathe(IRON, rim, stand, 20, PropModels.SOOT)
	for step in 10:
		var turn: float = TAU * float(step) / 10.0
		var at: Vector2 = Vector2(cos(turn), sin(turn)) * (radius - 0.06)
		m.box(IRON, Vector3(0.025, 0.025, 0.02), _at(at.x, radius + at.y, 0.035), PropModels.SOOT)
	var boss: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.09, 0.02), Vector2(0.075, 0.065), Vector2(0.0, 0.085)]
	)
	m.lathe(IRON, boss, stand, 14, PropModels.SOOT)
