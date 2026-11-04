class_name WorldMaterials
extends RefCounted
## The materials the 3D picture of a floor is drawn with, made once and shared.
##
## Every one of them reads the vision mask, so nothing drawn in the 3D view can show what
## the player cannot see; see `vision.gdshaderinc`. There is deliberately no other way to
## make a material for it here.

const SURFACE_SHADER: String = "res://assets/shaders/world/surface.gdshader"

## The surfaces a biome's stone tint colours: the floor, the walls and the rock of a pit.
## Wood is wood in any biome.
const STONE: Array[StringName] = [&"wall", &"wall_top", &"flagstone", &"rock"]
const PROP_SHADER: String = "res://assets/shaders/world/prop.gdshader"
const VEIL_SHADER: String = "res://assets/shaders/world/prop_veil.gdshader"
const SURFACE_BODY: String = "res://assets/shaders/world/surface_body.gdshaderinc"
const CARD_SHADER: String = "res://assets/shaders/world/card.gdshader"
const SMOOTH_CARD_SHADER: String = "res://assets/shaders/world/card_smooth.gdshader"
const BLOB_SHADER: String = "res://assets/shaders/world/blob_shadow.gdshader"
const FLAME_SHADER: String = "res://assets/shaders/world/flame.gdshader"
const STAIN_SHADER: String = "res://assets/shaders/world/stain.gdshader"
const CHARACTER_SHADER: String = "res://assets/shaders/world/character.gdshader"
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
	&"carved": {"normal_depth": 1.0, "specular": 0.3},
	&"clay": {"normal_depth": 0.8, "specular": 0.25},
	&"wax": {"normal_depth": 0.6, "specular": 0.45},
	&"cloth": {"normal_depth": 0.7, "specular": 0.05},
}

static var _surfaces: Dictionary = {}
static var _props: Dictionary = {}
static var _cards: Dictionary = {}
static var _characters: Dictionary = {}
static var _stone_tint: Color = Color.WHITE
static var _blob: ShaderMaterial = null
static var _flame: ShaderMaterial = null
static var _stain: ShaderMaterial = null
static var _flat_normal: Texture2D = null


## The material for surfaces of [param kind], one of the kinds [MaterialPainter] paints.
static func surface(kind: StringName) -> ShaderMaterial:
	if _surfaces.has(kind):
		return _surfaces[kind]
	var material: ShaderMaterial = _finished(kind, SURFACE_SHADER)
	material.set_shader_parameter("cut_away", FINISH.get(kind, {}).get("cut_away", true))
	material.set_shader_parameter("tint", _stone_tint if STONE.has(kind) else Color.WHITE)
	_surfaces[kind] = material
	return material


## Tints the stone of the floors and walls [param colour], so a biome reads as somewhere
## else: set by each floor for its own biome, and back to white when it is left.
static func tint_stone(colour: Color) -> void:
	_stone_tint = colour
	for kind: StringName in STONE:
		if _surfaces.has(kind):
			(_surfaces[kind] as ShaderMaterial).set_shader_parameter("tint", colour)


## The colour the stone is tinted now.
static func stone_tint() -> Color:
	return _stone_tint


## The [param kind] surface for furniture, tinted [param tint]: blacked out wherever the
## player cannot see like every surface, never cut away, and lit with the light wrapped a
## little round it, as the painted cards were; see `prop.gdshader`. A wall is opened up where
## it hides floor in sight; a crate in front of a room is just in front of it, as a creature
## would be.
##
## Glowing [param glow] at [param energy] for coals in a burning brazier, multiplied by what
## the player sees like everything else.
static func prop(
	kind: StringName, tint: Color = Color.WHITE, glow: Color = Color.BLACK, energy: float = 0.0
) -> ShaderMaterial:
	var key: String = "%s/%s/%s/%.2f" % [kind, tint.to_html(), glow.to_html(), energy]
	if _props.has(key):
		return _props[key]
	var material: ShaderMaterial = _finished(kind, PROP_SHADER)
	material.set_shader_parameter("cut_away", false)
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("glow", glow)
	material.set_shader_parameter("glow_energy", energy)
	_props[key] = material
	return material


## The [param kind] surface for something hanging in the air that can be seen through, tinted
## [param tint] and hiding [param opacity] of what is behind it: a cloud of foul air. Lit and
## blacked out as furniture is.
static func see_through(kind: StringName, tint: Color, opacity: float) -> ShaderMaterial:
	var key: String = "veil/%s/%s/%.2f" % [kind, tint.to_html(), opacity]
	if _props.has(key):
		return _props[key]
	var material: ShaderMaterial = _finished(kind, VEIL_SHADER)
	material.set_shader_parameter("cut_away", false)
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("opacity", opacity)
	_props[key] = material
	return material


## A material of [param shader] finished as [param kind]: its textures and how it shines.
static func _finished(kind: StringName, shader: String) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(shader) as Shader
	material.set_shader_parameter("albedo_map", _texture(kind, "albedo"))
	material.set_shader_parameter("normal_map", _texture(kind, "normal"))
	material.set_shader_parameter("roughness_map", _texture(kind, "rough"))
	material.set_shader_parameter("metres_per_repeat", MaterialPainter.METRES.get(kind, 4.0))
	var finish: Dictionary = FINISH.get(kind, {})
	material.set_shader_parameter("normal_depth", finish.get("normal_depth", 1.0))
	material.set_shader_parameter("specular_level", finish.get("specular", 0.4))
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


## The material [param id]'s model is drawn with: its own painted colour, relief and
## roughness, lit as the furniture is and kept dark as the cards were; see
## `character.gdshader`. One per character, shared by every one of them on the floor; where
## each stands and how it is tinted are its own, set on each model.
static func character(id: StringName) -> ShaderMaterial:
	if _characters.has(id):
		return _characters[id]
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = load(CHARACTER_SHADER) as Shader
	material.set_shader_parameter("albedo_map", _model_texture(id, "albedo"))
	var normal: Texture2D = _model_texture(id, "normal")
	material.set_shader_parameter("normal_map", normal)
	material.set_shader_parameter("has_normal_map", normal != null)
	var packed: Texture2D = _model_texture(id, "metal_rough")
	material.set_shader_parameter("metal_rough_map", packed)
	material.set_shader_parameter("has_metal_rough_map", packed != null)
	# Which of the body is cloth, leather, metal and skin, for a look to colour (decision 0072).
	var mask: Texture2D = _model_texture(id, "look_mask")
	material.set_shader_parameter("look_mask_map", mask)
	material.set_shader_parameter("has_look_mask", mask != null)
	_characters[id] = material
	return material


static func _model_texture(id: StringName, map: String) -> Texture2D:
	var path: String = CharacterModels.texture_path(id, map)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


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
