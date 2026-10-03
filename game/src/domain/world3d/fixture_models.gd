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

## Every kind built here. Bolts in flight are built too, one for each of eight headings; see
## [method builds].
const KINDS: Array[StringName] = [
	&"trap_armed",
	&"trap_spent",
	&"vent_armed",
	&"vent_spent",
	&"web_armed",
	&"web_torn",
	&"caltrops",
	&"jet_cold",
	&"jet_glowing",
	&"jet_roaring",
	&"ember",
	&"fire_patch",
	&"gas_cloud",
	&"web_knot",
	&"ladder_rung",
	&"web_anchor",
	&"ladder_foot",
	&"rift",
	&"gloom",
	&"sigil_armed",
	&"sigil_spent",
	&"curse_orb",
	&"lance_orb",
	&"glyph_armed",
	&"glyph_spent",
	&"inscription",
	&"portal"
]

const STONE: StringName = PropModels.STONE
const IRON: StringName = PropModels.IRON
const WAX: StringName = PropModels.WAX
const CLOTH: StringName = &"cloth"

## A trap's teeth, bright with use, and the dark plate of a sprung one.
const TEETH: Color = Color(1.5, 1.5, 1.55)
## Old blood on a plate that has already taken somebody.
const OLD_BLOOD: Color = Color(0.35, 0.08, 0.06)

## The slime a gas vent of the warrens fills with, and the bubbles it breathes through.
const SLIME: Color = Color(0.36, 0.5, 0.14)
const SLIME_BUBBLE: Color = Color(0.62, 0.78, 0.26)

## Fire, as bright as the art can make a surface: the flame of a jet, an ember.
const FIRE: Color = Color(1.9, 0.62, 0.16)
const FIRE_CORE: Color = Color(2.1, 1.25, 0.4)
const GLOWING: Color = Color(1.4, 0.45, 0.12)
## The tongues of fire left burning on the floor: lit by their own light, so held darker than
## a jet's or they burn out white.
const PATCH_FIRE: Color = Color(1.2, 0.4, 0.1)

## The Void's colours: the cold violet of a rift or a hex, its white heart, the black of its
## gloom, and how much of what is behind it the gloom hides.
const VOID_GLOW: Color = Color(1.3, 0.75, 2.2)
const VOID_CORE: Color = Color(2.0, 1.8, 2.4)
const GLOOM: Color = Color(0.04, 0.03, 0.07)
const GLOOM_OPACITY: float = 0.8

## The Ancient City's gilt, its white-gold light, and the black of a ward once it has flared.
const GILT: Color = Color(1.5, 1.2, 0.55)
const SUN: Color = Color(2.0, 1.7, 0.9)
const SUN_CORE: Color = Color(2.4, 2.3, 1.9)

## How high a web line or the rungs of a ladder are strung over what they cross, in metres.
const CLIMB_HEIGHT: float = 0.3

## The warrens' foul air, and how much of what is behind it a cloud of it hides.
const FOUL_AIR: Color = Color(0.55, 0.72, 0.22)
const CLOUD_OPACITY: float = 0.42

## Where a roaring jet's column of fire burns from, and how wide it is drawn, in metres.
const JET_FIRE: Vector3 = Vector3(0.0, 0.1, 0.0)
const JET_FIRE_WIDTH: float = 1.3

## How high a bolt flies, in metres: chest height.
const BOLT_HEIGHT: float = 1.1

## The pale thread of a web, catching the torchlight.
const SILK: Color = Color(1.25, 1.22, 1.15)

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
	if String(kind).begins_with("bolt_"):
		_bolt(m, String(kind).trim_prefix("bolt_").to_int())
		made.lying = true
		return
	match kind:
		&"trap_armed":
			_trap(m, true)
			made.lying = true
		&"trap_spent":
			_trap(m, false)
			made.lying = true
		&"vent_armed":
			_vent(m, true)
			made.lying = true
		&"vent_spent":
			_vent(m, false)
			made.lying = true
		&"web_armed":
			_web(m, true)
			made.lying = true
		&"web_torn":
			_web(m, false)
			made.lying = true
		&"caltrops":
			_caltrops(m)
			made.lying = true
		&"jet_cold", &"jet_glowing", &"jet_roaring":
			_jet(m, ["jet_cold", "jet_glowing", "jet_roaring"].find(String(kind)))
			made.lying = true
			if kind == &"jet_roaring":
				# The column of fire is the painted flame, burning out of the jet's mouth.
				made.flames = [JET_FIRE]
				made.flame_width = JET_FIRE_WIDTH
		&"ember":
			_ember(m)
			made.lying = true
		&"fire_patch":
			_fire_patch(m)
			made.lying = true
			made.fits = 64.0
		&"web_knot":
			# A knot in the web line, strung a little over the drop it crosses: the line reads as
			# a string of them, whichever way it runs.
			m.lathe(
				WAX, RemainsModels.ovoid(0.08, 0.05, 6), _at(0.0, CLIMB_HEIGHT - 0.04, 0.0), 8, SILK
			)
			for turn in [0.0, PI * 0.5]:
				m.box(
					WAX,
					Vector3(0.3, 0.015, 0.015),
					_at(0.0, CLIMB_HEIGHT, 0.0, Vector3(0.0, turn, 0.0)),
					SILK
				)
			made.lying = true
		&"web_anchor":
			m.lathe(STONE, _disc(0.28, 0.25), _at(0.0, 0.0, 0.0), 10, PropModels.FRAME)
			for turn in 6:
				var a: float = TAU * float(turn) / 6.0
				m.box(
					WAX,
					Vector3(0.36, 0.02, 0.02),
					_at(cos(a) * 0.18, 0.2, sin(a) * 0.18, Vector3(0.0, -a, 0.0)),
					SILK
				)
			made.lying = true
		&"ladder_rung":
			# A rung of a siege ladder laid across a wall, and the rails it runs between.
			m.box(PropModels.WOOD, Vector3(0.82, 0.05, 0.06), _at(0.0, CLIMB_HEIGHT, 0.0))
			for side in [-1.0, 1.0]:
				m.box(PropModels.WOOD, Vector3(0.07, 0.07, 0.8), _at(side * 0.4, CLIMB_HEIGHT, 0.0))
			made.lying = true
		&"ladder_foot":
			for side in [-1.0, 1.0]:
				m.box(PropModels.WOOD, Vector3(0.08, 0.08, 0.9), _at(side * 0.42, 0.04, 0.0))
			for rung in 2:
				m.box(
					PropModels.WOOD,
					Vector3(0.84, 0.05, 0.06),
					_at(0.0, 0.06, -0.2 + 0.4 * float(rung))
				)
			made.lying = true
		&"rift":
			_rift(m)
			made.lying = true
		&"gloom":
			_gloom(m)
			made.lying = true
			made.fits = 64.0
			made.opacity = GLOOM_OPACITY
		&"sigil_armed", &"sigil_spent":
			_sigil(m, kind == &"sigil_armed")
			made.lying = true
		&"glyph_armed", &"glyph_spent":
			_glyph(m, kind == &"glyph_armed")
			made.lying = true
		&"inscription":
			_inscription(m)
			made.lying = true
		&"lance_orb":
			m.lathe(
				WAX, RemainsModels.ovoid(0.22, 0.08, 6), _at(0.0, BOLT_HEIGHT - 0.11, 0.0), 10, SUN
			)
			m.lathe(
				WAX,
				RemainsModels.ovoid(0.1, 0.04, 6),
				_at(0.0, BOLT_HEIGHT - 0.05, 0.0),
				8,
				SUN_CORE
			)
			made.lying = true
		&"curse_orb":
			m.lathe(
				WAX,
				RemainsModels.ovoid(0.2, 0.1, 6),
				_at(0.0, BOLT_HEIGHT - 0.1, 0.0),
				10,
				VOID_GLOW
			)
			m.lathe(
				WAX,
				RemainsModels.ovoid(0.1, 0.05, 6),
				_at(0.0, BOLT_HEIGHT - 0.05, 0.0),
				8,
				VOID_CORE
			)
			made.lying = true
		&"gas_cloud":
			_gas_cloud(m)
			made.lying = true
			made.fits = 64.0
			made.opacity = CLOUD_OPACITY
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


## A gas vent: a round iron grate in a ring of stone. Ready, slime stands up through the bars
## and bubbles break on it; spent, the grate is dry and dark over an empty pit, so it reads by
## its shape as a spike plate does.
static func _vent(m: ModelMeshes.Builder, armed: bool) -> void:
	var ring: float = 0.95
	var grate: float = 0.72
	var bars: Color = Color.WHITE if armed else PropModels.SOOT
	m.lathe(STONE, _disc(ring, 0.06), _at(0.0, 0.0, 0.0), 16, PropModels.FRAME)
	var pool_top: float = 0.075 if armed else 0.02
	var pool: Color = SLIME if armed else PropModels.HOLLOW
	m.lathe(STONE, _disc(grate, pool_top), _at(0.0, 0.0, 0.0), 16, pool)
	for index in 5:
		var z: float = -0.48 + 0.24 * float(index)
		var span: float = 2.0 * sqrt(maxf(0.0, grate * grate - z * z))
		m.box(IRON, Vector3(span, 0.05, 0.06), _at(0.0, 0.085, z), bars)
	m.box(IRON, Vector3(0.06, 0.05, grate * 2.0), _at(0.0, 0.09, 0.0), bars)
	if not armed:
		return
	var bubble: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.07, 0.06), Vector2(0.0, 0.09)]
	)
	for spot in [Vector2(-0.3, 0.2), Vector2(0.25, -0.3), Vector2(0.35, 0.3), Vector2(-0.15, -0.2)]:
		m.lathe(STONE, bubble, _at(spot.x, pool_top, spot.y), 8, SLIME_BUBBLE)


## A flat round profile of [param radius] and [param height], for turning.
static func _disc(radius: float, height: float) -> PackedVector2Array:
	return PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(radius, 0.0), Vector2(radius, height), Vector2(0.0, height)]
	)


## A web strung a hand's height over the floor: eight spokes from a knot in the middle and
## rings of thread between them. Torn, a few broken spokes lie trailing on the stone.
static func _web(m: ModelMeshes.Builder, whole: bool) -> void:
	var lift: float = 0.06 if whole else 0.012
	for spoke in 8:
		if not whole and spoke % 3 == 1:
			continue
		var turn: float = TAU * float(spoke) / 8.0 + 0.2
		var reach: float = 0.9 if whole else 0.35 + 0.05 * float(spoke * 7 % 11)
		var middle: Vector3 = Vector3(cos(turn), 0.0, sin(turn)) * reach * 0.5
		m.box(
			WAX,
			Vector3(reach, 0.012, 0.012),
			_at(middle.x, lift, middle.z, Vector3(0.0, -turn, 0.0)),
			SILK
		)
	if not whole:
		return
	for ring in [0.28, 0.52, 0.78]:
		for spoke in 8:
			var a: float = TAU * float(spoke) / 8.0 + 0.2
			var b: float = a + TAU / 8.0
			var from: Vector3 = Vector3(cos(a), 0.0, sin(a)) * ring
			var to: Vector3 = Vector3(cos(b), 0.0, sin(b)) * ring
			var middle: Vector3 = (from + to) * 0.5
			var along: Vector3 = to - from
			m.box(
				WAX,
				Vector3(along.length(), 0.008, 0.008),
				_at(middle.x, lift, middle.z, Vector3(0.0, -atan2(along.z, along.x), 0.0)),
				SILK
			)


## Whether [param kind] is built here: a fixture, or a bolt at one of its eight headings.
static func builds(kind: StringName) -> bool:
	return KINDS.has(kind) or String(kind).begins_with("bolt_")


## Every bolt heading built, by name.
static func bolt_kinds() -> Array[StringName]:
	var found: Array[StringName] = []
	for heading in 8:
		found.append(StringName("bolt_%d" % heading))
	return found


## Iron caltrops scattered over the stone, each a point up and three on the floor.
static func _caltrops(m: ModelMeshes.Builder) -> void:
	for spot in [
		Vector2(-0.55, -0.5),
		Vector2(0.1, -0.62),
		Vector2(0.6, -0.3),
		Vector2(-0.3, 0.05),
		Vector2(0.3, 0.2),
		Vector2(-0.62, 0.55),
		Vector2(0.0, 0.62),
		Vector2(0.62, 0.5)
	]:
		var turn: float = spot.x * 3.1 + spot.y * 1.7
		for leg in 3:
			var a: float = turn + TAU * float(leg) / 3.0
			m.box(
				IRON,
				Vector3(0.22, 0.035, 0.035),
				_at(spot.x + cos(a) * 0.09, 0.02, spot.y + sin(a) * 0.09, Vector3(0.0, -a, 0.3)),
				TEETH
			)
		m.box(IRON, Vector3(0.035, 0.2, 0.035), _at(spot.x, 0.1, spot.y), TEETH)


## A bolt in flight at chest height along heading [param heading] of eight: shaft, head and
## fletching. It lies over the floor its picture covers, raised to where it flies.
static func _bolt(m: ModelMeshes.Builder, heading: int) -> void:
	var turn: float = TAU * float(heading) / 8.0
	var basis: Vector3 = Vector3(0.0, -turn, 0.0)
	var along: Vector3 = Vector3(cos(turn), 0.0, sin(turn))
	m.box(WAX, Vector3(0.62, 0.04, 0.04), _at(0.0, BOLT_HEIGHT, 0.0, basis), Color(0.75, 0.6, 0.42))
	var tip: Vector3 = along * 0.34
	m.box(IRON, Vector3(0.09, 0.06, 0.06), _at(tip.x, BOLT_HEIGHT, tip.z, basis), TEETH)
	var fletch: Vector3 = -along * 0.26
	m.box(
		WAX,
		Vector3(0.12, 0.004, 0.1),
		_at(fletch.x, BOLT_HEIGHT, fletch.z, basis),
		PropModels.IVORY
	)


## A flame jet: a round iron mouth in a ring of scorched stone. [param heat] is nought
## cold, one glowing, two roaring, when a column of fire stands out of it head high.
static func _jet(m: ModelMeshes.Builder, heat: int) -> void:
	m.lathe(STONE, _disc(0.85, 0.05), _at(0.0, 0.0, 0.0), 16, PropModels.SOOT)
	m.lathe(IRON, _disc(0.45, 0.1), _at(0.0, 0.0, 0.0), 12, PropModels.SOOT)
	var mouth: Color = [PropModels.HOLLOW, GLOWING, FIRE_CORE][heat]
	m.lathe(WAX, _disc(0.3, 0.11), _at(0.0, 0.0, 0.0), 12, mouth)
	if heat < 2:
		return
	# The coals in its mouth; the fire itself is the drawn flame seated over them.
	m.lathe(WAX, _disc(0.36, 0.13), _at(0.0, 0.0, 0.0), 12, FIRE)


## An ember in flight at chest height: a ball of fire.
static func _ember(m: ModelMeshes.Builder) -> void:
	m.lathe(WAX, RemainsModels.ovoid(0.22, 0.11, 6), _at(0.0, BOLT_HEIGHT - 0.11, 0.0), 10, FIRE)
	m.lathe(
		WAX, RemainsModels.ovoid(0.12, 0.06, 6), _at(0.0, BOLT_HEIGHT - 0.06, 0.0), 8, FIRE_CORE
	)


## Fire left burning on the floor: scorched stone, coals, and tongues of flame of different
## heights standing up out of them.
static func _fire_patch(m: ModelMeshes.Builder) -> void:
	m.lathe(STONE, _disc(1.0, 0.02), _at(0.0, 0.0, 0.0), 14, PropModels.SOOT)
	m.lathe(WAX, _disc(0.75, 0.035), _at(0.0, 0.0, 0.0), 12, GLOWING.darkened(0.2))
	for tongue in [
		Vector3(-0.45, 0.5, -0.2),
		Vector3(0.0, 0.75, -0.5),
		Vector3(0.5, 0.45, -0.1),
		Vector3(-0.2, 0.6, 0.35),
		Vector3(0.3, 0.55, 0.4),
		Vector3(0.05, 0.9, 0.0)
	]:
		var flame: PackedVector2Array = PackedVector2Array(
			[
				Vector2(0.0, 0.0),
				Vector2(0.14, 0.05),
				Vector2(0.1, tongue.y * 0.6),
				Vector2(0.0, tongue.y)
			]
		)
		m.lathe(WAX, flame, _at(tongue.x, 0.03, tongue.z), 8, PATCH_FIRE)


## A cloud of foul air hanging over the floor, built for a picture two metres across and drawn
## as wide as the cloud spreads: overlapping puffs, thickest in the middle, seen through.
static func _gas_cloud(m: ModelMeshes.Builder) -> void:
	for puff in [
		Vector4(0.0, 0.0, 0.62, 0.55),
		Vector4(-0.45, -0.25, 0.42, 0.4),
		Vector4(0.45, -0.2, 0.44, 0.42),
		Vector4(-0.3, 0.4, 0.4, 0.36),
		Vector4(0.35, 0.38, 0.38, 0.34),
		Vector4(0.0, -0.55, 0.36, 0.3)
	]:
		var shape: PackedVector2Array = RemainsModels.ovoid(puff.w, puff.z, 8)
		m.lathe(WAX, shape, _at(puff.x, 0.05, puff.y), 12, FOUL_AIR)


## A rift: a tear in the floor, a black heart in a ring of violet light, shards of the
## world turning slowly over it.
static func _rift(m: ModelMeshes.Builder) -> void:
	var ring: PackedVector2Array = PackedVector2Array()
	for step in 9:
		var a: float = TAU * float(step) / 8.0
		ring.append(Vector2(0.62 + cos(a) * 0.08, 0.06 + sin(a) * 0.05))
	m.lathe(WAX, ring, _at(0.0, 0.0, 0.0), 18, VOID_GLOW)
	m.lathe(WAX, _disc(0.6, 0.012), _at(0.0, 0.0, 0.0), 16, GLOOM)
	for shard in [Vector3(0.3, 0.5, 0.1), Vector3(-0.25, 0.8, -0.2), Vector3(0.05, 1.1, 0.25)]:
		m.box(
			STONE,
			Vector3(0.12, 0.18, 0.04),
			_at(shard.x, shard.y, shard.z, Vector3(shard.y, shard.x * 3.0, 0.4)),
			PropModels.FRAME
		)


## The Void's gloom: a low pall of black hanging over the floor, built for a picture two metres
## across and drawn as wide as the patch, seen through at its edges.
static func _gloom(m: ModelMeshes.Builder) -> void:
	# Low and flat, and rough so it takes no shine: a pall lying on the stone, not boulders.
	for puff in [
		Vector4(0.0, 0.0, 0.72, 0.16),
		Vector4(-0.5, -0.2, 0.48, 0.12),
		Vector4(0.5, 0.25, 0.48, 0.12),
		Vector4(-0.25, 0.5, 0.42, 0.1),
		Vector4(0.3, -0.5, 0.42, 0.1)
	]:
		m.lathe(CLOTH, RemainsModels.ovoid(puff.w, puff.z, 8), _at(puff.x, 0.01, puff.y), 12, GLOOM)


## A curse sigil cut into a stone disc: a star in a ring of runes, picked out in violet while it
## waits and cracked and dull once spent.
static func _sigil(m: ModelMeshes.Builder, armed: bool) -> void:
	var cut: Color = VOID_GLOW if armed else PropModels.SOOT
	m.lathe(STONE, _disc(0.85, 0.03), _at(0.0, 0.0, 0.0), 16, PropModels.FRAME)
	for point in 5:
		var a: float = TAU * float(point) / 5.0 - PI * 0.5
		var b: float = TAU * float(point + 2) / 5.0 - PI * 0.5
		var from: Vector3 = Vector3(cos(a), 0.0, sin(a)) * 0.55
		var to: Vector3 = Vector3(cos(b), 0.0, sin(b)) * 0.55
		var middle: Vector3 = (from + to) * 0.5
		var along: Vector3 = to - from
		m.box(
			WAX,
			Vector3(along.length(), 0.01, 0.035),
			_at(middle.x, 0.035, middle.z, Vector3(0.0, -atan2(along.z, along.x), 0.0)),
			cut
		)
	for rune in 10:
		var r: float = TAU * float(rune) / 10.0
		m.box(WAX, Vector3(0.05, 0.01, 0.08), _at(cos(r) * 0.72, 0.035, sin(r) * 0.72), cut)
	if not armed:
		m.box(
			STONE,
			Vector3(1.6, 0.012, 0.03),
			_at(0.0, 0.036, 0.0, Vector3(0.0, 0.6, 0.0)),
			PropModels.HOLLOW
		)


## A ward of the Ancient City: a stone disc with a square in a ring and an eye in the middle,
## its lines gilt while it waits and burnt black once it has flared.
static func _glyph(m: ModelMeshes.Builder, armed: bool) -> void:
	var cut: Color = GILT if armed else PropModels.SOOT
	m.lathe(STONE, _disc(0.85, 0.03), _at(0.0, 0.0, 0.0), 16, PropModels.FRAME)
	var ring: PackedVector2Array = PackedVector2Array(
		[Vector2(0.7, 0.03), Vector2(0.76, 0.03), Vector2(0.76, 0.045), Vector2(0.7, 0.045)]
	)
	m.lathe(WAX, ring, _at(0.0, 0.0, 0.0), 20, cut)
	for side in 4:
		var turn: float = TAU * float(side) / 4.0 + PI * 0.25
		var middle: Vector3 = Vector3(cos(turn), 0.0, sin(turn)) * 0.32
		m.box(
			WAX,
			Vector3(0.9, 0.012, 0.035),
			_at(middle.x, 0.04, middle.z, Vector3(0.0, -turn + PI * 0.5, 0.0)),
			cut
		)
	m.lathe(
		WAX,
		RemainsModels.ovoid(0.28, 0.1, 6),
		_at(0.0, 0.02, 0.0, Vector3(0.0, 0.0, PI * 0.5)),
		8,
		cut
	)


## An inscription: a worn tablet set into the floor, lines of gilt script across its face.
static func _inscription(m: ModelMeshes.Builder) -> void:
	m.box(STONE, Vector3(1.1, 0.06, 0.9), _at(0.0, 0.03, 0.0), PropModels.FRAME)
	for row in 5:
		var z: float = -0.3 + float(row) * 0.15
		var x: float = -0.42
		while x < 0.4:
			var long: float = 0.06 + fmod(absf(x) * 7.0 + float(row) * 0.3, 0.12)
			m.box(WAX, Vector3(long, 0.01, 0.04), _at(x + long * 0.5, 0.065, z), GILT)
			x += long + 0.05
