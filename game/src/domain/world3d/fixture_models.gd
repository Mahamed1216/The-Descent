class_name FixtureModels
extends RefCounted
## The fixtures of a floor that the game plays by, as models: the plate of a spike trap, armed
## and sprung, and the arch of the gate a run is extracted through.
##
## Named as [FixturePainter] names their pictures, so the 3D view swaps the armed plate for
## the sprung one exactly when the 2D world does. A trap's picture lies flat on the floor and
## its model lies centred on it (see [RemainsModels]); the gate stands on the middle of its
## step, facing south.
##
## A trap is information: armed or sprung, it reads by its shape, not its colour, as its
## picture does. Armed, its teeth stand up out of the plate and catch the torchlight; sprung,
## they are snapped shut flat across a plate sunk into the slab, over old blood.
##
## The gate's opening is a veil that is dark while the gate is shut and burns blue while it
## stands open, which is while the 2D world draws the light in its arch; see `CardView`.

## Every kind built here.
const KINDS: Array[StringName] = [&"trap_armed", &"trap_spent", &"portal"]

const STONE: StringName = PropModels.STONE
const IRON: StringName = PropModels.IRON
const WAX: StringName = PropModels.WAX

## A trap's teeth, bright with use, and the dark plate of a sprung one.
const TEETH: Color = Color(1.5, 1.5, 1.55)
## Old blood on a plate that has already taken somebody.
const OLD_BLOOD: Color = Color(0.35, 0.08, 0.06)

## The gate's veil: nearly black while the gate is shut, burning this blue while it is open.
const VEIL: Color = Color(0.1, 0.12, 0.18)
const VEIL_GLOW: Color = Color(0.22, 0.42, 1.0)
const VEIL_ENERGY: float = 1.1
## The runes cut in the lintel, the same blue.
const RUNE: Color = Color(0.4, 0.62, 1.0)

## How far each trap tooth stands, and the width of the iron plate.
const TOOTH_HEIGHT: float = 0.38
const PLATE: float = 1.7


## Adds [param kind] to [param m], and notes on [param made] how it lies and what glows.
static func build(kind: StringName, m: ModelMeshes.Builder, made: PropModels.PropModel) -> void:
	match kind:
		&"trap_armed":
			_trap(m, true)
			made.lying = true
		&"trap_spent":
			_trap(m, false)
			made.lying = true
		&"portal":
			_portal(m)
			made.glow = VEIL_GLOW
			made.glow_energy = VEIL_ENERGY


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## A slab of stone with an iron plate in it, split by the seam its teeth come through.
static func _trap(m: ModelMeshes.Builder, armed: bool) -> void:
	m.box(STONE, Vector3(2.3, 0.04, 2.3), _at(0.0, 0.02, 0.0), PropModels.FRAME)
	var plate_top: float = 0.07 if armed else 0.045
	m.box(
		IRON,
		Vector3(PLATE, plate_top - 0.04, PLATE),
		_at(0.0, (plate_top + 0.04) * 0.5, 0.0),
		Color.WHITE if armed else PropModels.SOOT
	)
	m.box(STONE, Vector3(PLATE, 0.004, 0.1), _at(0.0, plate_top + 0.002, 0.0), PropModels.HOLLOW)
	for index in 5:
		var x: float = -0.6 + 0.3 * float(index)
		if armed:
			for side in [-1.0, 1.0]:
				var tooth: PackedVector2Array = PackedVector2Array(
					[
						Vector2(0.0, 0.0),
						Vector2(0.075, 0.0),
						Vector2(0.045, TOOTH_HEIGHT * 0.5),
						Vector2(0.0, TOOTH_HEIGHT),
					]
				)
				m.lathe(
					IRON,
					tooth,
					_at(x, plate_top, side * 0.12, Vector3(side * 0.18, 0.0, 0.0)),
					6,
					TEETH
				)
		else:
			m.box(IRON, Vector3(0.08, 0.03, 0.34), _at(x, plate_top + 0.015, 0.0), PropModels.SOOT)
	if not armed:
		m.box(STONE, Vector3(0.5, 0.004, 0.18), _at(-0.2, plate_top + 0.004, 0.42), OLD_BLOOD)


## The gate: two jambs on a step, a lintel cut with runes and stepped into an arch, and the
## veil standing in the opening.
static func _portal(m: ModelMeshes.Builder) -> void:
	var width: float = 3.3
	var jamb: float = 0.62
	var tall: float = 3.4
	m.box(STONE, Vector3(width, 0.22, 1.0), _at(0.0, 0.11, -0.3), PropModels.FRAME)
	for side in [-1.0, 1.0]:
		m.box(
			STONE,
			Vector3(jamb, tall, 0.72),
			_at(side * (width - jamb) * 0.5, 0.22 + tall * 0.5, -0.3)
		)
		for step in 4:
			var inward: float = (width - jamb) * 0.5 - jamb * 0.5 - 0.11 - 0.2 * float(step)
			m.box(
				STONE,
				Vector3(0.22, 0.22, 0.7),
				_at(side * inward, 0.22 + tall - 0.11 - 0.22 * float(step), -0.3)
			)
	m.box(STONE, Vector3(width, 0.6, 0.76), _at(0.0, 0.22 + tall + 0.3, -0.3))
	for index in 5:
		var x: float = -1.0 + 0.5 * float(index)
		m.box(WAX, Vector3(0.1, 0.24, 0.02), _at(x, 0.22 + tall + 0.3, 0.09), RUNE)
	# The veil, set back in the opening: what burns while the gate is open.
	var opening: float = width - jamb * 2.0
	m.box(WAX, Vector3(opening, tall, 0.04), _at(0.0, 0.22 + tall * 0.5, -0.35), VEIL)
