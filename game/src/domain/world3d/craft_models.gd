class_name CraftModels
extends RefCounted
## The crucible's things lying on the floor, as models: the shapes every reagent is drawn as, a
## recipe book and a torn page. Decision 0039.
##
## Named as [CraftItemPainter] names their pictures, so the 3D view finds the model from the
## picture the 2D world draws, as it does for all loot. A reagent wears its look's model; the
## model keeps its own colours, as every look borrowed by a new item does in the 3D view. Built
## lying on y nought at the size of the real thing, and none of them gives off light: a pinch of
## ember ash in a dark room stays as dark as the room.

const KINDS: Array[StringName] = [
	&"reagent_dust",
	&"reagent_herb",
	&"reagent_fungus",
	&"reagent_vial",
	&"reagent_crystal",
	&"reagent_orb",
	&"reagent_candle",
	&"reagent_thread",
	&"reagent_metal",
	&"reagent_scale",
	&"reagent_ember",
	&"recipe_page",
	&"recipe_book",
]

const CLOTH: StringName = &"cloth"
const SACKING: Color = Color(0.72, 0.64, 0.52)
const LEAF: Color = Color(0.45, 0.62, 0.32)
const CAP: Color = Color(0.85, 0.78, 0.66)
const GLASS: Color = Color(0.8, 0.88, 1.0)
const CRYSTAL: Color = Color(1.05, 1.05, 1.1)
const PEARL: Color = Color(1.0, 0.96, 0.9)
const TALLOW: Color = Color(1.05, 1.0, 0.86)
const THREAD: Color = Color(0.9, 0.82, 0.62)
const METAL: Color = Color(0.7, 0.7, 0.76)
const SCALE: Color = Color(0.85, 0.5, 0.32)
const COAL: Color = Color(0.32, 0.12, 0.08)
const PAGE: Color = Color(1.0, 0.95, 0.82)
const BINDING: Color = Color(0.45, 0.28, 0.18)


static func builds(kind: StringName) -> bool:
	return KINDS.has(kind)


static func build(kind: StringName, m: ModelMeshes.Builder) -> void:
	match kind:
		&"reagent_dust":
			_pouch(m)
		&"reagent_herb":
			_sprig(m)
		&"reagent_fungus":
			_mushrooms(m)
		&"reagent_vial":
			_vial(m)
		&"reagent_crystal":
			_shards(m)
		&"reagent_orb":
			m.lathe(
				PropModels.WAX, RemainsModels.ovoid(0.06, 0.03, 8), _at(0.0, 0.0, 0.0), 10, PEARL
			)
		_:
			_build_rest(kind, m)


static func _build_rest(kind: StringName, m: ModelMeshes.Builder) -> void:
	match kind:
		&"reagent_candle":
			m.lathe(PropModels.WAX, _cylinder(0.022, 0.06), Transform3D.IDENTITY, 10, TALLOW)
			m.box(PropModels.IRON, Vector3(0.004, 0.012, 0.004), _at(0.0, 0.066, 0.0), COAL)
		&"reagent_thread":
			m.lathe(
				CLOTH,
				_cylinder(0.03, 0.035),
				_at(0.0, 0.0, 0.0, Vector3(PI * 0.5, 0.0, 0.0)),
				10,
				THREAD
			)
		&"reagent_metal":
			m.box(PropModels.IRON, Vector3(0.09, 0.022, 0.035), _at(0.0, 0.011, 0.0), METAL)
			for spot in [
				Vector3(0.06, 0.003, 0.03), Vector3(-0.05, 0.003, 0.04), Vector3(0.02, 0.003, -0.04)
			]:
				m.box(
					PropModels.IRON, Vector3(0.01, 0.006, 0.006), _at(spot.x, spot.y, spot.z), METAL
				)
		&"reagent_scale":
			m.lathe(PropModels.IRON, _dome(0.045, 0.014), Transform3D.IDENTITY, 10, SCALE)
		&"reagent_ember":
			m.lathe(
				PropModels.STONE, RemainsModels.ovoid(0.07, 0.03, 6), _at(0.0, 0.0, 0.0), 7, COAL
			)
		&"recipe_page":
			m.box(
				CLOTH,
				Vector3(0.12, 0.003, 0.16),
				_at(0.0, 0.0015, 0.0, Vector3(0.0, 0.3, 0.0)),
				PAGE
			)
		&"recipe_book":
			m.box(
				CLOTH,
				Vector3(0.15, 0.04, 0.2),
				_at(0.0, 0.02, 0.0, Vector3(0.0, -0.2, 0.0)),
				BINDING
			)
			m.box(
				CLOTH,
				Vector3(0.14, 0.032, 0.012),
				_at(0.006, 0.02, 0.0, Vector3(0.0, -0.2, 0.0)) * _at(0.0, 0.0, 0.095),
				PAGE
			)


## A small cloth pouch, tied at its neck.
static func _pouch(m: ModelMeshes.Builder) -> void:
	m.lathe(CLOTH, RemainsModels.ovoid(0.08, 0.04, 8), _at(0.0, 0.0, 0.0), 10, SACKING)
	m.lathe(CLOTH, _cylinder(0.012, 0.025), _at(0.0, 0.075, 0.0), 8, SACKING.darkened(0.2))


## A sprig of something picked: a stem and leaves laid flat.
static func _sprig(m: ModelMeshes.Builder) -> void:
	m.box(CLOTH, Vector3(0.006, 0.006, 0.14), _at(0.0, 0.003, 0.0), LEAF.darkened(0.3))
	for leaf in [
		Vector3(0.018, 0.004, -0.04), Vector3(-0.018, 0.004, 0.0), Vector3(0.018, 0.004, 0.04)
	]:
		m.box(
			CLOTH,
			Vector3(0.03, 0.004, 0.018),
			_at(leaf.x, leaf.y, leaf.z, Vector3(0.0, 0.4, 0.0)),
			LEAF
		)


## Two mushrooms, one taller.
static func _mushrooms(m: ModelMeshes.Builder) -> void:
	m.lathe(PropModels.WAX, _cylinder(0.008, 0.05), _at(0.015, 0.0, 0.0), 8, CAP.lightened(0.2))
	m.lathe(PropModels.WAX, _dome(0.03, 0.018), _at(0.015, 0.05, 0.0), 10, CAP)
	m.lathe(PropModels.WAX, _cylinder(0.006, 0.03), _at(-0.025, 0.0, 0.02), 8, CAP.lightened(0.2))
	m.lathe(PropModels.WAX, _dome(0.02, 0.012), _at(-0.025, 0.03, 0.02), 10, CAP.darkened(0.15))


## A stoppered vial, standing.
static func _vial(m: ModelMeshes.Builder) -> void:
	var glass: PackedVector2Array = PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(0.02, 0.0),
			Vector2(0.02, 0.07),
			Vector2(0.012, 0.08),
			Vector2(0.0, 0.08)
		]
	)
	m.lathe(PropModels.WAX, glass, Transform3D.IDENTITY, 10, GLASS)
	m.lathe(PropModels.WOOD, _cylinder(0.01, 0.015), _at(0.0, 0.078, 0.0), 8, Color.WHITE)


## A few shards of crystal, leaning together.
static func _shards(m: ModelMeshes.Builder) -> void:
	m.box(
		PropModels.STONE,
		Vector3(0.02, 0.07, 0.02),
		_at(0.0, 0.03, 0.0, Vector3(0.2, 0.3, 0.1)),
		CRYSTAL
	)
	m.box(
		PropModels.STONE,
		Vector3(0.015, 0.05, 0.015),
		_at(0.02, 0.02, 0.01, Vector3(-0.3, 0.0, 0.4)),
		CRYSTAL
	)
	m.box(
		PropModels.STONE,
		Vector3(0.012, 0.04, 0.012),
		_at(-0.018, 0.016, -0.01, Vector3(0.3, 0.0, -0.4)),
		CRYSTAL
	)


static func _cylinder(radius: float, height: float) -> PackedVector2Array:
	return PackedVector2Array(
		[Vector2(0.0, 0.0), Vector2(radius, 0.0), Vector2(radius, height), Vector2(0.0, height)]
	)


static func _dome(radius: float, height: float) -> PackedVector2Array:
	var profile: PackedVector2Array = PackedVector2Array()
	for step in 5:
		var angle: float = PI * 0.5 * float(step) / 5.0
		profile.append(Vector2(cos(angle) * radius, sin(angle) * height))
	profile.append(Vector2(0.0, height))
	return profile


static func _at(x: float, y: float, z: float, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return ModelMeshes.at(Vector3(x, y, z), euler)
