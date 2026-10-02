class_name DressingView
extends Node3D
## A floor's [FloorDressing] in the 3D picture: every stain drawn in one batch, and the
## remains lying on the stone as models ([RemainsModels]), or as painted cards for any kind
## without one.
##
## Stains read the vision mask fragment by fragment, and so do the remains, so neither
## shows anything in a room the player cannot see.

## How far above the floor stains lie, in metres, and how much higher each one lies than
## the one before, so overlapping stains do not flicker.
const LIFT: float = 0.004
const LIFT_STEP: float = 0.00002

## How far above the floor the remains lie, over any stain.
const REMAINS_LIFT: float = 0.012

var _stains: MultiMeshInstance3D = null
var _remains: Array[MeshInstance3D] = []


## Lays [param dressing] in the 3D picture.
func build(dressing: FloorDressing) -> void:
	name = "Dressing"
	_build_stains(dressing.stains)
	_build_remains(dressing.remains)


## How many stains are laid, for tests.
func stain_count() -> int:
	return 0 if _stains == null else _stains.multimesh.instance_count


## How many remains are laid, for tests.
func remains_count() -> int:
	return _remains.size()


## The material the stains are drawn with.
func get_stain_material() -> Material:
	return null if _stains == null else _stains.material_override


func _build_stains(stains: Array[FloorDressing.Stain]) -> void:
	if stains.is_empty():
		return
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE
	var batch: MultiMesh = MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = plane
	batch.instance_count = stains.size()
	var columns: int = DecalPainter.COLUMNS
	for index in stains.size():
		var stain: FloorDressing.Stain = stains[index]
		var basis: Basis = Basis(Vector3.UP, stain.angle).scaled(
			Vector3(stain.size, 1.0, stain.size)
		)
		var at: Vector3 = WorldSpace.to_view(stain.position, LIFT + LIFT_STEP * float(index))
		batch.set_instance_transform(index, Transform3D(basis, at))
		batch.set_instance_color(index, stain.colour)
		var cell: Vector2 = Vector2(stain.cell % columns, stain.cell / columns) / float(columns)
		batch.set_instance_custom_data(index, Color(cell.x, cell.y, stain.wetness, stain.strength))
	_stains = MultiMeshInstance3D.new()
	_stains.name = "Stains"
	_stains.multimesh = batch
	_stains.material_override = WorldMaterials.stain()
	_stains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stains)


func _build_remains(bodies: Array[FloorDressing.Remains]) -> void:
	if bodies.is_empty():
		return
	var art: Array = CardView.resolve(LitTexture.load_from(PropPainter.ATLAS))
	if art.is_empty():
		return
	var material: ShaderMaterial = WorldMaterials.card(art[0], art[1])
	var atlas: Vector2 = art[2]
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	for body in bodies:
		var region: Rect2i = PropPainter.region_of(body.kind)
		var size: Vector2 = Vector2(region.size) / WorldSpace.PIXELS_PER_METRE
		# Its anchor is its bottom centre, where it meets the floor, laid flat northwards.
		var centre: Vector2 = body.position - Vector2(0.0, float(region.size.y) * 0.5)
		if PropModels.has_model(body.kind):
			_remains.append(_lay_model(body, centre))
			continue
		var lying: MeshInstance3D = MeshInstance3D.new()
		lying.name = "Remains%d" % _remains.size()
		lying.mesh = quad
		lying.material_override = material
		lying.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lying.position = WorldSpace.to_view(centre, REMAINS_LIFT)
		lying.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		lying.scale = Vector3(size.x, size.y, 1.0)
		add_child(lying)
		lying.set_instance_shader_parameter(
			&"region",
			Vector4(
				float(region.position.x) / atlas.x,
				float(region.position.y) / atlas.y,
				float(region.size.x) / atlas.x,
				float(region.size.y) / atlas.y
			)
		)
		lying.set_instance_shader_parameter(&"tint", Color.WHITE)
		lying.set_instance_shader_parameter(
			&"anchor", Vector4(lying.position.x, 0.0, lying.position.z, 0.0)
		)
		# Mirrored or not, masked fragment by fragment, lying flat, and no fire.
		lying.set_instance_shader_parameter(
			&"flags", Vector4(1.0 if body.flip else 0.0, 2.0, 0.0, 0.0)
		)
		_remains.append(lying)


## The model of [param body] lying on the middle of the floor its picture covered,
## [param centre], mirrored as it was and turned a little by where it lies, so the dead of a
## floor do not all lie the same way. Blacked out wherever the player cannot see, like the
## stone, and throwing no shadow.
func _lay_model(body: FloorDressing.Remains, centre: Vector2) -> MeshInstance3D:
	var model: PropModels.PropModel = PropModels.model_of(body.kind)
	var lying: MeshInstance3D = MeshInstance3D.new()
	lying.name = "Remains%d" % _remains.size()
	lying.mesh = model.mesh
	lying.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for surface in model.finishes.size():
		lying.set_surface_override_material(
			surface, WorldMaterials.prop(model.finishes[surface], model.tints[surface])
		)
	var turn: float = fposmod(centre.x * 0.37 + centre.y * 0.61, TAU) * 0.15 - 0.47
	var mirror: Basis = Basis.from_scale(Vector3(-1.0 if body.flip else 1.0, 1.0, 1.0))
	lying.transform = Transform3D(Basis(Vector3.UP, turn) * mirror, WorldSpace.to_view(centre))
	add_child(lying)
	return lying
