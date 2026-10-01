class_name WorldMaterials
extends RefCounted
## The materials the 3D picture of a floor is drawn with, made once and shared.
##
## Every one of them reads the vision mask, so nothing drawn in the 3D view can show what
## the player cannot see; see `vision.gdshaderinc`. There is deliberately no other way to
## make a material for it here.

const SURFACE_SHADER: String = "res://assets/shaders/world/surface.gdshader"
const CARD_SHADER: String = "res://assets/shaders/world/card.gdshader"
const SMOOTH_CARD_SHADER: String = "res://assets/shaders/world/card_smooth.gdshader"
const BLOB_SHADER: String = "res://assets/shaders/world/blob_shadow.gdshader"
const FLAME_SHADER: String = "res://assets/shaders/world/flame.gdshader"
const STAIN_SHADER: String = "res://assets/shaders/world/stain.gdshader"
const TEXTURE_DIR: String = "res://assets/materials"

## How each surface is finished beyond its textures: a tint, how strongly its relief is
## drawn, how much it shines, and whether it is metal.
const FINISH: Dictionary = {
	&"flagstone": {"normal_depth": 1.6, "specular": 0.5, "cut_away": false},
	&"wall": {"normal_depth": 1.4, "specular": 0.35},
	&"wall_top": {"normal_depth": 1.2, "specular": 0.25},
	&"planks": {"normal_depth": 1.0, "specular": 0.3},
	&"iron": {"normal_depth": 0.8, "specular": 0.7},
	&"rock": {"normal_depth": 1.5, "specular": 0.15, "cut_away": false},
}

static var _surfaces: Dictionary = {}
static var _cards: Dictionary = {}
static var _blob: ShaderMaterial = null
static var _flame: ShaderMaterial = null
static var _stain: ShaderMaterial = null
static var _flat_normal: Texture2D = null


## The material for surfaces of [param kind], one of the kinds [MaterialPainter] paints.
static func surface(kind: StringName) -> ShaderMaterial:
	if _surfaces.has(kind):
		return _surfaces[kind]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(SURFACE_SHADER) as Shader
	material.set_shader_parameter("albedo_map", _texture(kind, "albedo"))
	material.set_shader_parameter("normal_map", _texture(kind, "normal"))
	material.set_shader_parameter("roughness_map", _texture(kind, "rough"))
	material.set_shader_parameter("metres_per_repeat", MaterialPainter.METRES.get(kind, 4.0))
	var finish: Dictionary = FINISH.get(kind, {})
	material.set_shader_parameter("normal_depth", finish.get("normal_depth", 1.0))
	material.set_shader_parameter("specular_level", finish.get("specular", 0.4))
	material.set_shader_parameter("cut_away", finish.get("cut_away", true))
	_surfaces[kind] = material
	return material


## A glowing version of the [param kind] surface, burning [param colour] at
## [param energy], for a veil or embers. Made fresh each time: the glow is its own.
static func glowing(kind: StringName, colour: Color, energy: float) -> ShaderMaterial:
	var material: ShaderMaterial = surface(kind).duplicate() as ShaderMaterial
	material.set_shader_parameter("glow", colour)
	material.set_shader_parameter("glow_energy", energy)
	return material


## The material cards cut from [param albedo] are drawn with, lit through
## [param normal], or through a flat normal when the art has none. Pixel art is sampled
## pixel by pixel; a detailed sheet, drawn [param smooth], is sampled smoothly through
## its mipmaps.
static func card(albedo: Texture2D, normal: Texture2D, smooth: bool = false) -> ShaderMaterial:
	var key: String = (
		"%d/%d/%s"
		% [
			albedo.get_rid().get_id(),
			0 if normal == null else normal.get_rid().get_id(),
			"smooth" if smooth else "pixel"
		]
	)
	if _cards.has(key):
		return _cards[key]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(SMOOTH_CARD_SHADER if smooth else CARD_SHADER) as Shader
	material.set_shader_parameter("albedo_map", albedo)
	material.set_shader_parameter("normal_map", normal if normal != null else _flat())
	_cards[key] = material
	return material


## The soft dark patch under a body's feet.
static func blob() -> ShaderMaterial:
	if _blob == null:
		_blob = ShaderMaterial.new()
		_blob.shader = load(BLOB_SHADER) as Shader
	return _blob


## Fire, wherever the 2D world paints a flame.
static func flame() -> ShaderMaterial:
	if _flame == null:
		_flame = ShaderMaterial.new()
		_flame.shader = load(FLAME_SHADER) as Shader
	return _flame


## The stains laid over the floor: blood, grime and slime from the stain atlas.
static func stain() -> ShaderMaterial:
	if _stain == null:
		_stain = ShaderMaterial.new()
		_stain.shader = load(STAIN_SHADER) as Shader
		_stain.set_shader_parameter("stain_map", load(DecalPainter.ATLAS) as Texture2D)
		_stain.set_shader_parameter("cell", 1.0 / float(DecalPainter.COLUMNS))
	return _stain


static func _texture(kind: StringName, part: String) -> Texture2D:
	return load("%s/%s_%s.png" % [TEXTURE_DIR, kind, part]) as Texture2D


## A normal map that faces straight out everywhere, for art painted without one.
static func _flat() -> Texture2D:
	if _flat_normal == null:
		var level: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		level.fill(Color(0.5, 0.5, 1.0))
		_flat_normal = ImageTexture.create_from_image(level)
	return _flat_normal
