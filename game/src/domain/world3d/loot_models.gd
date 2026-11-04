class_name LootModels
extends RefCounted
## What lies on the floor to be picked up, as models: gold, a door's key, and every item that
## is not already a model in someone's hand. A weapon, a shield or a light lies as the model
## it is held as ([HeldModels]); everything else is built here.
##
## Each is named for what it stands for: an item by its id, as [ItemPainter] names its icon,
## and gold, the door key and the bundle for an item with no icon as [FixturePainter] names
## their pictures. So the 3D view finds the model from the picture the 2D world draws, as it
## does for the furniture. Each is built lying on y nought, centred on its anchor (see
## [RemainsModels]), at the size of the real thing.
##
## Armour is drawn in its set's colours, as its icon is: the knight's steel trimmed in gold,
## the archer's leathers brown and the assassin's cloth near black.

## The knight's steel and its trim, the archer's leather and the assassin's cloth, and what
## each set's cloaks are cut from.
const STEEL: Color = Color(1.15, 1.15, 1.2)
const TRIM: Color = Color(1.0, 0.82, 0.45)
const LEATHER: Color = Color(0.75, 0.55, 0.36)
const SHADOW: Color = Color(0.42, 0.4, 0.4)
const ASH: Color = Color(0.62, 0.6, 0.58)
const KNIGHT_CLOTH: Color = Color(0.5, 0.52, 0.6)
## Coins, rope, a draught, a seal of bone gone pale, and the eye's iris.
const GOLD: Color = Color(1.8, 1.55, 0.62)
const HEMP: Color = Color(0.82, 0.66, 0.44)
const DRAUGHT: Color = Color(0.9, 0.2, 0.15)
const PALLID: Color = Color(1.05, 1.02, 0.95)
const IRIS: Color = Color(0.85, 0.35, 0.1)
## A mana draught's pale blue, and a novice's undyed wool gone grey-blue. Decision 0071.
const MANA: Color = Color(0.45, 0.68, 1.15)
const NOVICE_WOOL: Color = Color(0.42, 0.48, 0.66)
## The warrens' green: an antidote, and the bile of a carrier, which glows a little.
const ANTIDOTE: Color = Color(0.42, 0.62, 0.18)
const BILE: Color = Color(0.5, 0.85, 0.2)
const RAT_FLESH: Color = Color(0.85, 0.6, 0.52)
## Blacksteel, darker than any iron, and the gilt of a royal insignia.
const BLACKSTEEL: Color = Color(0.42, 0.43, 0.5)
const INSIGNIA: Color = Color(1.6, 1.25, 0.55)
## Dragonscale, red-bronze.
const DRAGONSCALE: Color = Color(0.85, 0.42, 0.26)
## Abyss silk, a venom sac, and the black of a lurker's spine.
const SILK: Color = Color(1.15, 1.12, 1.05)
const VENOM: Color = Color(0.5, 0.22, 0.6)
const CHITIN: Color = Color(0.22, 0.22, 0.28)
## The round glass eyes of a plague mask.
const MASK_GLASS: Color = Color(0.55, 0.6, 0.62)

const STONE: StringName = PropModels.STONE
const IRON: StringName = PropModels.IRON
const WAX: StringName = PropModels.WAX
const WOOD: StringName = PropModels.WOOD
const CLOTH: StringName = &"cloth"

## Each piece of armour, by item: the shape it is built as and its set's colour.
const ARMOUR: Dictionary = {
	&"knight_helm": [&"helm", STEEL],
	&"knight_cuirass": [&"cuirass", STEEL],
	&"knight_gauntlets": [&"gauntlets", STEEL],
	&"knight_greaves": [&"greaves", STEEL],
	&"knight_sabatons": [&"sabatons", STEEL],
	&"knight_mantle": [&"cloak", KNIGHT_CLOTH],
	&"archer_hood": [&"hood", LEATHER],
	&"archer_jerkin": [&"jerkin", LEATHER],
	&"archer_bracers": [&"cuffs", LEATHER],
	&"archer_leggings": [&"leggings", LEATHER],
	&"archer_boots": [&"boots", LEATHER],
	&"archer_cloak": [&"cloak", LEATHER],
	&"assassin_hood": [&"hood", SHADOW],
	&"assassin_jerkin": [&"jerkin", SHADOW],
	&"assassin_wraps": [&"cuffs", ASH],
	&"assassin_leggings": [&"leggings", SHADOW],
	&"assassin_boots": [&"boots", SHADOW],
	&"assassin_cloak": [&"cloak", SHADOW],
	&"novice_robe": [&"jerkin", NOVICE_WOOL],
	&"blacksteel_helm": [&"helm", BLACKSTEEL],
	&"blacksteel_cuirass": [&"cuirass", BLACKSTEEL],
	&"blacksteel_gauntlets": [&"gauntlets", BLACKSTEEL],
	&"dragonscale_helm": [&"helm", DRAGONSCALE],
	&"dragonscale_cuirass": [&"cuirass", DRAGONSCALE],
	&"dragonscale_gauntlets": [&"gauntlets", DRAGONSCALE],
	&"dragonscale_greaves": [&"greaves", DRAGONSCALE],
}

## Everything else built here: the rest of the items, then gold, the door key and the bundle.
const OTHERS: Array[StringName] = [
	&"healing_draught",
	&"mana_draught",
	&"eye_of_cthulhu",
	&"pallid_seal",
	&"pallbearers_cord",
	&"climbing_rope",
	&"skeleton_key",
	&"hulk_jawbone",
	&"knucklebones",
	&"rattler_skull",
	&"antidote",
	&"plague_mask",
	&"rat_tail",
	&"carrier_bile",
	&"spider_silk",
	&"venom_sac",
	&"spider_spine",
	&"royal_insignia",
	&"dragon_scale",
	&"crown_of_the_last_king",
	&"gilded_idol",
	&"blessed_water",
	&"void_shard",
	&"oracle_brain",
	&"arrows",
	&"gold",
	&"key",
	&"drop",
]


## Every kind built here.
static func kinds() -> Array[StringName]:
	var found: Array[StringName] = []
	for id: StringName in ARMOUR.keys():
		found.append(id)
	found.append_array(OTHERS)
	return found


## Whether [param kind] is built here.
static func builds(kind: StringName) -> bool:
	return ARMOUR.has(kind) or OTHERS.has(kind)


## Adds [param kind] to [param m].
static func build(kind: StringName, m: ModelMeshes.Builder) -> void:
	if ARMOUR.has(kind):
		_armour(m, ARMOUR[kind][0], ARMOUR[kind][1])
		return
	match kind:
		&"healing_draught":
			_draught(m)
		&"mana_draught":
			_draught(m, MANA)
		&"eye_of_cthulhu":
			_eye(m)
		&"pallid_seal":
			_seal(m)
		&"pallbearers_cord":
			_coil(m, 0.07, 0.008, 2, SHADOW)
			m.box(
				CLOTH,
				Vector3(0.03, 0.012, 0.09),
				_at(0.1, 0.006, 0.02, Vector3(0.0, 0.4, 0.0)),
				TRIM
			)
		&"climbing_rope":
			_coil(m, 0.16, 0.02, 4, HEMP)
		&"skeleton_key":
			_key(m, PropModels.IVORY, STONE)
		&"arrows":
			_arrows(m)
		&"key":
			_key(m, TRIM, IRON)
		&"hulk_jawbone":
			_jawbone(m)
		&"knucklebones":
			_knucklebones(m)
		&"rattler_skull":
			FurnitureModels.skull(m, Vector3(0.0, 0.0, -0.02), 0.17, 0.3)
		&"antidote":
			_antidote(m)
		&"plague_mask":
			_plague_mask(m)
		&"rat_tail":
			_rat_tail(m)
		&"carrier_bile":
			_bile(m)
		&"spider_silk":
			_silk(m)
		&"venom_sac":
			_venom_sac(m)
		&"spider_spine":
			_spine(m)
		&"crown_of_the_last_king":
			var band: PackedVector2Array = PackedVector2Array(
				[Vector2(0.09, 0.0), Vector2(0.1, 0.0), Vector2(0.1, 0.05), Vector2(0.09, 0.05)]
			)
			m.lathe(IRON, band, Transform3D.IDENTITY, 14, GOLD)
			for point in 6:
				var turn: float = TAU * float(point) / 6.0
				m.box(
					IRON,
					Vector3(0.025, 0.06, 0.01),
					_at(
						cos(turn) * 0.095,
						0.07,
						sin(turn) * 0.095,
						Vector3(0.0, -turn + PI * 0.5, 0.0)
					),
					GOLD
				)
			m.box(WAX, Vector3(0.025, 0.025, 0.012), _at(0.0, 0.03, 0.1), Color(1.6, 0.3, 0.3))
		&"gilded_idol":
			m.box(IRON, Vector3(0.08, 0.03, 0.08), _at(0.0, 0.015, 0.0), GOLD.darkened(0.2))
			m.lathe(IRON, RemainsModels.ovoid(0.12, 0.035, 6), _at(0.0, 0.03, 0.0), 8, GOLD)
			m.lathe(IRON, RemainsModels.ovoid(0.05, 0.025, 6), _at(0.0, 0.15, 0.0), 8, GOLD)
		&"blessed_water":
			var vial: PackedVector2Array = PackedVector2Array(
				[
					Vector2(0.0, 0.0),
					Vector2(0.04, 0.0),
					Vector2(0.045, 0.07),
					Vector2(0.015, 0.1),
					Vector2(0.0, 0.1)
				]
			)
			m.lathe(WAX, vial, Transform3D.IDENTITY, 10, Color(0.8, 0.9, 1.1))
			_disc(m, WAX, 0.02, 0.025, _at(0.0, 0.1, 0.0), INSIGNIA)
		&"void_shard":
			m.box(
				STONE,
				Vector3(0.06, 0.03, 0.16),
				_at(0.0, 0.015, 0.0, Vector3(0.0, 0.5, 0.0)),
				Color(0.15, 0.12, 0.2)
			)
			m.box(
				WAX,
				Vector3(0.025, 0.035, 0.07),
				_at(0.0, 0.02, 0.0, Vector3(0.0, 0.5, 0.0)),
				Color(1.3, 0.8, 2.0)
			)
		&"oracle_brain":
			m.lathe(
				WAX,
				RemainsModels.ovoid(0.2, 0.09, 8),
				Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.07, -0.1)),
				10,
				RAT_FLESH.darkened(0.15)
			)
			m.box(WAX, Vector3(0.01, 0.06, 0.2), _at(0.0, 0.1, 0.0), RAT_FLESH.darkened(0.45))
		&"dragon_scale":
			m.lathe(IRON, _dome(0.08, 0.025, 4), Transform3D.IDENTITY, 10, DRAGONSCALE)
			m.box(IRON, Vector3(0.012, 0.03, 0.15), _at(0.0, 0.012, 0.0), INSIGNIA)
		&"royal_insignia":
			_disc(m, IRON, 0.05, 0.012, Transform3D.IDENTITY, INSIGNIA)
			m.box(IRON, Vector3(0.04, 0.01, 0.045), _at(0.0, 0.016, 0.0), INSIGNIA.darkened(0.3))
		&"gold":
			_gold(m)
		&"drop":
			_bundle(m)


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## A dome's outline, [param radius] across at its rim and [param height] tall, from its rim
## up over its crown: a helm, a hood fallen in on itself.
static func _dome(radius: float, height: float, steps: int = 6) -> PackedVector2Array:
	var profile: PackedVector2Array = PackedVector2Array()
	for step in steps:
		var angle: float = PI * 0.5 * float(step) / float(steps)
		profile.append(Vector2(cos(angle) * radius, sin(angle) * height))
	profile.append(Vector2(0.0, height))
	return profile


## A turned disc [param radius] across and [param thick] deep, lying flat at [param place].
static func _disc(
	m: ModelMeshes.Builder,
	finish: StringName,
	radius: float,
	thick: float,
	place: Transform3D,
	tint: Color
) -> void:
	var profile: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(radius, 0.0), Vector2(radius, thick), Vector2(0.0, thick)]
	)
	m.lathe(finish, profile, place, 12, tint)


## A piece of armour built as [param shape], in [param tint].
static func _armour(m: ModelMeshes.Builder, shape: StringName, tint: Color) -> void:
	var plate: bool = tint == STEEL or tint == BLACKSTEEL or tint == DRAGONSCALE
	var finish: StringName = IRON if plate else CLOTH
	match shape:
		&"helm":
			m.lathe(IRON, _dome(0.13, 0.2), Transform3D.IDENTITY, 12, STEEL)
			_disc(m, IRON, 0.15, 0.02, Transform3D.IDENTITY, TRIM)
			m.box(IRON, Vector3(0.025, 0.12, 0.02), _at(0.0, 0.08, 0.13), STEEL)
		&"hood":
			m.lathe(CLOTH, _dome(0.2, 0.12), Transform3D.IDENTITY, 10, tint)
			m.box(
				CLOTH,
				Vector3(0.12, 0.03, 0.22),
				_at(0.0, 0.015, -0.24, Vector3(0.2, 0.0, 0.0)),
				tint
			)
		&"cuirass":
			_torso(m, IRON, 0.44, 0.5, 0.05, STEEL)
			m.box(IRON, Vector3(0.03, 0.012, 0.44), _at(0.0, 0.055, 0.0), TRIM)
		&"jerkin":
			_torso(m, CLOTH, 0.5, 0.56, 0.03, tint)
			for side in [-1.0, 1.0]:
				m.box(
					CLOTH,
					Vector3(0.18, 0.03, 0.14),
					_at(side * 0.32, 0.015, -0.18, Vector3(0.0, side * 0.5, 0.0)),
					tint
				)
		&"gauntlets", &"cuffs":
			for side in [-1.0, 1.0]:
				var place: Transform3D = _at(
					side * 0.1, 0.04, 0.0, Vector3(0.0, side * 0.3, PI * 0.5)
				)
				var tube: PackedVector2Array = PackedVector2Array(
					[Vector2(0.04, 0.0), Vector2(0.045, 0.08), Vector2(0.038, 0.16)]
				)
				m.lathe(finish, tube, place * _at(0.0, -0.08, 0.0), 10, tint)
				if shape == &"gauntlets":
					m.box(IRON, Vector3(0.1, 0.04, 0.09), _at(side * 0.13, 0.02, 0.11), STEEL)
		&"greaves":
			for side in [-1.0, 1.0]:
				var shin: PackedVector2Array = PackedVector2Array(
					[
						Vector2(-0.06, 0.0),
						Vector2(0.06, 0.0),
						Vector2(0.07, 0.3),
						Vector2(-0.07, 0.3)
					]
				)
				m.extrude(
					IRON,
					shin,
					0.03,
					_at(side * 0.1, 0.015, 0.15, Vector3(-PI * 0.5, side * 0.15, 0.0)),
					STEEL
				)
		&"leggings":
			for side in [-1.0, 1.0]:
				var leg: PackedVector2Array = PackedVector2Array(
					[
						Vector2(-0.08, 0.0),
						Vector2(0.08, 0.0),
						Vector2(0.07, 0.62),
						Vector2(-0.09, 0.62)
					]
				)
				m.extrude(
					CLOTH,
					leg,
					0.035,
					_at(side * 0.09, 0.018, 0.31, Vector3(-PI * 0.5, side * 0.06, 0.0)),
					tint
				)
		&"sabatons", &"boots":
			for side in [-1.0, 1.0]:
				var turn: float = side * 0.25
				m.box(
					finish,
					Vector3(0.1, 0.07, 0.26),
					_at(side * 0.1, 0.035, 0.03, Vector3(0.0, turn, 0.0)),
					tint
				)
				var shaft: float = 0.12 if plate else 0.2
				m.box(
					finish,
					Vector3(0.1, shaft, 0.1),
					_at(side * 0.1 - sin(turn) * 0.08, shaft * 0.5, -0.07, Vector3(0.0, turn, 0.0)),
					tint
				)
		&"cloak":
			var folded: PackedVector2Array = PackedVector2Array(
				[
					Vector2(-0.3, 0.0),
					Vector2(0.3, 0.0),
					Vector2(0.27, 0.4),
					Vector2(0.0, 0.44),
					Vector2(-0.27, 0.4),
				]
			)
			m.extrude(CLOTH, folded, 0.06, _at(0.0, 0.03, 0.22, Vector3(-PI * 0.5, 0.0, 0.0)), tint)
			m.box(CLOTH, Vector3(0.5, 0.025, 0.12), _at(0.0, 0.07, 0.05), tint)
			m.box(IRON, Vector3(0.05, 0.02, 0.05), _at(0.0, 0.09, -0.02), TRIM)


## A body's front and back, [param wide] by [param long], lying face up: a breastplate or a
## jerkin.
static func _torso(
	m: ModelMeshes.Builder, finish: StringName, wide: float, long: float, thick: float, tint: Color
) -> void:
	var half: float = wide * 0.5
	var outline: PackedVector2Array = PackedVector2Array(
		[
			Vector2(-half * 0.8, 0.0),
			Vector2(half * 0.8, 0.0),
			Vector2(half, long * 0.7),
			Vector2(half * 0.6, long),
			Vector2(half * 0.25, long * 0.88),
			Vector2(-half * 0.25, long * 0.88),
			Vector2(-half * 0.6, long),
			Vector2(-half, long * 0.7),
		]
	)
	m.extrude(
		finish,
		outline,
		thick,
		_at(0.0, thick * 0.5, long * 0.5, Vector3(-PI * 0.5, 0.0, 0.0)),
		tint
	)


## A round-bellied flask of red standing corked.
static func _draught(m: ModelMeshes.Builder, tint: Color = DRAUGHT) -> void:
	var flask: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.05, 0.004),
			Vector2(0.065, 0.05),
			Vector2(0.05, 0.1),
			Vector2(0.02, 0.13),
			Vector2(0.018, 0.17),
			Vector2(0.0, 0.17),
		]
	)
	m.lathe(WAX, flask, Transform3D.IDENTITY, 10, tint)
	_disc(m, WOOD, 0.021, 0.03, _at(0.0, 0.165, 0.0), Color.WHITE)


## An eye as big as a fist, iris up, staring.
static func _eye(m: ModelMeshes.Builder) -> void:
	m.lathe(STONE, RemainsModels.ovoid(0.16, 0.08, 10), Transform3D.IDENTITY, 12, PALLID)
	_disc(m, WAX, 0.04, 0.008, _at(0.0, 0.155, 0.0), IRIS)
	_disc(m, STONE, 0.018, 0.01, _at(0.0, 0.158, 0.0), PropModels.HOLLOW)


## A seal of bone gone pale: a disc, its rim raised and a boss at its heart.
static func _seal(m: ModelMeshes.Builder) -> void:
	_disc(m, STONE, 0.07, 0.018, Transform3D.IDENTITY, PALLID)
	var rim: PackedVector2Array = PackedVector2Array(
		[Vector2(0.055, 0.0), Vector2(0.07, 0.0), Vector2(0.07, 0.008), Vector2(0.055, 0.008)]
	)
	m.lathe(STONE, rim, _at(0.0, 0.018, 0.0), 12, PALLID)
	_disc(m, STONE, 0.022, 0.012, _at(0.0, 0.018, 0.0), PALLID)


## Rope coiled [param turns] times, each turn [param radius] across, [param thick] thick.
static func _coil(
	m: ModelMeshes.Builder, radius: float, thick: float, turns: int, tint: Color
) -> void:
	for turn in turns:
		var ring: PackedVector2Array = PackedVector2Array()
		var across: float = radius * (1.0 - 0.06 * float(turn))
		for step in 7:
			var angle: float = -PI * 0.5 + TAU * float(step) / 6.0
			ring.append(Vector2(across + cos(angle) * thick, sin(angle) * thick))
		m.lathe(CLOTH, ring, _at(0.0, thick * (1.0 + 1.7 * float(turn)), 0.0), 14, tint)


## A key lying on its side: a ring to hold it by, a long shank and a toothed bit.
static func _key(m: ModelMeshes.Builder, tint: Color, finish: StringName) -> void:
	var bow: PackedVector2Array = PackedVector2Array()
	for step in 7:
		var angle: float = -PI * 0.5 + TAU * float(step) / 6.0
		bow.append(Vector2(0.035 + cos(angle) * 0.01, sin(angle) * 0.01))
	m.lathe(finish, bow, _at(-0.11, 0.01, 0.0), 10, tint)
	m.box(finish, Vector3(0.16, 0.016, 0.016), _at(0.0, 0.01, 0.0), tint)
	m.box(finish, Vector3(0.03, 0.016, 0.05), _at(0.07, 0.01, 0.025), tint)
	m.box(finish, Vector3(0.012, 0.016, 0.03), _at(0.05, 0.01, 0.02), tint)


## Arrows lying where they fell, or a bundle of them: shafts side by side, iron heads one way and
## fletching the other. Decision 0070.
static func _arrows(m: ModelMeshes.Builder) -> void:
	for index in 3:
		var across: float = (float(index) - 1.0) * 0.022
		var turn: float = (float(index) - 1.0) * 0.12
		m.box(WOOD, Vector3(0.5, 0.008, 0.008), _at(0.0, 0.006, across, Vector3(0.0, turn, 0.0)))
		var tip: Vector3 = Vector3(cos(turn), 0.0, -sin(turn)) * 0.26
		m.box(IRON, Vector3(0.04, 0.01, 0.016), _at(tip.x, 0.006, across + tip.z), STEEL)
		m.box(
			CLOTH,
			Vector3(0.07, 0.004, 0.02),
			_at(-tip.x * 0.85, 0.008, across - tip.z * 0.85),
			DRAUGHT
		)


## A giant's lower jaw lying on its back, its teeth up.
static func _jawbone(m: ModelMeshes.Builder) -> void:
	var outline: PackedVector2Array = PackedVector2Array()
	for step in 9:
		var angle: float = PI * float(step) / 8.0
		outline.append(Vector2(cos(angle) * 0.24, sin(angle) * 0.2))
	for step in 9:
		var angle: float = PI * float(8 - step) / 8.0
		outline.append(Vector2(cos(angle) * 0.16, sin(angle) * 0.12))
	var lying: Transform3D = _at(0.0, 0.03, 0.1, Vector3(-PI * 0.5, 0.0, 0.0))
	m.extrude(STONE, outline, 0.06, lying, PropModels.IVORY)
	for step in 7:
		var angle: float = PI * (0.1 + 0.8 * float(step) / 6.0)
		var at: Vector2 = Vector2(cos(angle), sin(angle)) * 0.2
		m.box(STONE, Vector3(0.03, 0.035, 0.03), _at(at.x, 0.075, 0.1 - at.y), PropModels.IVORY)


## Four knucklebones thrown, as a game is played with them.
static func _knucklebones(m: ModelMeshes.Builder) -> void:
	var thrown: Array = [
		[Vector3(-0.05, 0.0, 0.0), 0.4],
		[Vector3(0.04, 0.0, -0.04), -0.7],
		[Vector3(0.03, 0.0, 0.05), 1.3],
		[Vector3(-0.02, 0.0, -0.07), 2.2],
	]
	for knuckle: Array in thrown:
		var at: Vector3 = knuckle[0]
		m.box(
			STONE,
			Vector3(0.04, 0.022, 0.026),
			_at(at.x, 0.011, at.z, Vector3(0.0, knuckle[1], 0.0)),
			PropModels.IVORY
		)
		m.box(
			STONE,
			Vector3(0.016, 0.03, 0.03),
			_at(at.x, 0.015, at.z, Vector3(0.0, knuckle[1], 0.0)),
			PropModels.IVORY
		)


## Coins heaped and scattered: a little mound of gold.
static func _gold(m: ModelMeshes.Builder) -> void:
	var coins: Array = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.007, 0.004),
		Vector3(0.004, 0.014, -0.003),
		Vector3(0.05, 0.0, 0.02),
		Vector3(0.048, 0.007, 0.024),
		Vector3(-0.05, 0.0, 0.01),
		Vector3(-0.046, 0.007, 0.006),
		Vector3(-0.02, 0.0, -0.05),
		Vector3(0.03, 0.0, -0.045),
		Vector3(0.09, 0.0, -0.02),
		Vector3(-0.09, 0.0, 0.04),
		Vector3(0.02, 0.0, 0.07),
	]
	for coin: Vector3 in coins:
		_disc(m, IRON, 0.024, 0.006, _at(coin.x, coin.y, coin.z, Vector3(0.12, 0.0, 0.0)), GOLD)


## A sack tied at its neck, for whatever has no picture of its own.
static func _bundle(m: ModelMeshes.Builder) -> void:
	var sack: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.11, 0.01),
			Vector2(0.13, 0.08),
			Vector2(0.09, 0.15),
			Vector2(0.035, 0.18),
			Vector2(0.05, 0.22),
			Vector2(0.0, 0.23),
		]
	)
	m.lathe(CLOTH, sack, Transform3D.IDENTITY, 10, HEMP)


## A squat flask of green, its stopper waxed down.
static func _antidote(m: ModelMeshes.Builder) -> void:
	var flask: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.06, 0.0),
			Vector2(0.065, 0.07),
			Vector2(0.03, 0.1),
			Vector2(0.02, 0.13),
			Vector2(0.0, 0.13),
		]
	)
	m.lathe(WAX, flask, Transform3D.IDENTITY, 10, ANTIDOTE)
	_disc(m, WAX, 0.024, 0.02, _at(0.0, 0.125, 0.0), PropModels.IVORY)


## A beaked leather mask lying on its side: the face a shallow dome, the beak a long cone
## out of it, two glass eyes over the beak.
static func _plague_mask(m: ModelMeshes.Builder) -> void:
	m.lathe(CLOTH, _dome(0.1, 0.06), _at(0.0, 0.0, -0.05), 10, LEATHER)
	var beak: PackedVector2Array = PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(0.045, 0.0), Vector2(0.02, 0.15), Vector2(0.0, 0.2)]
	)
	m.lathe(CLOTH, beak, _at(0.0, 0.04, 0.0, Vector3(PI * 0.5 - 0.25, 0.0, 0.0)), 8, LEATHER)
	for side in [-1.0, 1.0]:
		_disc(m, WAX, 0.022, 0.01, _at(side * 0.04, 0.06, 0.0), MASK_GLASS)


## A long tail lying in a lazy curve, thick at the root and thin at the tip.
static func _rat_tail(m: ModelMeshes.Builder) -> void:
	var pieces: int = 8
	for piece in pieces:
		var along: float = float(piece) / float(pieces - 1)
		var x: float = -0.14 + 0.28 * along
		var z: float = sin(along * PI * 1.2) * 0.05
		var thick: float = lerpf(0.022, 0.006, along)
		m.box(
			CLOTH,
			Vector3(0.045, thick, thick),
			_at(x, thick * 0.5, z, Vector3(0.0, -cos(along * PI * 1.2) * 0.6, 0.0)),
			RAT_FLESH
		)


## A stoppered jar of a carrier's bile.
static func _bile(m: ModelMeshes.Builder) -> void:
	var jar: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.06, 0.0),
			Vector2(0.065, 0.11),
			Vector2(0.04, 0.13),
			Vector2(0.0, 0.13),
		]
	)
	m.lathe(WAX, jar, Transform3D.IDENTITY, 10, BILE)
	_disc(m, WOOD, 0.042, 0.03, _at(0.0, 0.125, 0.0), Color.WHITE)


## A hank of silk lying wound in a few loose turns, tied across.
static func _silk(m: ModelMeshes.Builder) -> void:
	_coil(m, 0.06, 0.009, 3, SILK)
	m.box(CLOTH, Vector3(0.02, 0.03, 0.14), _at(0.0, 0.02, 0.0), LEATHER)


## A swollen sac lying on its side, the stump of its duct out of one end.
static func _venom_sac(m: ModelMeshes.Builder) -> void:
	var lying: Basis = Basis(Vector3.RIGHT, PI * 0.5)
	m.lathe(
		WAX,
		RemainsModels.ovoid(0.14, 0.055, 8),
		Transform3D(lying, Vector3(0.0, 0.05, -0.07)),
		10,
		VENOM
	)
	m.box(WAX, Vector3(0.015, 0.015, 0.04), _at(0.0, 0.05, 0.085), RAT_FLESH)


## A jointed black spine lying along the floor, a spur off each plate.
static func _spine(m: ModelMeshes.Builder) -> void:
	for plate in 7:
		var z: float = -0.18 + 0.06 * float(plate)
		var wide: float = 0.06 - 0.004 * float(plate)
		m.box(STONE, Vector3(wide, 0.035, 0.045), _at(0.0, 0.0175, z), CHITIN)
		for side in [-1.0, 1.0]:
			m.box(
				STONE,
				Vector3(0.05, 0.012, 0.012),
				_at(side * (wide * 0.5 + 0.02), 0.02, z, Vector3(0.0, side * 0.5, 0.0)),
				CHITIN
			)
