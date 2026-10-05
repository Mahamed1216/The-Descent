class_name PropModels
extends RefCounted
## The furniture of a floor as solid models: what each painted prop and fixture is built
## from, in the 3D picture, in place of the picture of it.
##
## A model stands for one painted kind, named as [PropPainter] or [FixturePainter] names it,
## so a broken crate, an opened tomb and an emptied urn are kinds of their own and the 3D
## view swaps one model for the next exactly when the 2D world swaps its picture. Nothing
## about when a crate breaks is taught here a second time.
##
## Everything is in metres. A model stands on the spot its painted art stands on: the middle
## of the front edge of its footprint for a prop, which reaches back north from there, and
## the middle of its foot for a brazier, whose light burns over that spot. East is x, up is
## y, and north is minus z, as [WorldSpace] lays the floor out. Sizes are those of the real
## thing rather than of the painting, whose front and top were drawn as one picture.
##
## A model with fire in it says where each fire burns and how wide, so the 3D view can set
## the game's flames in its bowl or on its candles instead of where the painting had them.
##
## No model throws a shadow. A prop never blocks light or sight in the game (see
## [PropDefinition]), and a statue two and a half metres tall beside a brazier burning at a
## man's height would black out half the room the game says that brazier lights, with the
## creatures in it. Models are lit and shaded by every light, which is what gives them their
## shape, and darkened where they meet the floor by ambient occlusion.

## Every kind that has a model.
const KINDS: Array[StringName] = [
	&"crate",
	&"crate_broken",
	&"barrel",
	&"barrel_broken",
	&"urn",
	&"urn_spent",
	&"brazier",
	&"sarcophagus",
	&"sarcophagus_open",
	&"tomb",
	&"tomb_open",
	&"statue",
	&"candelabra",
	&"candles",
]

## Finishes, as [WorldMaterials] knows them.
const WOOD: StringName = &"planks"
const IRON: StringName = &"iron"
const STONE: StringName = &"carved"
const CLAY: StringName = &"clay"
const WAX: StringName = &"wax"
const ROCK: StringName = &"rock"

## Tints for the darker and paler parts of a finish.
const FRAME: Color = Color(0.62, 0.56, 0.5)
const RECESS: Color = Color(0.42, 0.42, 0.44)
const HOLLOW: Color = Color(0.18, 0.16, 0.15)
const IVORY: Color = Color(1.0, 0.94, 0.8)
## The iron of a brazier, blackened by its fire.
const SOOT: Color = Color(0.4, 0.37, 0.35)

## Coals: nearly black, so the fire over them does not light them pale as ash, and glowing
## this colour this brightly while the fire burns.
const EMBERS: Color = Color(0.12, 0.08, 0.06)
const EMBER_GLOW: Color = Color(1.0, 0.36, 0.1)
const EMBER_ENERGY: float = 1.4

## The candelabrum's and the candles' flames, in pixels from their anchor, as their prop
## definitions place them; `prop_models_test.gd` holds the two to each other.
const CANDELABRA_FLAMES: Array[Vector2] = [Vector2(-10, -59), Vector2(0, -65), Vector2(10, -59)]
const CANDLE_FLAMES: Array[Vector2] = [Vector2(-6, -16), Vector2(1, -22), Vector2(8, -14)]

## How far back from its anchor the candelabrum's stem and the candles stand, in metres.
const CANDELABRA_DEPTH: float = 0.09
const CANDLES_DEPTH: float = 0.12

## Where a brazier's fire burns, and how wide it is drawn, in metres.
const BRAZIER_FIRE: Vector3 = Vector3(0.0, 1.17, 0.0)
## As wide as the bed of coals: a flame is widest and white hot at its root, and drawn any
## wider it fills the bowl with white.
const BRAZIER_FIRE_WIDTH: float = 0.55
const CANDLE_FIRE_WIDTH: float = 0.14

static var _built: Dictionary = {}


## One model: its mesh, what each surface of it is made of and tinted, and its fires.
class PropModel:
	extends RefCounted

	var mesh: ArrayMesh = null
	var finishes: Array[StringName] = []
	var tints: Array[Color] = []
	## Where each fire burns, in metres from the anchor, in the order the 2D world draws its
	## flames.
	var flames: Array[Vector3] = []
	## How wide each fire is drawn, in metres.
	var flame_width: float = 0.0
	## The surfaces that glow while its fire burns: the coals in a brazier.
	var embers: Array[int] = []
	## Whether it hangs on a wall: built with its back to the wall at z nought and facing
	## south, and hung on the face of the wall nearest its anchor, turned to face the room.
	var hung: bool = false
	## Whether it is held in a hand, and so stood where the camera sees the hand on a
	## character's card; see [HeldModels].
	var held: bool = false
	## How a held thing is carried, as [enum HeldModels.Carry], and where on it the hand or
	## the strap holds it, in metres from its foot.
	var carry: int = 0
	var grip: Vector3 = Vector3.ZERO
	## Whether it lies on the floor, built centred on its anchor: the middle of the floor its
	## picture covers. See [RemainsModels].
	var lying: bool = false
	## For a lying model, how wide a picture it is built for, in the plane's pixels: drawn the
	## width of the picture it stands for, larger or smaller, when that is not nought. A
	## cloud or a fire is drawn as wide as it spreads.
	var fits: float = 0.0
	## How much of what is behind it it hides: below one for something seen through, a cloud.
	var opacity: float = 1.0
	## The colour and brightness its glowing surfaces burn with: a brazier's coals, or the
	## veil in the extraction gate.
	var glow: Color = PropModels.EMBER_GLOW
	var glow_energy: float = PropModels.EMBER_ENERGY
	## How tall it stands from its foot, in metres, which a held model is scaled from.
	var height: float = 0.0
	## How thick it is front to back, in metres.
	var depth: float = 0.0


## Whether [param kind] is built as a model.
static func has_model(kind: StringName) -> bool:
	if not _has_own_model(kind):
		# An item drawn as another's model; see [ItemLooks].
		var looks_like: StringName = ItemLooks.resolve(kind)
		return looks_like != kind and _has_own_model(looks_like)
	return true


static func _has_own_model(kind: StringName) -> bool:
	return (
		KINDS.has(kind)
		or FurnitureModels.KINDS.has(kind)
		or HungModels.KINDS.has(kind)
		or HeldModels.builds(kind)
		or RemainsModels.KINDS.has(kind)
		or LootModels.builds(kind)
		or FixtureModels.builds(kind)
		or CraftModels.builds(kind)
	)


## Every kind that has a model, built here or by [FurnitureModels], [HungModels],
## [HeldModels], [RemainsModels], [LootModels] or [FixtureModels].
static func all_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = KINDS.duplicate()
	kinds.append_array(FurnitureModels.KINDS)
	kinds.append_array(HungModels.KINDS)
	kinds.append_array(HeldModels.all_kinds())
	kinds.append_array(RemainsModels.KINDS)
	kinds.append_array(LootModels.kinds())
	kinds.append_array(CraftModels.KINDS)
	kinds.append_array(FixtureModels.KINDS)
	kinds.append_array(FixtureModels.bolt_kinds())
	return kinds


## The model for [param kind], built once and shared, or null when it has none.
static func model_of(kind: StringName) -> PropModel:
	if not has_model(kind):
		return null
	if not _has_own_model(kind):
		kind = ItemLooks.resolve(kind)
	if not _built.has(kind):
		_built[kind] = _build(kind)
	return _built[kind]


## A flame given in a definition's pixels, as a point in metres from the anchor, [param depth]
## metres back from it.
static func flame_point(flame: Vector2, depth: float) -> Vector3:
	return Vector3(WorldSpace.metres(flame.x), WorldSpace.metres(-flame.y), -depth)


static func _build(kind: StringName) -> PropModel:
	var builder: ModelMeshes.Builder = ModelMeshes.Builder.new()
	var made: PropModel = PropModel.new()
	match kind:
		&"crate":
			_crate(builder)
		&"crate_broken":
			_crate_broken(builder)
		&"barrel":
			_barrel(builder)
		&"barrel_broken":
			_barrel_broken(builder)
		&"urn":
			_urn(builder)
		&"urn_spent":
			_urn_spent(builder)
		&"brazier":
			_brazier(builder)
			made.flames = [BRAZIER_FIRE]
			made.flame_width = BRAZIER_FIRE_WIDTH
		&"sarcophagus":
			_sarcophagus(builder, false)
		&"sarcophagus_open":
			_sarcophagus(builder, true)
		&"tomb":
			_tomb(builder, false)
		&"tomb_open":
			_tomb(builder, true)
		&"statue":
			_statue(builder)
		&"candelabra":
			made.flames = _candelabra(builder)
			made.flame_width = CANDLE_FIRE_WIDTH
		&"candles":
			made.flames = _candles(builder)
			made.flame_width = CANDLE_FIRE_WIDTH
		_:
			if FurnitureModels.KINDS.has(kind):
				FurnitureModels.build(kind, builder)
			elif HungModels.KINDS.has(kind):
				HungModels.build(kind, builder, made)
			elif HeldModels.builds(kind):
				HeldModels.build(kind, builder, made)
			elif RemainsModels.KINDS.has(kind):
				RemainsModels.build(kind, builder)
				made.lying = true
			elif LootModels.builds(kind):
				LootModels.build(kind, builder)
				made.lying = true
			elif CraftModels.builds(kind):
				CraftModels.build(kind, builder)
				made.lying = true
			elif FixtureModels.builds(kind):
				FixtureModels.build(kind, builder, made)
	made.mesh = builder.commit()
	made.finishes = builder.finishes()
	made.tints = builder.tints()
	for surface in made.tints.size():
		if made.tints[surface] in [EMBERS, HeldModels.LANTERN_GLASS, FixtureModels.VEIL]:
			made.embers.append(surface)
	made.depth = made.mesh.get_aabb().size.z
	return made


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## A crate of boards in a darker frame, braced across its front.
static func _crate(m: ModelMeshes.Builder) -> void:
	var width: float = 1.3
	var depth: float = 0.82
	var height: float = 0.82
	var post: float = 0.08
	var half: float = width * 0.5 - post * 0.5
	var back: float = -depth + post * 0.5
	var front: float = -post * 0.5
	m.box(
		WOOD,
		Vector3(width - post, height - post, depth - post),
		_at(0.0, height * 0.5, -depth * 0.5)
	)
	for x in [-half, half]:
		for z in [front, back]:
			m.box(WOOD, Vector3(post, height, post), _at(x, height * 0.5, z), FRAME)
	for y in [post * 0.5, height - post * 0.5]:
		for z in [front, back]:
			m.box(WOOD, Vector3(width, post, post), _at(0.0, y, z), FRAME)
		for x in [-half, half]:
			m.box(WOOD, Vector3(post, post, depth), _at(x, y, -depth * 0.5), FRAME)
	var span: Vector2 = Vector2(width - post * 2.0, height - post * 2.0)
	m.box(
		WOOD,
		Vector3(span.length(), post * 0.8, post * 0.6),
		_at(0.0, height * 0.5, 0.0, Vector3(0.0, 0.0, span.angle())),
		FRAME
	)


## What is left of a crate once it is broken open: its floor, a wall or two, and boards.
static func _crate_broken(m: ModelMeshes.Builder) -> void:
	m.box(WOOD, Vector3(1.15, 0.05, 0.75), _at(0.0, 0.025, -0.42))
	m.box(WOOD, Vector3(1.15, 0.38, 0.06), _at(0.0, 0.2, -0.78, Vector3(-0.18, 0.0, 0.0)))
	m.box(WOOD, Vector3(0.06, 0.26, 0.7), _at(-0.6, 0.14, -0.42, Vector3(0.0, 0.0, 0.3)), FRAME)
	m.box(WOOD, Vector3(1.0, 0.035, 0.16), _at(0.2, 0.07, -0.05, Vector3(0.0, 0.35, 0.06)))
	m.box(WOOD, Vector3(0.85, 0.035, 0.16), _at(0.5, 0.05, -0.55, Vector3(0.0, -0.9, 0.0)))
	m.box(WOOD, Vector3(0.7, 0.035, 0.14), _at(-0.2, 0.16, -0.32, Vector3(0.25, 1.2, 0.2)))
	m.box(
		WOOD, Vector3(0.08, 0.72, 0.08), _at(-0.1, 0.05, 0.14, Vector3(0.0, 0.4, PI * 0.5)), FRAME
	)


## The staves of a barrel, as a profile up its side from its foot.
static func _barrel_side() -> PackedVector2Array:
	return PackedVector2Array(
		[
			Vector2(0.35, 0.0),
			Vector2(0.405, 0.14),
			Vector2(0.435, 0.32),
			Vector2(0.445, 0.52),
			Vector2(0.435, 0.72),
			Vector2(0.405, 0.9),
			Vector2(0.35, 1.04),
		]
	)


## How wide a profile is at [param height], between the points either side of it.
static func _radius_at(profile: PackedVector2Array, height: float) -> float:
	for index in range(1, profile.size()):
		var low: Vector2 = profile[index - 1]
		var high: Vector2 = profile[index]
		if height <= high.y and high.y > low.y:
			return lerpf(low.x, high.x, clampf((height - low.y) / (high.y - low.y), 0.0, 1.0))
	return profile[profile.size() - 1].x


## A barrel of staves bound in four iron hoops, its head sunk inside its rim.
static func _barrel(m: ModelMeshes.Builder) -> void:
	var side: PackedVector2Array = _barrel_side()
	var depth: float = 0.45
	var place: Transform3D = _at(0.0, 0.0, -depth)
	var whole: PackedVector2Array = side.duplicate()
	whole.append_array(
		PackedVector2Array([Vector2(0.32, 1.04), Vector2(0.32, 1.0), Vector2(0.0, 1.0)])
	)
	m.lathe(WOOD, whole, place)
	for middle in [0.13, 0.36, 0.68, 0.91]:
		_hoop(m, side, middle, place)


## An iron band round a turned shape at [param middle] metres up it.
static func _hoop(
	m: ModelMeshes.Builder, side: PackedVector2Array, middle: float, place: Transform3D
) -> void:
	var low: float = middle - 0.035
	var high: float = middle + 0.035
	var outer: float = maxf(_radius_at(side, low), _radius_at(side, high)) + 0.012
	(
		m
		. lathe(
			IRON,
			PackedVector2Array(
				[
					Vector2(outer - 0.03, low),
					Vector2(outer, low),
					Vector2(outer, high),
					Vector2(outer - 0.03, high),
				]
			),
			place
		)
	)


## A ring lying round [param radius] metres, its iron [param thickness] thick: a hoop that
## has come off.
static func _ring(radius: float, thickness: float) -> PackedVector2Array:
	var ring: PackedVector2Array = PackedVector2Array()
	for step in 9:
		var turn: float = -PI * 0.5 + TAU * float(step) / 8.0
		ring.append(Vector2(radius + cos(turn) * thickness, thickness + sin(turn) * thickness))
	return ring


## A burst barrel: its foot still standing, two staves still up, the rest about it.
static func _barrel_broken(m: ModelMeshes.Builder) -> void:
	var place: Transform3D = _at(0.0, 0.0, -0.45)
	(
		m
		. lathe(
			WOOD,
			PackedVector2Array(
				[
					Vector2(0.35, 0.0),
					Vector2(0.405, 0.14),
					Vector2(0.42, 0.24),
					Vector2(0.385, 0.24),
					Vector2(0.33, 0.05),
					Vector2(0.0, 0.05),
				]
			),
			place
		)
	)
	_hoop(m, _barrel_side(), 0.13, place)
	for turn in [1.9, 3.7]:
		var foot: Vector3 = ModelMeshes.turned(Vector2(0.41, 0.0), turn)
		m.box(
			WOOD,
			Vector3(0.03, 0.5, 0.11),
			place * _at(foot.x, 0.38, foot.z, Vector3(0.0, turn, -0.16))
		)
	m.box(WOOD, Vector3(0.11, 0.03, 0.75), _at(0.5, 0.02, 0.05, Vector3(0.0, 0.8, 0.0)))
	m.box(WOOD, Vector3(0.11, 0.03, 0.6), _at(-0.55, 0.02, -0.25, Vector3(0.0, -0.4, 0.0)))
	m.lathe(IRON, _ring(0.43, 0.016), _at(0.25, 0.0, 0.3, Vector3(0.06, 0.0, 0.0)))
	m.lathe(
		WOOD,
		PackedVector2Array([Vector2(0.32, 0.0), Vector2(0.32, 0.04), Vector2(0.0, 0.04)]),
		_at(-0.3, 0.0, 0.35, Vector3(0.0, 0.0, 0.08))
	)


## The outside of an urn, foot to lip.
static func _urn_body() -> PackedVector2Array:
	return PackedVector2Array(
		[
			Vector2(0.22, 0.0),
			Vector2(0.3, 0.05),
			Vector2(0.44, 0.22),
			Vector2(0.5, 0.42),
			Vector2(0.47, 0.6),
			Vector2(0.37, 0.78),
			Vector2(0.27, 0.87),
			Vector2(0.26, 0.92),
			Vector2(0.33, 0.97),
			Vector2(0.34, 1.02),
			Vector2(0.29, 1.02),
		]
	)


## A tall clay urn with a pale band round its belly and a dark mouth.
static func _urn(m: ModelMeshes.Builder) -> void:
	var place: Transform3D = _at(0.0, 0.0, -0.3)
	m.lathe(CLAY, _urn_body(), place)
	m.lathe(
		CLAY,
		PackedVector2Array(
			[Vector2(0.29, 1.02), Vector2(0.25, 0.94), Vector2(0.22, 0.8), Vector2(0.0, 0.8)]
		),
		place,
		ModelMeshes.SEGMENTS,
		HOLLOW
	)
	m.lathe(
		STONE,
		PackedVector2Array(
			[Vector2(0.48, 0.47), Vector2(0.503, 0.47), Vector2(0.503, 0.53), Vector2(0.48, 0.53)]
		),
		place,
		ModelMeshes.SEGMENTS,
		IVORY
	)


## An urn broken open: the bottom of it standing, hollow, and shards round it.
static func _urn_spent(m: ModelMeshes.Builder) -> void:
	var place: Transform3D = _at(0.0, 0.0, -0.3)
	(
		m
		. lathe(
			CLAY,
			PackedVector2Array(
				[
					Vector2(0.22, 0.0),
					Vector2(0.3, 0.05),
					Vector2(0.44, 0.22),
					Vector2(0.5, 0.42),
					Vector2(0.495, 0.5),
					Vector2(0.47, 0.5),
				]
			),
			place
		)
	)
	m.lathe(
		CLAY,
		PackedVector2Array(
			[Vector2(0.47, 0.5), Vector2(0.42, 0.22), Vector2(0.27, 0.06), Vector2(0.0, 0.06)]
		),
		place,
		ModelMeshes.SEGMENTS,
		HOLLOW
	)
	m.box(CLAY, Vector3(0.22, 0.025, 0.16), _at(0.55, 0.013, 0.12, Vector3(0.0, 0.5, 0.0)))
	m.box(CLAY, Vector3(0.18, 0.025, 0.14), _at(-0.52, 0.013, 0.02, Vector3(0.0, 2.0, 0.1)))
	m.box(CLAY, Vector3(0.2, 0.025, 0.15), _at(0.18, 0.013, 0.42, Vector3(0.0, -0.7, 0.0)))
	m.box(CLAY, Vector3(0.25, 0.02, 0.18), _at(-0.25, 0.09, 0.32, Vector3(0.5, 0.3, 0.0)))


## A tall iron brazier: a bowl of coals on three splayed legs braced by a ring.
static func _brazier(m: ModelMeshes.Builder) -> void:
	var bowl_foot: float = 0.98
	for step in 3:
		var turn: float = PI * 0.5 + TAU * float(step) / 3.0
		var foot: Vector3 = ModelMeshes.turned(Vector2(0.42, 0.0), turn)
		var top: Vector3 = ModelMeshes.turned(Vector2(0.12, bowl_foot), turn)
		var run: Vector3 = top - foot
		var leg: Basis = Basis(Quaternion(Vector3.UP, run.normalized()))
		var middle: Transform3D = Transform3D(leg, (foot + top) * 0.5)
		m.box(IRON, Vector3(0.06, run.length(), 0.06), middle, SOOT)
		m.box(IRON, Vector3(0.13, 0.04, 0.13), _at(foot.x, 0.02, foot.z), SOOT)
	m.lathe(IRON, _ring(0.31, 0.018), _at(0.0, 0.34, 0.0), ModelMeshes.SEGMENTS, SOOT)
	var bowl: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, bowl_foot),
			Vector2(0.14, bowl_foot),
			Vector2(0.36, 1.12),
			Vector2(0.47, 1.24),
			Vector2(0.48, 1.27),
			Vector2(0.44, 1.27),
		]
	)
	m.lathe(IRON, bowl, Transform3D.IDENTITY, ModelMeshes.SEGMENTS, SOOT)
	# Inside, caked black with soot: polished iron a hand under the fire would glare white.
	var inside: PackedVector2Array = PackedVector2Array(
		[Vector2(0.44, 1.27), Vector2(0.36, 1.17), Vector2(0.12, 1.06), Vector2(0.0, 1.06)]
	)
	m.lathe(ROCK, inside, Transform3D.IDENTITY, ModelMeshes.SEGMENTS, HOLLOW)
	m.lathe(
		ROCK,
		PackedVector2Array([Vector2(0.3, 1.13), Vector2(0.2, 1.17), Vector2(0.0, 1.18)]),
		Transform3D.IDENTITY,
		ModelMeshes.SEGMENTS,
		EMBERS
	)


## A stone coffin on a plinth, an effigy's sword carved on its lid; opened, the lid is slid
## aside over a hollow with bones in it.
static func _sarcophagus(m: ModelMeshes.Builder, opened: bool) -> void:
	m.box(STONE, Vector3(2.7, 0.12, 1.25), _at(0.0, 0.06, -0.62))
	var chest: Vector3 = Vector3(2.55, 0.68, 1.1)
	_chest(m, chest, 0.12, -0.6, opened)
	for x in [-0.62, 0.62]:
		m.box(STONE, Vector3(0.95, 0.36, 0.02), _at(x, 0.46, -0.045), RECESS)
	var lid: Transform3D = _at(0.0, 0.88, -0.6)
	if opened:
		lid = _at(0.38, 0.9, -0.22, Vector3(0.0, 0.24, -0.05))
	_lid(m, Vector3(2.68, 0.16, 1.22), lid)


## An altar tomb: a stepped plinth under a great chest with a carved lid; opened, as the
## sarcophagus is.
static func _tomb(m: ModelMeshes.Builder, opened: bool) -> void:
	m.box(STONE, Vector3(3.2, 0.2, 1.6), _at(0.0, 0.1, -0.8))
	m.box(STONE, Vector3(3.0, 0.15, 1.45), _at(0.0, 0.275, -0.8), RECESS.lightened(0.4))
	var chest: Vector3 = Vector3(2.75, 0.75, 1.25)
	_chest(m, chest, 0.35, -0.8, opened)
	for x in [-0.68, 0.68]:
		m.box(STONE, Vector3(1.0, 0.42, 0.02), _at(x, 0.72, -0.165), RECESS)
	var lid: Transform3D = _at(0.0, 1.19, -0.8)
	if opened:
		lid = _at(0.42, 1.21, -0.38, Vector3(0.0, 0.22, -0.05))
	_lid(m, Vector3(2.9, 0.18, 1.38), lid)


## The chest of a coffin, [param size] metres, standing on [param bottom] and centred
## [param middle] metres back: whole, or hollow with bones in it when [param opened].
static func _chest(
	m: ModelMeshes.Builder, size: Vector3, bottom: float, middle: float, opened: bool
) -> void:
	var up: float = bottom + size.y * 0.5
	if not opened:
		m.box(STONE, size, _at(0.0, up, middle))
		return
	var wall: float = 0.1
	var front: float = middle + size.z * 0.5 - wall * 0.5
	var back: float = middle - size.z * 0.5 + wall * 0.5
	var inner: float = size.z - wall * 2.0
	m.box(STONE, Vector3(size.x, size.y, wall), _at(0.0, up, front))
	m.box(STONE, Vector3(size.x, size.y, wall), _at(0.0, up, back))
	for x in [-size.x * 0.5 + wall * 0.5, size.x * 0.5 - wall * 0.5]:
		m.box(STONE, Vector3(wall, size.y, inner), _at(x, up, middle))
	var floor_at: float = bottom + size.y * 0.3
	m.box(STONE, Vector3(size.x - wall * 2.0, 0.04, inner), _at(0.0, floor_at, middle), HOLLOW)
	m.box(STONE, Vector3(0.18, 0.13, 0.2), _at(-size.x * 0.32, floor_at + 0.08, middle), IVORY)
	m.box(
		STONE,
		Vector3(0.55, 0.05, 0.06),
		_at(0.05, floor_at + 0.05, middle + 0.12, Vector3(0.0, 0.3, 0.0)),
		IVORY
	)
	m.box(
		STONE,
		Vector3(0.45, 0.05, 0.06),
		_at(0.4, floor_at + 0.05, middle - 0.15, Vector3(0.0, -0.5, 0.0)),
		IVORY
	)


## A coffin lid [param size] metres, placed by [param place], with a sword carved on it.
static func _lid(m: ModelMeshes.Builder, size: Vector3, place: Transform3D) -> void:
	m.box(STONE, size, place)
	var top: float = size.y * 0.5 + 0.025
	var length: float = size.x * 0.56
	m.box(STONE, Vector3(length, 0.05, 0.12), place * _at(-0.05 * size.x, top, 0.0), IVORY)
	var guard: float = length * 0.5 - 0.05 * size.x
	m.box(STONE, Vector3(0.08, 0.05, 0.42), place * _at(guard + 0.04, top, 0.0), IVORY)
	m.box(STONE, Vector3(0.26, 0.05, 0.07), place * _at(guard + 0.21, top, 0.0), IVORY)
	m.box(STONE, Vector3(0.09, 0.06, 0.11), place * _at(guard + 0.37, top, 0.0), IVORY)


## A hooded figure in a robe on a plinth, its hands folded, its face in shadow.
static func _statue(m: ModelMeshes.Builder) -> void:
	var tint: Color = Color(0.82, 0.82, 0.84)
	m.box(STONE, Vector3(1.05, 0.5, 0.9), _at(0.0, 0.25, -0.45), tint)
	m.box(STONE, Vector3(1.15, 0.08, 1.0), _at(0.0, 0.54, -0.45), tint)
	var stand: float = 0.58
	var oval: Basis = Basis.from_scale(Vector3(1.0, 1.0, 0.75))
	(
		m
		. lathe(
			STONE,
			PackedVector2Array(
				[
					Vector2(0.42, 0.0),
					Vector2(0.4, 0.3),
					Vector2(0.34, 0.8),
					Vector2(0.3, 1.2),
					Vector2(0.33, 1.42),
					Vector2(0.3, 1.54),
					Vector2(0.12, 1.62),
					Vector2(0.0, 1.62),
				]
			),
			Transform3D(oval, Vector3(0.0, stand, -0.45)),
			ModelMeshes.SEGMENTS,
			tint
		)
	)
	(
		m
		. lathe(
			STONE,
			PackedVector2Array(
				[
					Vector2(0.0, 0.0),
					Vector2(0.19, 0.05),
					Vector2(0.21, 0.2),
					Vector2(0.18, 0.33),
					Vector2(0.1, 0.42),
					Vector2(0.0, 0.46),
				]
			),
			Transform3D(
				Basis.from_scale(Vector3(1.0, 1.0, 0.9)), Vector3(0.0, stand + 1.52, -0.47)
			),
			ModelMeshes.SEGMENTS,
			tint
		)
	)
	m.box(STONE, Vector3(0.36, 0.2, 0.2), _at(0.0, stand + 1.02, -0.45 + 0.24), tint)
	m.box(STONE, Vector3(0.17, 0.2, 0.02), _at(0.0, stand + 1.75, -0.47 + 0.18), HOLLOW)


## A candle of wax standing [param height] metres from [param foot], [param radius] across.
static func _candle(m: ModelMeshes.Builder, foot: Vector3, radius: float, height: float) -> void:
	m.lathe(
		WAX,
		PackedVector2Array(
			[
				Vector2(radius, 0.0),
				Vector2(radius, height),
				Vector2(radius * 0.6, height),
				Vector2(0.0, height - 0.01)
			]
		),
		ModelMeshes.at(foot),
		10
	)


## A pan for a candle to stand in, [param radius] across, its top at [param top].
static func _pan(m: ModelMeshes.Builder, at: Vector3, radius: float) -> void:
	m.lathe(
		IRON,
		PackedVector2Array(
			[Vector2(0.0, -0.015), Vector2(radius, -0.015), Vector2(radius, 0.0), Vector2(0.0, 0.0)]
		),
		ModelMeshes.at(at),
		12
	)


## An iron candelabrum of three candles: a round foot, a stem with a knop, and an arm. Its
## flames burn where its definition puts them, which is where its light burns.
static func _candelabra(m: ModelMeshes.Builder) -> Array[Vector3]:
	var back: float = -CANDELABRA_DEPTH
	var flames: Array[Vector3] = []
	for flame in CANDELABRA_FLAMES:
		flames.append(flame_point(flame, CANDELABRA_DEPTH))
	var place: Transform3D = _at(0.0, 0.0, back)
	m.lathe(
		IRON,
		PackedVector2Array(
			[
				Vector2(0.22, 0.0),
				Vector2(0.22, 0.04),
				Vector2(0.08, 0.1),
				Vector2(0.04, 0.14),
				Vector2(0.0, 0.14)
			]
		),
		place
	)
	var arm: float = flames[1].y - 0.4
	m.lathe(
		IRON,
		PackedVector2Array(
			[Vector2(0.024, 0.12), Vector2(0.024, arm + 0.24), Vector2(0.0, arm + 0.24)]
		),
		place,
		10
	)
	m.lathe(
		IRON,
		PackedVector2Array(
			[
				Vector2(0.0, 0.84),
				Vector2(0.05, 0.87),
				Vector2(0.06, 0.9),
				Vector2(0.05, 0.93),
				Vector2(0.0, 0.96)
			]
		),
		place,
		12
	)
	var reach: float = absf(flames[0].x)
	m.box(IRON, Vector3(reach * 2.0 + 0.04, 0.04, 0.04), _at(0.0, arm, back))
	for flame in flames:
		var candle: float = 0.13 if flame.x != 0.0 else 0.17
		var pan: float = flame.y - candle
		if flame.x != 0.0:
			m.box(IRON, Vector3(0.035, pan - arm, 0.035), _at(flame.x, (pan + arm) * 0.5, back))
		_pan(m, Vector3(flame.x, pan, back), 0.06)
		_candle(m, Vector3(flame.x, pan, back), 0.028, candle)
	return flames


## Three church candles on a puddle of their own wax, burning where their definition says.
static func _candles(m: ModelMeshes.Builder) -> Array[Vector3]:
	var flames: Array[Vector3] = []
	var widths: Array[float] = [0.05, 0.06, 0.045]
	for index in CANDLE_FLAMES.size():
		var flame: Vector3 = flame_point(CANDLE_FLAMES[index], CANDLES_DEPTH)
		flames.append(flame)
		_candle(m, Vector3(flame.x, 0.0, flame.z), widths[index], flame.y)
	m.lathe(
		WAX,
		PackedVector2Array([Vector2(0.36, 0.0), Vector2(0.34, 0.012), Vector2(0.0, 0.018)]),
		_at(0.03, 0.0, -CANDLES_DEPTH),
		14,
		Color(0.86, 0.84, 0.8)
	)
	return flames
