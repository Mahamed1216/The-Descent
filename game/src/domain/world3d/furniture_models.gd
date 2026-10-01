class_name FurnitureModels
extends RefCounted
## The furniture that holds things, as models: weapon racks, armour stands, tables, shelves of
## skulls and of bottles, barricades, and the alchemist's still. Each emptied state is a kind
## of its own, as [PropPainter] paints it, so a rack searched in the 2D world stands bare in
## the 3D one at the same moment.
##
## Built as [PropModels] builds everything: in metres, standing on the middle of the front of
## its footprint and reaching back north from it, at the size of the real thing.

## Every kind built here.
const KINDS: Array[StringName] = [
	&"weapon_rack",
	&"weapon_rack_empty",
	&"armour_stand",
	&"armour_stand_bare",
	&"weapon_table",
	&"weapon_table_empty",
	&"bone_shelf",
	&"bone_shelf_empty",
	&"potion_shelf",
	&"potion_shelf_empty",
	&"barricade",
	&"alchemy_table",
	&"still",
]

const WOOD: StringName = PropModels.WOOD
const IRON: StringName = PropModels.IRON
const STONE: StringName = PropModels.STONE
const CLAY: StringName = PropModels.CLAY
const WAX: StringName = PropModels.WAX

## Coloured glass, drawn in wax tinted: smooth, a little shiny, and no material of its own.
const GLASS_BLUE: Color = Color(0.45, 0.62, 0.95)
const GLASS_GREEN: Color = Color(0.5, 0.85, 0.35)
const GLASS_RED: Color = Color(0.85, 0.3, 0.28)
## A shelf of skulls is dark stone.
const NICHE: Color = Color(0.55, 0.55, 0.57)
## Copper, as clay and iron tinted towards it.
const COPPER: Color = Color(1.0, 0.78, 0.62)


## Adds [param kind] to [param m].
static func build(kind: StringName, m: ModelMeshes.Builder) -> void:
	match kind:
		&"weapon_rack":
			_weapon_rack(m, true)
		&"weapon_rack_empty":
			_weapon_rack(m, false)
		&"armour_stand":
			_armour_stand(m, true)
		&"armour_stand_bare":
			_armour_stand(m, false)
		&"weapon_table":
			_weapon_table(m, true)
		&"weapon_table_empty":
			_weapon_table(m, false)
		&"bone_shelf":
			_bone_shelf(m, true)
		&"bone_shelf_empty":
			_bone_shelf(m, false)
		&"potion_shelf":
			_potion_shelf(m, true)
		&"potion_shelf_empty":
			_potion_shelf(m, false)
		&"barricade":
			_barricade(m)
		&"alchemy_table":
			_alchemy_table(m)
		&"still":
			_still(m)


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)


## A rack of two posts and three rails, with spears, swords and an axe stood in it.
static func _weapon_rack(m: ModelMeshes.Builder, stocked: bool) -> void:
	var back: float = -0.22
	for x in [-0.95, 0.95]:
		m.box(WOOD, Vector3(0.09, 1.35, 0.09), _at(x, 0.675, back), PropModels.FRAME)
		m.box(WOOD, Vector3(0.12, 0.05, 0.42), _at(x, 0.025, back), PropModels.FRAME)
	m.box(WOOD, Vector3(1.99, 0.07, 0.1), _at(0.0, 1.28, back))
	m.box(WOOD, Vector3(1.99, 0.06, 0.1), _at(0.0, 0.32, back))
	m.box(WOOD, Vector3(1.99, 0.05, 0.3), _at(0.0, 0.05, back + 0.04))
	if not stocked:
		return
	var lean: Vector3 = Vector3(-0.13, 0.0, 0.0)
	for x in [-0.66, 0.66]:
		_spear(m, Vector3(x, 0.08, back + 0.1), lean)
	for x in [-0.33, 0.33]:
		_sword(m, Vector3(x, 0.08, back + 0.1), lean)
	_axe(m, Vector3(0.0, 0.08, back + 0.1), lean)


## A spear stood on its butt at [param foot], leaning by [param lean].
static func _spear(m: ModelMeshes.Builder, foot: Vector3, lean: Vector3) -> void:
	var stand: Transform3D = ModelMeshes.at(foot, lean)
	m.box(WOOD, Vector3(0.035, 1.55, 0.035), stand * _at(0.0, 0.775, 0.0), PropModels.FRAME)
	m.box(IRON, Vector3(0.07, 0.26, 0.018), stand * _at(0.0, 1.68, 0.0))


## A sword stood on its point at [param foot], leaning by [param lean].
static func _sword(m: ModelMeshes.Builder, foot: Vector3, lean: Vector3) -> void:
	var stand: Transform3D = ModelMeshes.at(foot, lean)
	m.box(IRON, Vector3(0.06, 0.95, 0.016), stand * _at(0.0, 0.48, 0.0))
	m.box(IRON, Vector3(0.26, 0.035, 0.04), stand * _at(0.0, 0.97, 0.0))
	m.box(WOOD, Vector3(0.035, 0.2, 0.035), stand * _at(0.0, 1.09, 0.0), PropModels.FRAME)
	m.box(IRON, Vector3(0.06, 0.05, 0.06), stand * _at(0.0, 1.21, 0.0))


## An axe stood on its haft at [param foot], leaning by [param lean].
static func _axe(m: ModelMeshes.Builder, foot: Vector3, lean: Vector3) -> void:
	var stand: Transform3D = ModelMeshes.at(foot, lean)
	m.box(WOOD, Vector3(0.045, 1.25, 0.045), stand * _at(0.0, 0.625, 0.0), PropModels.FRAME)
	m.box(IRON, Vector3(0.24, 0.2, 0.025), stand * _at(0.1, 1.15, 0.0))


## A stand of a cross of feet, a pole and a crossbar for shoulders, with a breastplate,
## pauldrons and a great helm on it, or bare once someone has taken them.
static func _armour_stand(m: ModelMeshes.Builder, dressed: bool) -> void:
	var back: float = -0.3
	m.box(WOOD, Vector3(0.7, 0.07, 0.1), _at(0.0, 0.035, back), PropModels.FRAME)
	m.box(WOOD, Vector3(0.1, 0.07, 0.6), _at(0.0, 0.035, back), PropModels.FRAME)
	m.box(WOOD, Vector3(0.07, 1.6, 0.07), _at(0.0, 0.8, back), PropModels.FRAME)
	m.box(WOOD, Vector3(0.62, 0.06, 0.06), _at(0.0, 1.45, back), PropModels.FRAME)
	if not dressed:
		return
	var oval: Basis = Basis.from_scale(Vector3(1.0, 1.0, 0.62))
	(
		m
		. lathe(
			IRON,
			PackedVector2Array(
				[
					Vector2(0.2, 0.0),
					Vector2(0.23, 0.12),
					Vector2(0.21, 0.28),
					Vector2(0.27, 0.48),
					Vector2(0.28, 0.6),
					Vector2(0.16, 0.66),
					Vector2(0.0, 0.67),
				]
			),
			Transform3D(oval, Vector3(0.0, 0.82, back))
		)
	)
	for side in [-1.0, 1.0]:
		m.lathe(
			IRON,
			PackedVector2Array(
				[Vector2(0.15, 0.0), Vector2(0.14, 0.06), Vector2(0.09, 0.12), Vector2(0.0, 0.14)]
			),
			_at(side * 0.3, 1.36, back, Vector3(0.0, 0.0, -side * 0.5))
		)
	(
		m
		. lathe(
			IRON,
			PackedVector2Array(
				[
					Vector2(0.14, 0.0),
					Vector2(0.15, 0.12),
					Vector2(0.145, 0.28),
					Vector2(0.11, 0.32),
					Vector2(0.0, 0.33),
				]
			),
			_at(0.0, 1.5, back),
			12
		)
	)
	m.box(IRON, Vector3(0.18, 0.025, 0.02), _at(0.0, 1.69, back + 0.145), PropModels.HOLLOW)


## A trestle table with blades and a mace laid on it, or bare.
static func _weapon_table(m: ModelMeshes.Builder, laden: bool) -> void:
	var top: float = 0.82
	_table(m, Vector2(2.6, 0.85), top)
	if not laden:
		return
	var back: float = -0.45
	m.box(
		IRON,
		Vector3(1.05, 0.018, 0.075),
		_at(-0.45, top + 0.01, back + 0.12, Vector3(0.0, 0.1, 0.0))
	)
	m.box(IRON, Vector3(0.04, 0.03, 0.3), _at(0.1, top + 0.02, back + 0.17))
	m.box(WOOD, Vector3(0.22, 0.035, 0.04), _at(0.24, top + 0.02, back + 0.17), PropModels.FRAME)
	m.box(
		WOOD,
		Vector3(0.8, 0.04, 0.045),
		_at(0.65, top + 0.02, back - 0.15, Vector3(0.0, -0.3, 0.0)),
		PropModels.FRAME
	)
	m.box(
		IRON, Vector3(0.2, 0.025, 0.22), _at(1.0, top + 0.015, back - 0.25, Vector3(0.0, -0.3, 0.0))
	)
	m.lathe(
		IRON,
		PackedVector2Array(
			[
				Vector2(0.0, 0.0),
				Vector2(0.08, 0.04),
				Vector2(0.09, 0.09),
				Vector2(0.06, 0.15),
				Vector2(0.0, 0.17)
			]
		),
		_at(-1.05, top + 0.09, back - 0.18, Vector3(0.0, 0.0, PI * 0.5)),
		10
	)
	m.box(WOOD, Vector3(0.5, 0.04, 0.04), _at(-0.75, top + 0.085, back - 0.18), PropModels.FRAME)


## A table [param size] metres across and deep, its top at [param top], standing on four
## legs with a stretcher between them.
static func _table(m: ModelMeshes.Builder, size: Vector2, top: float) -> void:
	var middle: float = -size.y * 0.5
	m.box(WOOD, Vector3(size.x, 0.08, size.y), _at(0.0, top - 0.04, middle))
	for x in [-size.x * 0.5 + 0.12, size.x * 0.5 - 0.12]:
		for z in [-0.1, -size.y + 0.1]:
			m.box(
				WOOD, Vector3(0.1, top - 0.08, 0.1), _at(x, (top - 0.08) * 0.5, z), PropModels.FRAME
			)
	m.box(WOOD, Vector3(size.x - 0.3, 0.06, 0.06), _at(0.0, 0.22, middle), PropModels.FRAME)


## A tall case of shelves, its back panel and sides of [param finish] tinted [param tint].
static func _case(
	m: ModelMeshes.Builder, size: Vector3, shelves: Array[float], finish: StringName, tint: Color
) -> void:
	var back: float = -size.z
	m.box(
		finish,
		Vector3(size.x, size.y, 0.04),
		_at(0.0, size.y * 0.5, back + 0.02),
		tint.darkened(0.35)
	)
	for x in [-size.x * 0.5 + 0.03, size.x * 0.5 - 0.03]:
		m.box(finish, Vector3(0.06, size.y, size.z), _at(x, size.y * 0.5, -size.z * 0.5), tint)
	m.box(finish, Vector3(size.x, 0.06, size.z), _at(0.0, size.y - 0.03, -size.z * 0.5), tint)
	for shelf in shelves:
		m.box(
			finish,
			Vector3(size.x - 0.1, 0.05, size.z - 0.04),
			_at(0.0, shelf, -size.z * 0.5 - 0.02),
			tint
		)


## A skull of [param finish], [param size] metres tall, sitting at [param at] and turned
## [param turn] radians.
static func skull(m: ModelMeshes.Builder, at: Vector3, size: float, turn: float) -> void:
	var place: Transform3D = ModelMeshes.at(at, Vector3(0.0, turn, 0.0))
	var scale: float = size / 0.17
	var head: Transform3D = (
		place * Transform3D(Basis.from_scale(Vector3(scale, scale, scale * 1.15)), Vector3.ZERO)
	)
	(
		m
		. lathe(
			STONE,
			PackedVector2Array(
				[
					Vector2(0.0, 0.0),
					Vector2(0.055, 0.005),
					Vector2(0.08, 0.05),
					Vector2(0.088, 0.1),
					Vector2(0.07, 0.15),
					Vector2(0.0, 0.17),
				]
			),
			head,
			10,
			PropModels.IVORY
		)
	)
	for side in [-1.0, 1.0]:
		m.box(
			STONE,
			Vector3(0.035, 0.03, 0.01) * scale,
			place * _at(side * 0.03 * scale, 0.085 * scale, 0.09 * scale * 1.15),
			PropModels.HOLLOW
		)


## Stone niches of skulls over a shelf of long bones; emptied, the skulls are gone.
static func _bone_shelf(m: ModelMeshes.Builder, stocked: bool) -> void:
	var size: Vector3 = Vector3(1.85, 1.9, 0.46)
	var shelves: Array[float] = [0.08, 0.68, 1.28]
	_case(m, size, shelves, STONE, NICHE)
	if not stocked:
		skull(m, Vector3(-0.55, 0.705, -0.22), 0.16, 0.3)
		return
	for row in [0.705, 1.305]:
		for index in 4:
			var x: float = -0.6 + 0.4 * float(index)
			skull(m, Vector3(x, row, -0.22), 0.17, (float(index) - 1.5) * 0.15)
	for index in 4:
		var z: float = -0.12 - 0.07 * float(index)
		m.box(
			STONE,
			Vector3(1.3, 0.045, 0.05),
			_at(0.05 * float(index), 0.13, z, Vector3(0.0, 0.04, 0.0)),
			PropModels.IVORY
		)


## A bottle [param height] tall of glass tinted [param tint], corked, standing at [param at].
static func _bottle(m: ModelMeshes.Builder, at: Vector3, height: float, tint: Color) -> void:
	var body: float = height * 0.62
	(
		m
		. lathe(
			WAX,
			PackedVector2Array(
				[
					Vector2(0.05, 0.0),
					Vector2(0.055, body * 0.5),
					Vector2(0.05, body),
					Vector2(0.02, body + 0.03),
					Vector2(0.018, height),
					Vector2(0.0, height),
				]
			),
			ModelMeshes.at(at),
			8,
			tint
		)
	)
	m.box(
		WOOD,
		Vector3(0.03, 0.03, 0.03),
		ModelMeshes.at(at + Vector3(0.0, height + 0.012, 0.0)),
		PropModels.FRAME
	)


## Wooden shelves of bottles of coloured glass; emptied, one is left.
static func _potion_shelf(m: ModelMeshes.Builder, stocked: bool) -> void:
	var size: Vector3 = Vector3(2.7, 1.9, 0.42)
	var shelves: Array[float] = [0.08, 0.7, 1.3]
	_case(m, size, shelves, WOOD, Color.WHITE)
	var colours: Array[Color] = [GLASS_BLUE, GLASS_GREEN, GLASS_RED, GLASS_BLUE, GLASS_GREEN]
	if not stocked:
		_bottle(m, Vector3(0.3, 0.725, -0.2), 0.24, GLASS_BLUE)
		return
	for row in [0.725, 1.325]:
		for index in 5:
			var x: float = -1.05 + 0.52 * float(index)
			var height: float = 0.22 + 0.06 * float((index + int(row * 10.0)) % 3)
			_bottle(m, Vector3(x, row, -0.2), height, colours[index])


## A barricade of stakes on a beam, braced by crossed legs at both ends and the middle.
static func _barricade(m: ModelMeshes.Builder) -> void:
	var beam: float = -0.43
	m.box(WOOD, Vector3(3.65, 0.16, 0.16), _at(0.0, 0.62, beam), PropModels.FRAME)
	for x in [-1.6, 0.0, 1.6]:
		for turn in [-0.55, 0.55]:
			m.box(
				WOOD,
				Vector3(0.1, 1.1, 0.1),
				_at(x, 0.5, beam, Vector3(turn, 0.0, 0.0)),
				PropModels.FRAME
			)
	# Stakes rest on the beam and point out over the front of the barricade, their tips
	# reaching to its front edge and no further: what blocks a delver is what they see.
	var lean: float = 0.6
	var rise: Vector3 = Vector3(0.0, cos(lean), sin(lean))
	var length: float = 1.15
	for index in 9:
		var foot: Vector3 = Vector3(-1.6 + 0.4 * float(index), 0.25, -0.68)
		var tilt: Vector3 = Vector3(lean, 0.0, 0.0)
		m.box(WOOD, Vector3(0.08, length, 0.08), ModelMeshes.at(foot + rise * length * 0.5, tilt))
		m.box(IRON, Vector3(0.05, 0.14, 0.05), ModelMeshes.at(foot + rise * (length + 0.05), tilt))


## The alchemist's long table with great jars of coloured glass, a box and bottles on it.
static func _alchemy_table(m: ModelMeshes.Builder) -> void:
	var top: float = 0.86
	_table(m, Vector2(3.6, 0.95), top)
	var back: float = -0.5
	m.lathe(
		WAX,
		PackedVector2Array(
			[
				Vector2(0.2, 0.0),
				Vector2(0.24, 0.1),
				Vector2(0.24, 0.5),
				Vector2(0.15, 0.56),
				Vector2(0.15, 0.6),
				Vector2(0.0, 0.6)
			]
		),
		_at(-1.15, top, back),
		12,
		GLASS_BLUE
	)
	m.lathe(
		WAX,
		PackedVector2Array(
			[
				Vector2(0.22, 0.0),
				Vector2(0.26, 0.08),
				Vector2(0.26, 0.36),
				Vector2(0.2, 0.42),
				Vector2(0.0, 0.42)
			]
		),
		_at(-0.45, top, back),
		12,
		GLASS_GREEN
	)
	m.box(IRON, Vector3(0.6, 0.32, 0.45), _at(0.35, top + 0.16, back))
	for index in 3:
		_bottle(
			m,
			Vector3(1.0 + 0.22 * float(index), top, back + 0.05),
			0.26,
			[GLASS_BLUE, GLASS_GREEN, GLASS_RED][index]
		)


## A copper still on a stone furnace, a coiled pipe running down from its neck.
static func _still(m: ModelMeshes.Builder) -> void:
	var back: float = -0.5
	m.box(STONE, Vector3(1.6, 0.75, 0.95), _at(0.0, 0.375, back), NICHE.darkened(0.3))
	m.box(STONE, Vector3(0.6, 0.32, 0.02), _at(0.0, 0.3, back + 0.48), PropModels.HOLLOW)
	var pot: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.3, 0.02),
			Vector2(0.48, 0.28),
			Vector2(0.44, 0.52),
			Vector2(0.18, 0.74),
			Vector2(0.12, 0.9),
			Vector2(0.0, 0.92),
		]
	)
	m.lathe(CLAY, pot, _at(-0.15, 0.75, back), 16, COPPER)
	var pipe: Transform3D = _at(0.3, 1.6, back + 0.05, Vector3(0.0, 0.0, -0.6))
	m.box(IRON, Vector3(0.05, 0.05, 0.6), pipe, COPPER)
	m.box(IRON, Vector3(0.05, 0.9, 0.05), _at(0.62, 1.12, back), COPPER)
