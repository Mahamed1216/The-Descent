class_name CreatureModels
extends RefCounted
## The creatures of the deeper floors as models built in code: a plague rat, a warren thief
## and a plague carrier, each made of a handful of solid parts that [CreatureView] moves.
##
## The cast of the catacombs were generated, rigged and animated from concept art; see
## decision 0024. These are built here instead, as the furniture is, so a biome's creatures
## cost no generation and can be tuned by editing numbers; see decision 0026. A creature
## without a model here, or among [CharacterModels], is drawn from its card as before.
##
## Each part is built about the joint it turns on: a leg hangs from its hip, an arm from its
## shoulder, a head from its neck. The model faces south, +z, standing on y = 0, in metres.

## What a part does as the creature moves, which says how [CreatureView] turns it.
## [code]BODY[/code] bobs with each step and leans into a blow; [code]HEAD[/code] lunges
## with a bite; [code]LEG[/code] swings from its hip as the creature walks; [code]ARM[/code]
## swings against the legs, and is raised and brought down in a blow; [code]TAIL[/code]
## sways behind; [code]SWEEP[/code] is a leg that splays out sideways, a spider's, and
## sweeps forward and back round its hip; [code]AIM[/code] is an arm held out before the
## body, raised by [constant AIM_RAISE], bearing a shield or a crossbow.
enum Role { BODY, HEAD, LEG, ARM, TAIL, SWEEP, AIM }

const FUR: StringName = &"cloth"
const FLESH: StringName = PropModels.WAX
const BONE: StringName = PropModels.STONE
const IRON: StringName = PropModels.IRON

## The rat's mangy fur, its bare pink tail, ears and feet, and the yellow of its teeth.
const RAT_FUR: Color = Color(0.42, 0.36, 0.3)
const RAT_SKIN: Color = Color(0.8, 0.55, 0.5)
const RAT_TOOTH: Color = Color(1.1, 0.95, 0.6)
## Eyes, red: a glint in the torchlight, never a light of their own.
const RAT_EYE: Color = Color(0.9, 0.18, 0.12)

## The thief's rags and hood, the grey of its skin, its knife.
const RAGS: Color = Color(0.36, 0.33, 0.27)
const HOOD: Color = Color(0.24, 0.22, 0.2)
const SKIN: Color = Color(0.62, 0.56, 0.5)
const KNIFE: Color = Color(1.2, 1.2, 1.25)

## The carrier's swollen hide, the sores on it, and the rags still tied round it.
const HIDE: Color = Color(0.48, 0.55, 0.46)
const SORE: Color = Color(0.5, 0.68, 0.16)
const BINDING: Color = Color(0.4, 0.34, 0.26)

## How tall each creature stands as built, in metres.
const HEIGHTS: Dictionary = {
	&"plague_rat": 0.45,
	&"warren_thief": 1.45,
	&"plague_carrier": 1.85,
	&"cave_spider": 0.36,
	&"web_weaver": 0.36,
	&"abyss_lurker": 0.36,
	&"royal_footman": 1.8,
	&"fortress_crossbowman": 1.8,
	&"blacksteel_knight": 1.8,
	&"crypt_drakeling": 0.8,
	&"crypt_salamander": 0.3,
	&"crypt_drake": 0.8,
	&"void_assassin": 1.75,
	&"hollow_witch": 1.7,
	&"rift_horror": 1.1,
	&"ancient_sentinel": 1.25,
	&"lamplighter": 1.82,
	&"revenant_guard": 1.85,
}

## How much bigger than built each is drawn: a plague rat is the size of a dog.
const SCALES: Dictionary = {
	&"plague_rat": 1.3,
	&"cave_spider": 1.1,
	&"web_weaver": 1.6,
	&"abyss_lurker": 2.7,
	&"blacksteel_knight": 1.18,
	&"crypt_salamander": 1.3,
	&"crypt_drake": 3.0,
	&"rift_horror": 2.1,
	&"ancient_sentinel": 1.7,
	&"revenant_guard": 1.05,
}

## The stride each is built to, in metres: how far one swing of a leg carries it.
const STRIDES: Dictionary = {
	&"plague_rat": 0.35,
	&"warren_thief": 0.75,
	&"plague_carrier": 0.7,
	&"cave_spider": 0.22,
	&"web_weaver": 0.22,
	&"abyss_lurker": 0.22,
	&"royal_footman": 0.8,
	&"fortress_crossbowman": 0.8,
	&"blacksteel_knight": 0.75,
	&"crypt_drakeling": 0.4,
	&"crypt_salamander": 0.22,
	&"crypt_drake": 0.4,
	&"void_assassin": 0.85,
	&"hollow_witch": 0.6,
	&"rift_horror": 0.5,
	&"ancient_sentinel": 0.55,
	&"lamplighter": 0.7,
	&"revenant_guard": 0.75,
}

## How far an arm held out before the body is raised from hanging, in radians: what it bears
## is built turned back by as much, so a shield stands upright and a crossbow lies level.
const AIM_RAISE: float = 1.25

## The fortress's colours: its steel, its blacksteel, the royal red of a tabard and its gold.
const STEEL: Color = Color(0.78, 0.78, 0.84)
const BLACKSTEEL: Color = Color(0.3, 0.31, 0.37)
const ROYAL: Color = Color(0.46, 0.1, 0.12)
const GOLD: Color = Color(1.25, 0.98, 0.45)
const HAFT: Color = Color(0.45, 0.32, 0.22)
## The Ancient City's revenants: plate once gilt, gone dull and green at the joins.
const GILT_PLATE: Color = Color(0.82, 0.68, 0.4)

## The crypt's dragonkind: each one's scales, its belly, its horns and its eyes. Eyes are
## fire, as bright as the art makes a surface, but no light of their own.
const DRAKES: Dictionary = {
	&"crypt_drakeling":
	[Color(0.55, 0.2, 0.13), Color(0.8, 0.58, 0.36), Color(0.95, 0.88, 0.7), Color(2.2, 1.0, 0.3)],
	&"crypt_drake":
	[
		Color(0.3, 0.15, 0.13),
		Color(0.55, 0.42, 0.32),
		Color(0.8, 0.74, 0.62),
		Color(2.4, 1.3, 0.35)
	],
}

## The Void's people: an assassin's cloak and its void-glass blades, a witch's robe and pale
## skin, a rift horror's hide, and the cold violet of their eyes.
const SHADOW_CLOAK: Color = Color(0.12, 0.11, 0.15)
const VOID_GLASS: Color = Color(1.1, 0.85, 1.7)
const WITCH_ROBE: Color = Color(0.24, 0.19, 0.28)
const PALE: Color = Color(0.76, 0.72, 0.82)
const HORROR_HIDE: Color = Color(0.2, 0.15, 0.26)
const VOID_EYE: Color = Color(1.4, 0.8, 2.3)

## The salamander's black hide and the burning spots along it.
const SALAMANDER: Color = Color(0.14, 0.12, 0.12)
const SALAMANDER_SPOT: Color = Color(1.9, 0.8, 0.22)

## Each spider's colours: its body, its abdomen, the marking on its back, and its eyes.
const SPIDERS: Dictionary = {
	&"cave_spider":
	[Color(0.32, 0.28, 0.25), Color(0.27, 0.24, 0.22), Color(0.62, 0.55, 0.42), RAT_EYE],
	&"web_weaver":
	[Color(0.42, 0.42, 0.45), Color(0.36, 0.36, 0.4), Color(1.1, 1.08, 1.0), Color(1.0, 0.7, 0.2)],
	&"abyss_lurker":
	[
		Color(0.16, 0.17, 0.22),
		Color(0.14, 0.14, 0.2),
		Color(0.5, 0.36, 0.75),
		Color(0.6, 0.95, 0.5)
	],
}


## One solid part of a creature, built about the joint it turns on.
class Part:
	extends RefCounted

	var mesh: ArrayMesh = null
	var finishes: Array[StringName] = []
	var tints: Array[Color] = []
	## Where its joint is on the creature standing at rest.
	var joint: Vector3 = Vector3.ZERO
	var role: Role = Role.BODY
	## Which half of the step it swings on, nought or a half; and which side it is on.
	var phase: float = 0.0
	var side: float = 1.0


static var _built: Dictionary = {}


## Whether [param id] is built here.
static func has_model(id: StringName) -> bool:
	return HEIGHTS.has(id)


## How tall [param id] stands as drawn, in metres, or nought for one not built here.
static func height_of(id: StringName) -> float:
	return float(HEIGHTS.get(id, 0.0)) * scale_of(id)


## How much bigger than built [param id] is drawn.
static func scale_of(id: StringName) -> float:
	return float(SCALES.get(id, 1.0))


## How far one swing of [param id]'s legs carries it as drawn, in metres.
static func stride_of(id: StringName) -> float:
	return float(STRIDES.get(id, 0.6)) * scale_of(id)


## [param id]'s parts, built once and shared by every one of it on the floor.
static func parts_of(id: StringName) -> Array[Part]:
	if not _built.has(id):
		var parts: Array[Part] = []
		match id:
			&"plague_rat":
				_rat(parts)
			&"warren_thief":
				_thief(parts)
			&"plague_carrier":
				_carrier(parts)
			&"royal_footman":
				_soldier(parts, STEEL, &"spear", &"tower_shield")
			&"fortress_crossbowman":
				_soldier(parts, STEEL, &"", &"crossbow")
			&"blacksteel_knight":
				_soldier(parts, BLACKSTEEL, &"maul", &"")
			&"crypt_drakeling", &"crypt_drake":
				_drake(parts, DRAKES[id], id == &"crypt_drake")
			&"crypt_salamander":
				_salamander(parts)
			&"void_assassin":
				_assassin(parts)
			&"hollow_witch":
				_witch(parts)
			&"rift_horror":
				_horror(parts)
			&"cave_spider", &"web_weaver", &"abyss_lurker":
				_spider(parts, SPIDERS[id], id == &"abyss_lurker")
			&"revenant_guard":
				_soldier(parts, GILT_PLATE, &"halberd", &"")
			_:
				CityCreatureModels.build(id, parts)
		_built[id] = parts
	return _built[id]


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## Adds the part [param m] holds to [param parts], turning on [param joint].
static func _add(
	parts: Array[Part],
	m: ModelMeshes.Builder,
	joint: Vector3,
	role: Role,
	phase: float = 0.0,
	side: float = 1.0
) -> void:
	var part: Part = Part.new()
	part.mesh = m.commit()
	part.finishes = m.finishes()
	part.tints = m.tints()
	part.joint = joint
	part.role = role
	part.phase = phase
	part.side = side
	parts.append(part)


## An egg of [param length] along z and [param radius] round, centred on [param centre].
static func _egg(
	m: ModelMeshes.Builder,
	finish: StringName,
	length: float,
	radius: float,
	centre: Vector3,
	tint: Color,
	squash: Vector3 = Vector3.ONE
) -> void:
	var lying: Basis = Basis(Vector3.RIGHT, PI * 0.5).scaled(squash)
	var place: Transform3D = Transform3D(lying, centre - lying * Vector3(0.0, length * 0.5, 0.0))
	m.lathe(finish, RemainsModels.ovoid(length, radius, 8), place, 10, tint)


## A limb hanging straight down from its joint, [param long] metres, [param thick] across.
static func _limb(
	m: ModelMeshes.Builder, finish: StringName, long: float, thick: float, tint: Color
) -> void:
	m.box(finish, Vector3(thick, long, thick), _at(0.0, -long * 0.5, 0.0), tint)


# --- The plague rat ---------------------------------------------------------------


## A rat the size of a dog: a long hunched body, a pointed head with yellow teeth, four
## short legs and a bare tail as long again.
static func _rat(parts: Array[Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_egg(body, FUR, 0.62, 0.17, Vector3.ZERO, RAT_FUR, Vector3(1.0, 1.0, 0.9))
	# The ridge of its spine, mangy and raised.
	body.box(FUR, Vector3(0.06, 0.04, 0.4), _at(0.0, 0.16, -0.02), RAT_FUR.darkened(0.3))
	_add(parts, body, Vector3(0.0, 0.25, 0.0), Role.BODY)

	var head: ModelMeshes.Builder = ModelMeshes.Builder.new()
	var snout: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.11, 0.02), Vector2(0.08, 0.14), Vector2(0.0, 0.24)]
	)
	head.lathe(FUR, snout, _at(0.0, 0.0, 0.0, Vector3(PI * 0.5, 0.0, 0.0)), 8, RAT_FUR)
	head.box(FLESH, Vector3(0.03, 0.02, 0.03), _at(0.0, -0.01, 0.235), RAT_SKIN)
	for side in [-1.0, 1.0]:
		head.box(FLESH, Vector3(0.07, 0.08, 0.015), _at(side * 0.07, 0.1, 0.03), RAT_SKIN)
		head.box(BONE, Vector3(0.025, 0.025, 0.025), _at(side * 0.05, 0.05, 0.11), RAT_EYE)
		head.box(BONE, Vector3(0.012, 0.035, 0.01), _at(side * 0.012, -0.045, 0.2), RAT_TOOTH)
	_add(parts, head, Vector3(0.0, 0.28, 0.3), Role.HEAD)

	for corner in [Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]:
		var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(leg, FUR, 0.16, 0.05, RAT_FUR)
		leg.box(FLESH, Vector3(0.06, 0.02, 0.08), _at(0.0, -0.16, 0.02), RAT_SKIN)
		# Diagonal pairs step together, as a running animal's do.
		var phase: float = 0.0 if corner.x * corner.y > 0.0 else 0.5
		_add(parts, leg, Vector3(corner.x * 0.1, 0.17, corner.y * 0.17), Role.LEG, phase)

	var tail: ModelMeshes.Builder = ModelMeshes.Builder.new()
	for piece in 6:
		var along: float = float(piece) / 5.0
		var thick: float = lerpf(0.04, 0.012, along)
		tail.box(
			FLESH,
			Vector3(thick, thick, 0.11),
			_at(0.0, -along * along * 0.12, -0.05 - 0.1 * float(piece)),
			RAT_SKIN
		)
	_add(parts, tail, Vector3(0.0, 0.22, -0.3), Role.TAIL)


# --- The warren thief -------------------------------------------------------------


## A thin hunched figure in rags and a deep hood, a knife in its right hand.
static func _thief(parts: Array[Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	# Rags from the hips to the shoulders, hunched forward.
	var rags: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, -0.1),
			Vector2(0.2, -0.1),
			Vector2(0.18, 0.2),
			Vector2(0.17, 0.45),
			Vector2(0.1, 0.55),
			Vector2(0.0, 0.56),
		]
	)
	body.lathe(FUR, rags, _at(0.0, 0.0, 0.0, Vector3(0.3, 0.0, 0.0)), 10, RAGS)
	body.box(FUR, Vector3(0.36, 0.05, 0.28), _at(0.0, 0.02, 0.0), BINDING)
	# The hood, deep, its face in shadow.
	body.lathe(FUR, _hood(), _at(0.0, 0.45, 0.17, Vector3(0.45, 0.0, 0.0)), 10, HOOD)
	body.box(
		FUR, Vector3(0.13, 0.12, 0.02), _at(0.0, 0.55, 0.31, Vector3(0.45, 0.0, 0.0)), Color.BLACK
	)
	for side in [-1.0, 1.0]:
		body.box(BONE, Vector3(0.02, 0.015, 0.01), _at(side * 0.035, 0.57, 0.32), RAT_TOOTH)
	_add(parts, body, Vector3(0.0, 0.78, 0.0), Role.BODY)

	for side in [-1.0, 1.0]:
		var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(leg, FUR, 0.72, 0.1, RAGS.darkened(0.2))
		leg.box(FUR, Vector3(0.11, 0.06, 0.2), _at(0.0, -0.72, 0.04), BINDING)
		_add(parts, leg, Vector3(side * 0.1, 0.75, 0.0), Role.LEG, 0.0 if side < 0.0 else 0.5)

	for side in [-1.0, 1.0]:
		var arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(arm, FUR, 0.56, 0.08, RAGS)
		arm.box(FLESH, Vector3(0.07, 0.09, 0.07), _at(0.0, -0.6, 0.0), SKIN)
		if side < 0.0:
			# The knife, held point forward, in the right hand: the thief's right is -x
			# when it faces south.
			arm.box(IRON, Vector3(0.02, 0.025, 0.24), _at(0.0, -0.62, 0.15), KNIFE)
			arm.box(PropModels.WOOD, Vector3(0.03, 0.03, 0.08), _at(0.0, -0.62, 0.03))
		var swing_phase: float = 0.5 if side < 0.0 else 0.0
		_add(parts, arm, Vector3(side * 0.22, 1.24, 0.12), Role.ARM, swing_phase, side)


## A hood's outline, turned: open at the face, rounded over the crown.
static func _hood() -> PackedVector2Array:
	return PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.15, 0.0),
			Vector2(0.17, 0.12),
			Vector2(0.15, 0.22),
			Vector2(0.08, 0.29),
			Vector2(0.0, 0.3),
		]
	)


# --- The plague carrier -----------------------------------------------------------


## A huge swollen body on short legs, a small head sunk between its shoulders, long heavy
## arms, sores across its hide and rags bound round its belly.
static func _carrier(parts: Array[Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	var belly: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.42, 0.06),
			Vector2(0.56, 0.36),
			Vector2(0.54, 0.7),
			Vector2(0.42, 0.98),
			Vector2(0.2, 1.1),
			Vector2(0.0, 1.12),
		]
	)
	body.lathe(FLESH, belly, Transform3D.IDENTITY, 12, HIDE)
	body.box(FUR, Vector3(1.1, 0.14, 1.08), _at(0.0, 0.3, 0.0), BINDING)
	for sore in [
		Vector3(0.3, 0.6, 0.42),
		Vector3(-0.38, 0.75, 0.3),
		Vector3(0.1, 0.9, 0.38),
		Vector3(-0.2, 0.45, 0.5),
		Vector3(0.45, 0.85, -0.1)
	]:
		var bulge: Basis = Basis.looking_at(Vector3(sore.x, 0.0, sore.z).normalized())
		var place: Transform3D = Transform3D(bulge * Basis(Vector3.RIGHT, -PI * 0.5), sore)
		body.lathe(FLESH, LootModels._dome(0.08, 0.05, 4), place, 8, SORE)
	# Shoulders hunched up in a ridge across the top of it, broad enough to read from above.
	var across: Basis = Basis(Vector3.BACK, PI * 0.5)
	var shoulders: Transform3D = Transform3D(across, Vector3(0.55, 0.98, 0.02))
	body.lathe(FLESH, RemainsModels.ovoid(1.1, 0.26, 8), shoulders, 10, HIDE.darkened(0.08))
	# The head, thrust out forward of the shoulders: hairless, eyes sunk, its mouth hanging.
	body.lathe(FLESH, RemainsModels.ovoid(0.34, 0.19, 6), _at(0.0, 0.98, 0.46), 10, HIDE)
	body.box(FLESH, Vector3(0.16, 0.08, 0.04), _at(0.0, 1.03, 0.64), Color.BLACK)
	for side in [-1.0, 1.0]:
		body.box(BONE, Vector3(0.06, 0.05, 0.03), _at(side * 0.08, 1.2, 0.6), Color.BLACK)
		body.box(BONE, Vector3(0.025, 0.025, 0.02), _at(side * 0.08, 1.2, 0.615), SORE)
	_add(parts, body, Vector3(0.0, 0.52, 0.0), Role.BODY)

	for side in [-1.0, 1.0]:
		var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(leg, FLESH, 0.52, 0.22, HIDE.darkened(0.15))
		leg.box(FLESH, Vector3(0.26, 0.08, 0.32), _at(0.0, -0.5, 0.05), HIDE.darkened(0.3))
		_add(parts, leg, Vector3(side * 0.28, 0.54, 0.0), Role.LEG, 0.0 if side < 0.0 else 0.5)

	for side in [-1.0, 1.0]:
		var arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(arm, FLESH, 0.95, 0.18, HIDE)
		arm.lathe(FLESH, RemainsModels.ovoid(0.24, 0.15, 6), _at(0.0, -1.12, 0.0), 8, HIDE)
		_add(
			parts, arm, Vector3(side * 0.6, 1.42, 0.05), Role.ARM, 0.5 if side < 0.0 else 0.0, side
		)


# --- The spiders of the abyss -----------------------------------------------------


## A box [param thick] across running from [param from] to [param to].
static func _segment(
	m: ModelMeshes.Builder,
	finish: StringName,
	from: Vector3,
	to: Vector3,
	thick: float,
	tint: Color
) -> void:
	var along: Vector3 = to - from
	var up: Vector3 = along.normalized()
	var side: Vector3 = up.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var basis: Basis = Basis(side, up, side.cross(up))
	m.box(
		finish, Vector3(thick, along.length(), thick), Transform3D(basis, (from + to) * 0.5), tint
	)


## A spider, built a third of a metre tall and drawn at its own size ([constant SCALES]):
## a small head with its fangs and its cluster of eyes, a swollen abdomen marked across the
## back, and eight legs that rise from its sides and come down to the floor well out from it.
## [param look] is its body, abdomen, marking and eye colours; a [param spined] one has a row
## of spines down its back, as the lurker does.
static func _spider(parts: Array[Part], look: Array, spined: bool) -> void:
	var body_tint: Color = look[0]
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_egg(body, FUR, 0.22, 0.1, Vector3(0.0, 0.0, 0.06), body_tint)
	_egg(body, FUR, 0.34, 0.16, Vector3(0.0, 0.05, -0.19), look[1], Vector3(1.0, 0.9, 1.0))
	# The marking across its back, which is what tells one spider from another in torchlight.
	body.box(FUR, Vector3(0.05, 0.02, 0.2), _at(0.0, 0.2, -0.19), look[2])
	body.box(FUR, Vector3(0.16, 0.02, 0.04), _at(0.0, 0.195, -0.15), look[2])
	if spined:
		for index in 4:
			var z: float = -0.08 - 0.08 * float(index)
			_segment(body, BONE, Vector3(0.0, 0.18, z), Vector3(0.0, 0.3, z - 0.05), 0.025, look[2])
	_add(parts, body, Vector3(0.0, 0.2, 0.0), Role.BODY)

	var head: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_egg(head, FUR, 0.1, 0.065, Vector3.ZERO, body_tint)
	for side in [-1.0, 1.0]:
		_segment(
			head,
			BONE,
			Vector3(side * 0.025, -0.02, 0.04),
			Vector3(side * 0.015, -0.09, 0.07),
			0.02,
			RAT_TOOTH
		)
		for row in 2:
			head.box(
				BONE,
				Vector3(0.018, 0.018, 0.018),
				_at(side * (0.015 + 0.022 * row), 0.03 - 0.012 * row, 0.045),
				look[3]
			)
	_add(parts, head, Vector3(0.0, 0.2, 0.19), Role.HEAD)

	# Four legs a side, the front pair reaching forward and the back pair back, stepping in
	# the alternating fours a spider walks in.
	var hips: Array[float] = [0.12, 0.05, -0.02, -0.09]
	var reaches: Array[float] = [0.2, 0.06, -0.06, -0.2]
	for side in [-1.0, 1.0]:
		for index in 4:
			var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
			var knee: Vector3 = Vector3(side * 0.2, 0.13, reaches[index] * 0.5)
			var foot: Vector3 = Vector3(side * 0.4, -0.2, reaches[index])
			_segment(leg, FUR, Vector3.ZERO, knee, 0.03, body_tint)
			_segment(leg, FUR, knee, foot, 0.022, body_tint.darkened(0.2))
			var phase: float = 0.0 if (index % 2 == 0) == (side > 0.0) else 0.5
			_add(parts, leg, Vector3(side * 0.07, 0.2, hips[index]), Role.SWEEP, phase, side)


# --- The soldiers of the Black Fortress ------------------------------------------


## A soldier standing straight, in plate the colour of [param plate] under a royal tabard,
## helmed: [param right] is what the right hand swings (a spear or a maul, or nothing), and
## [param left] what the left holds out before the body (a tower shield or a crossbow, or
## nothing, when the left swings with the right).
static func _soldier(parts: Array[Part], plate: Color, right: StringName, left: StringName) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	var torso: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, -0.06),
			Vector2(0.2, -0.06),
			Vector2(0.22, 0.2),
			Vector2(0.25, 0.48),
			Vector2(0.18, 0.6),
			Vector2(0.0, 0.62),
		]
	)
	body.lathe(IRON, torso, Transform3D.IDENTITY, 10, plate)
	# The tabard, front and back, with the gold bar down it that says whose they are.
	for face in [-1.0, 1.0]:
		body.box(FUR, Vector3(0.34, 0.66, 0.02), _at(0.0, 0.2, face * 0.235), ROYAL)
		body.box(FUR, Vector3(0.05, 0.6, 0.022), _at(0.0, 0.22, face * 0.24), GOLD)
	body.box(FUR, Vector3(0.46, 0.06, 0.46), _at(0.0, 0.0, 0.0), plate.darkened(0.3))
	# Pauldrons, broad enough to read from above.
	for side in [-1.0, 1.0]:
		body.lathe(IRON, RemainsModels.ovoid(0.14, 0.13, 6), _at(side * 0.26, 0.52, 0.0), 8, plate)
	# A great helm, flat-topped, with the slit of its visor across the front.
	body.lathe(IRON, _helm(), _at(0.0, 0.62, 0.0), 10, plate)
	body.box(IRON, Vector3(0.16, 0.025, 0.02), _at(0.0, 0.78, 0.13), Color.BLACK)
	body.box(IRON, Vector3(0.025, 0.12, 0.02), _at(0.0, 0.72, 0.135), plate.darkened(0.4))
	_add(parts, body, Vector3(0.0, 0.88, 0.0), Role.BODY)

	for side in [-1.0, 1.0]:
		var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(leg, IRON, 0.84, 0.13, plate.darkened(0.12))
		leg.box(IRON, Vector3(0.14, 0.07, 0.24), _at(0.0, -0.84, 0.04), plate.darkened(0.3))
		_add(parts, leg, Vector3(side * 0.11, 0.88, 0.0), Role.LEG, 0.0 if side < 0.0 else 0.5)

	# The right arm is -x, as the creature faces south.
	var swing_right: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_limb(swing_right, IRON, 0.6, 0.1, plate)
	swing_right.box(IRON, Vector3(0.1, 0.1, 0.1), _at(0.0, -0.62, 0.0), plate.darkened(0.3))
	_arms(swing_right, right)
	var left_role: Role = Role.ARM if left == &"" else Role.AIM
	var right_role: Role = Role.AIM if right == &"" and left == &"crossbow" else Role.ARM
	_add(parts, swing_right, Vector3(-0.3, 1.38, 0.02), right_role, 0.5, -1.0)
	var held_left: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_limb(held_left, IRON, 0.6, 0.1, plate)
	held_left.box(IRON, Vector3(0.1, 0.1, 0.1), _at(0.0, -0.62, 0.0), plate.darkened(0.3))
	_arms(held_left, left)
	_add(parts, held_left, Vector3(0.3, 1.38, 0.02), left_role, 0.0, 1.0)


## A great helm's outline, turned: straight sides and a flat crown.
static func _helm() -> PackedVector2Array:
	return PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.13, 0.0),
			Vector2(0.14, 0.14),
			Vector2(0.13, 0.24),
			Vector2(0.1, 0.27),
			Vector2(0.0, 0.27),
		]
	)


## What a hand holds, built onto the arm in [param m] about the fist at its end: a spear held
## point forward, a maul, a tower shield or a crossbow. A shield and a crossbow are built
## turned back by [constant AIM_RAISE], for the arm that holds them out.
static func _arms(m: ModelMeshes.Builder, kind: StringName) -> void:
	var fist: Vector3 = Vector3(0.0, -0.64, 0.0)
	var level: Basis = Basis(Vector3.RIGHT, AIM_RAISE)
	match kind:
		&"spear":
			m.box(PropModels.WOOD, Vector3(0.035, 0.035, 2.0), _at(0.0, -0.64, 0.55), HAFT)
			m.box(IRON, Vector3(0.06, 0.02, 0.24), _at(0.0, -0.64, 1.64), STEEL)
		&"halberd":
			m.box(PropModels.WOOD, Vector3(0.04, 0.04, 2.1), _at(0.0, -0.64, 0.45), HAFT)
			m.box(IRON, Vector3(0.03, 0.3, 0.2), _at(0.0, -0.56, 1.4), GILT_PLATE)
			m.box(IRON, Vector3(0.05, 0.03, 0.3), _at(0.0, -0.64, 1.6), STEEL)
		&"maul":
			m.box(PropModels.WOOD, Vector3(0.05, 0.56, 0.05), _at(0.0, -0.92, 0.0), HAFT)
			m.box(IRON, Vector3(0.22, 0.2, 0.36), _at(0.0, -1.18, 0.0), BLACKSTEEL)
			m.box(IRON, Vector3(0.24, 0.05, 0.38), _at(0.0, -1.18, 0.0), GOLD)
		&"tower_shield":
			var face: Transform3D = Transform3D(level, fist + level * Vector3(0.0, 0.1, 0.14))
			m.box(PropModels.WOOD, Vector3(0.5, 0.95, 0.05), face, ROYAL)
			m.box(IRON, Vector3(0.54, 0.05, 0.06), face * _at(0.0, 0.45, 0.0), STEEL)
			m.box(IRON, Vector3(0.54, 0.05, 0.06), face * _at(0.0, -0.45, 0.0), STEEL)
			m.box(IRON, Vector3(0.06, 0.6, 0.065), face * _at(0.0, 0.0, 0.0), GOLD)
		&"crossbow":
			var stock: Transform3D = Transform3D(level, fist)
			m.box(PropModels.WOOD, Vector3(0.06, 0.06, 0.62), stock * _at(0.0, 0.0, 0.2), HAFT)
			m.box(IRON, Vector3(0.64, 0.03, 0.04), stock * _at(0.0, 0.0, 0.46), STEEL)
			m.box(PropModels.WOOD, Vector3(0.012, 0.012, 0.5), stock * _at(0.0, 0.035, 0.32), HAFT)


# --- The dragonkind of the crypt -------------------------------------------------


## A drake, built the size of a large dog and drawn at its own size ([constant SCALES]): a
## long scaled body on four legs, wings folded along its back, a horned head on a neck held
## up and forward, and a tail as long as the rest of it. [param look] is its scales, belly,
## horns and eyes; an [param elder] one has a ridge of spines down its back and its wings
## half open.
static func _drake(parts: Array[Part], look: Array, elder: bool) -> void:
	var scales: Color = look[0]
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_egg(body, FLESH, 0.8, 0.22, Vector3.ZERO, scales, Vector3(1.0, 0.9, 1.0))
	body.box(FLESH, Vector3(0.24, 0.06, 0.6), _at(0.0, -0.17, 0.02), look[1])
	# The wings, folded along the back, or half spread on an elder.
	var spread: float = 0.9 if elder else 0.35
	for side in [-1.0, 1.0]:
		var hinge: Vector3 = Vector3(side * 0.14, 0.14, 0.12)
		var tip: Vector3 = hinge + Vector3(side * (0.2 + spread * 0.5), 0.28, -0.42)
		_segment(body, BONE, hinge, tip, 0.035, look[2])
		_wing(body, hinge, tip, scales.darkened(0.25))
	var spines: int = 6 if elder else 3
	for index in spines:
		var z: float = 0.22 - 0.1 * float(index)
		_segment(body, BONE, Vector3(0.0, 0.19, z), Vector3(0.0, 0.3, z - 0.06), 0.03, look[2])
	_add(parts, body, Vector3(0.0, 0.45, 0.0), Role.BODY)

	var head: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_segment(head, FLESH, Vector3(0.0, -0.12, -0.2), Vector3(0.0, 0.0, 0.0), 0.12, scales)
	head.box(FLESH, Vector3(0.15, 0.12, 0.3), _at(0.0, 0.02, 0.12), scales)
	head.box(FLESH, Vector3(0.12, 0.05, 0.24), _at(0.0, -0.06, 0.14), look[1])
	for side in [-1.0, 1.0]:
		_segment(
			head,
			BONE,
			Vector3(side * 0.05, 0.07, 0.0),
			Vector3(side * 0.09, 0.16, -0.17),
			0.028,
			look[2]
		)
		head.box(BONE, Vector3(0.03, 0.025, 0.02), _at(side * 0.06, 0.06, 0.2), look[3])
	head.box(FLESH, Vector3(0.1, 0.02, 0.04), _at(0.0, -0.025, 0.27), Color.BLACK)
	_add(parts, head, Vector3(0.0, 0.62, 0.42), Role.HEAD)

	for corner in [Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]:
		var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(leg, FLESH, 0.4, 0.09, scales.darkened(0.1))
		leg.box(BONE, Vector3(0.12, 0.04, 0.14), _at(0.0, -0.4, 0.04), look[2].darkened(0.3))
		var phase: float = 0.0 if corner.x * corner.y > 0.0 else 0.5
		_add(parts, leg, Vector3(corner.x * 0.15, 0.42, corner.y * 0.24), Role.LEG, phase)

	var tail: ModelMeshes.Builder = ModelMeshes.Builder.new()
	for piece in 7:
		var along: float = float(piece) / 6.0
		var thick: float = lerpf(0.13, 0.03, along)
		tail.box(
			FLESH,
			Vector3(thick, thick, 0.13),
			_at(0.0, -along * 0.28, -0.06 - 0.12 * float(piece)),
			scales
		)
	tail.box(BONE, Vector3(0.14, 0.02, 0.1), _at(0.0, -0.28, -0.86), look[2])
	_add(parts, tail, Vector3(0.0, 0.42, -0.38), Role.TAIL)


## A wing's membrane, stretched from the bone running [param hinge] to [param tip] back
## towards the tail, its trailing edge scalloped between the fingers.
static func _wing(m: ModelMeshes.Builder, hinge: Vector3, tip: Vector3, tint: Color) -> void:
	var along: Vector3 = tip - hinge
	var long: float = along.length()
	var across: Vector3 = along / long
	var back: Vector3 = (Vector3.FORWARD - across * across.dot(Vector3.FORWARD)).normalized()
	var basis: Basis = Basis(across, back, across.cross(back))
	var outline: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.0, 0.3),
			Vector2(long * 0.3, 0.2),
			Vector2(long * 0.5, 0.32),
			Vector2(long * 0.72, 0.18),
			Vector2(long * 0.88, 0.26),
			Vector2(long, 0.0),
		]
	)
	m.extrude(FLESH, outline, 0.015, Transform3D(basis, hinge), tint)


## A salamander: long, low and black, splayed on four short legs, with spots along its back
## that burn like coals and a tail as long as its body.
static func _salamander(parts: Array[Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_egg(body, FLESH, 0.62, 0.1, Vector3.ZERO, SALAMANDER, Vector3(1.2, 0.7, 1.0))
	for spot in [
		Vector2(0.04, 0.18), Vector2(-0.05, 0.06), Vector2(0.05, -0.06), Vector2(-0.03, -0.18)
	]:
		body.box(FLESH, Vector3(0.05, 0.02, 0.05), _at(spot.x, 0.07, spot.y), SALAMANDER_SPOT)
	_add(parts, body, Vector3(0.0, 0.12, 0.0), Role.BODY)

	var head: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_egg(head, FLESH, 0.18, 0.07, Vector3(0.0, 0.0, 0.06), SALAMANDER, Vector3(1.3, 0.6, 1.0))
	for side in [-1.0, 1.0]:
		head.box(BONE, Vector3(0.025, 0.02, 0.02), _at(side * 0.06, 0.03, 0.1), SALAMANDER_SPOT)
	_add(parts, head, Vector3(0.0, 0.13, 0.32), Role.HEAD)

	var hips: Array[float] = [0.16, -0.16]
	for side in [-1.0, 1.0]:
		for index in 2:
			var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
			var knee: Vector3 = Vector3(side * 0.12, 0.04, 0.03)
			var foot: Vector3 = Vector3(side * 0.18, -0.12, 0.06)
			_segment(leg, FLESH, Vector3.ZERO, knee, 0.035, SALAMANDER)
			_segment(leg, FLESH, knee, foot, 0.03, SALAMANDER)
			var phase: float = 0.0 if (index == 0) == (side > 0.0) else 0.5
			_add(parts, leg, Vector3(side * 0.07, 0.12, hips[index]), Role.SWEEP, phase, side)

	var tail: ModelMeshes.Builder = ModelMeshes.Builder.new()
	for piece in 6:
		var along: float = float(piece) / 5.0
		var thick: float = lerpf(0.08, 0.02, along)
		tail.box(
			FLESH,
			Vector3(thick, thick * 0.7, 0.11),
			_at(0.0, 0.0, -0.05 - 0.1 * float(piece)),
			SALAMANDER
		)
	_add(parts, tail, Vector3(0.0, 0.11, -0.3), Role.TAIL)


# --- The people of the Void ------------------------------------------------------


## A void assassin: tall, thin and cloaked, a deep hood with two points of violet in it, and a
## blade of void-glass in each hand, held low and forward.
static func _assassin(parts: Array[Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	var cloak: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, -0.1),
			Vector2(0.26, -0.1),
			Vector2(0.2, 0.25),
			Vector2(0.19, 0.5),
			Vector2(0.12, 0.6),
			Vector2(0.0, 0.62),
		]
	)
	body.lathe(FUR, cloak, _at(0.0, 0.0, 0.0, Vector3(0.12, 0.0, 0.0)), 10, SHADOW_CLOAK)
	body.lathe(
		FUR, _hood(), _at(0.0, 0.55, 0.08, Vector3(0.2, 0.0, 0.0)), 10, SHADOW_CLOAK.darkened(0.2)
	)
	body.box(
		FUR, Vector3(0.12, 0.1, 0.02), _at(0.0, 0.67, 0.23, Vector3(0.2, 0.0, 0.0)), Color.BLACK
	)
	for side in [-1.0, 1.0]:
		body.box(BONE, Vector3(0.025, 0.012, 0.01), _at(side * 0.03, 0.69, 0.245), VOID_EYE)
	_add(parts, body, Vector3(0.0, 0.86, 0.0), Role.BODY)

	for side in [-1.0, 1.0]:
		var leg: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(leg, FUR, 0.82, 0.08, SHADOW_CLOAK.darkened(0.3))
		leg.box(FUR, Vector3(0.09, 0.05, 0.2), _at(0.0, -0.82, 0.04), SHADOW_CLOAK)
		_add(parts, leg, Vector3(side * 0.09, 0.84, 0.0), Role.LEG, 0.0 if side < 0.0 else 0.5)

	for side in [-1.0, 1.0]:
		var arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
		_limb(arm, FUR, 0.58, 0.07, SHADOW_CLOAK)
		arm.box(FLESH, Vector3(0.06, 0.07, 0.06), _at(0.0, -0.6, 0.0), PALE.darkened(0.3))
		arm.box(BONE, Vector3(0.015, 0.03, 0.34), _at(0.0, -0.62, 0.17), VOID_GLASS)
		_add(
			parts, arm, Vector3(side * 0.22, 1.36, 0.06), Role.ARM, 0.5 if side < 0.0 else 0.0, side
		)


## A hollow witch: a robe to the floor, a pale face under a cowl, a staff in one hand with a
## knot of the Void burning at its head, held out before her, and the other hand raised to curse.
static func _witch(parts: Array[Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	var robe: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, -0.88),
			Vector2(0.36, -0.88),
			Vector2(0.28, -0.4),
			Vector2(0.2, 0.2),
			Vector2(0.19, 0.5),
			Vector2(0.11, 0.6),
			Vector2(0.0, 0.62),
		]
	)
	body.lathe(FUR, robe, Transform3D.IDENTITY, 12, WITCH_ROBE)
	body.lathe(FLESH, RemainsModels.ovoid(0.2, 0.1, 6), _at(0.0, 0.6, 0.04), 8, PALE)
	body.lathe(FUR, _hood(), _at(0.0, 0.56, 0.0), 10, WITCH_ROBE.darkened(0.3))
	for side in [-1.0, 1.0]:
		body.box(BONE, Vector3(0.025, 0.015, 0.01), _at(side * 0.035, 0.7, 0.13), VOID_EYE)
	body.box(FUR, Vector3(0.4, 0.04, 0.3), _at(0.0, 0.0, 0.0), WITCH_ROBE.darkened(0.4))
	_add(parts, body, Vector3(0.0, 0.88, 0.0), Role.BODY)

	var level: Basis = Basis(Vector3.RIGHT, AIM_RAISE)
	var staff_arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_limb(staff_arm, FUR, 0.58, 0.07, WITCH_ROBE)
	staff_arm.box(FLESH, Vector3(0.06, 0.07, 0.06), _at(0.0, -0.6, 0.0), PALE)
	var fist: Vector3 = Vector3(0.0, -0.62, 0.0)
	var upright: Transform3D = Transform3D(level * Basis(Vector3.RIGHT, -PI * 0.5), fist)
	staff_arm.box(
		PropModels.WOOD,
		Vector3(0.035, 0.035, 1.5),
		upright * _at(0.0, 0.0, 0.2),
		HAFT.darkened(0.3)
	)
	staff_arm.lathe(
		FLESH, RemainsModels.ovoid(0.16, 0.08, 6), upright * _at(0.0, -0.08, 0.95), 8, VOID_GLASS
	)
	_add(parts, staff_arm, Vector3(-0.24, 1.36, 0.04), Role.AIM, 0.5, -1.0)
	var hex_arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_limb(hex_arm, FUR, 0.58, 0.07, WITCH_ROBE)
	hex_arm.box(FLESH, Vector3(0.06, 0.08, 0.06), _at(0.0, -0.6, 0.0), PALE)
	_add(parts, hex_arm, Vector3(0.24, 1.36, 0.04), Role.ARM, 0.0, 1.0)


## A rift horror: a hide of the Void hanging in the air a hand over the floor, eyes all over its
## front, a maw beneath them, and four long arms trailing to the stone.
static func _horror(parts: Array[Part]) -> void:
	var body: ModelMeshes.Builder = ModelMeshes.Builder.new()
	_egg(body, FLESH, 0.62, 0.34, Vector3.ZERO, HORROR_HIDE, Vector3(1.0, 1.1, 0.8))
	body.box(FLESH, Vector3(0.26, 0.08, 0.06), _at(0.0, -0.12, 0.28), Color.BLACK)
	for eye in [
		Vector3(-0.14, 0.08, 0.25),
		Vector3(0.12, 0.12, 0.26),
		Vector3(0.0, 0.2, 0.22),
		Vector3(-0.2, 0.22, 0.16),
		Vector3(0.22, 0.02, 0.2),
		Vector3(0.05, -0.02, 0.29)
	]:
		body.lathe(BONE, RemainsModels.ovoid(0.05, 0.03, 4), _at(eye.x, eye.y, eye.z), 6, VOID_EYE)
	_add(parts, body, Vector3(0.0, 0.62, 0.0), Role.BODY)

	for corner in [Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0)]:
		var arm: ModelMeshes.Builder = ModelMeshes.Builder.new()
		for piece in 5:
			var along: float = float(piece) / 4.0
			var thick: float = lerpf(0.09, 0.03, along)
			arm.box(
				FLESH,
				Vector3(thick, 0.13, thick),
				_at(corner.x * along * 0.08, -0.06 - 0.12 * float(piece), corner.y * along * 0.06),
				HORROR_HIDE.darkened(0.15)
			)
		var phase: float = 0.0 if corner.x * corner.y > 0.0 else 0.5
		_add(parts, arm, Vector3(corner.x * 0.2, 0.42, corner.y * 0.12), Role.ARM, phase, corner.x)
