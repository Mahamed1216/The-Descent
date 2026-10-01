class_name CardView
extends Node3D
## One thing of the 2D world, stood up in the 3D picture as painted cards.
##
## A creature, a brazier, a crate or a dropped sword is still drawn by its own 2D nodes,
## exactly as before. The 3D picture reads what those nodes draw, every frame, and holds
## each picture up as a card where the thing stands: a sprite's frame, a sheet's current
## pose, or whatever a canvas drew through [FixtureArt] and [ItemArt]. So a flame shows only
## while its fire burns and a skeleton plays the pose its state says, with nothing taught
## twice.
##
## Things standing up lean back with the camera, so their art is seen as it was painted;
## things lying on the floor, like loot, gold and pressure plates, lie flat on it.
##
## A thing that hides itself through [Concealable] takes its cards with it: they are drawn
## only while its 2D nodes are visible. Dressing that never hides itself is masked at the
## spot it stands on, and anything lying flat is masked like the floor it lies on.

## How the mask applies to this thing's cards; see `card.gdshader`.
enum Masking { NONE, AT_ANCHOR, PER_FRAGMENT }

## How far towards the camera each layer of a standing thing is drawn, in metres, so one
## thing's pictures stack in the order they were painted.
const LAYER_STEP: float = 0.02

## How far above the floor lying pictures are drawn, and how far above each other.
const FLOOR_LIFT: float = 0.006
const LIFT_STEP: float = 0.004

## How much bigger drawn fire is than the painted flame it stands in for.
const FLAME_GROWTH: Vector2 = Vector2(1.9, 1.45)

## The texture filters that draw a picture smoothly rather than pixel by pixel. A card
## drawn from a 2D node filtered by one of these is sampled smoothly too.
const SMOOTH_FILTERS: Array[CanvasItem.TextureFilter] = [
	CanvasItem.TEXTURE_FILTER_LINEAR,
	CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,
	CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
]

static var _quad: QuadMesh = null

## What each texture a card has shown turned out to be: its colour and normal textures,
## their size, and where in them it starts. Worked out once per texture, not per frame.
static var _resolved: Dictionary = {}

## Where the fixture atlas keeps its fire.
static var _fire: Array[Rect2] = []

## How high the ground is under a point of the plane, in metres, so a thing standing on
## the stairs stands on its step. Level ground when nothing says otherwise.
var ground: Callable = func(_point: Vector2) -> float: return 0.0

var _actor: Node2D = null
var _lying: bool = false
var _masking: Masking = Masking.AT_ANCHOR
var _pitch: float = 0.0
var _quads: Array[MeshInstance3D] = []
var _blob: MeshInstance3D = null
var _canvases: Array[CanvasItem] = []

## The values each card was last given, so a card that has not changed is not told again.
var _given: Array[Array] = []
var _parked: bool = false


## Stands [param actor] up as cards, leaning back [param pitch] radians with the camera,
## or flat on the floor when [param lying].
func watch(actor: Node2D, pitch: float, lying: bool) -> void:
	_actor = actor
	_pitch = pitch
	_lying = lying
	name = "Card%d" % actor.get_instance_id()
	if lying:
		_masking = Masking.PER_FRAGMENT
	elif _conceals_itself(actor):
		_masking = Masking.NONE
	else:
		_masking = Masking.AT_ANCHOR
	collect()


## The thing these cards stand for.
func get_actor() -> Node2D:
	return _actor


## Finds everything under the thing that draws, in the order it is drawn, and has each of
## them draw again so the pictures they draw are noted.
func collect() -> void:
	_canvases.clear()
	if _actor == null or not is_instance_valid(_actor):
		return
	var found: Array[CanvasItem] = []
	_gather(_actor, found)
	var order: Dictionary = {}
	for index in found.size():
		order[found[index]] = index
	found.sort_custom(
		func(a: CanvasItem, b: CanvasItem) -> bool:
			var za: int = _depth_of(a)
			var zb: int = _depth_of(b)
			if za != zb:
				return za < zb
			return int(order[a]) < int(order[b])
	)
	_canvases = found
	for canvas in _canvases:
		CardRecord.watch(canvas)
		canvas.queue_redraw()


## Where the thing stands on the plane, in pixels, or nowhere once it is gone.
func get_anchor() -> Vector2:
	if _actor == null or not is_instance_valid(_actor) or not _actor.is_inside_tree():
		return Vector2(INF, INF)
	return _actor.global_position


## Stops drawing the cards while the thing is too far off screen to be seen, and stops
## the work of keeping them up to date with it.
func park() -> void:
	if _parked:
		return
	_parked = true
	visible = false


## Shows what the thing is drawing now.
func sync() -> void:
	_parked = false
	if _actor == null or not is_instance_valid(_actor) or not _actor.is_inside_tree():
		visible = false
		return
	visible = _actor.is_visible_in_tree()
	if not visible:
		return
	var at: Vector2 = _actor.global_position
	var feet: Vector3 = WorldSpace.to_view(at, float(ground.call(at)))
	global_position = feet
	rotation = Vector3(0.0 if _lying else -_pitch, 0.0, 0.0)

	var used: int = 0
	var shadow_width: float = 0.0
	var to_actor: Transform2D = _actor.global_transform.affine_inverse()
	for canvas in _canvases:
		if not is_instance_valid(canvas) or not canvas.is_visible_in_tree():
			continue
		if canvas is ContactShadow:
			shadow_width = (canvas as ContactShadow).width
			continue
		var place: Transform2D = to_actor * canvas.get_global_transform()
		var tint: Color = _tint_of(canvas)
		var smooth: bool = is_smooth(canvas)
		for layer: CardRecord.Layer in _layers_of(canvas):
			_show(used, layer, place, tint, feet, smooth or layer.smooth)
			used += 1
	for index in range(used, _quads.size()):
		_quads[index].visible = false
	_show_shadow(shadow_width)


## The pictures [param canvas] is drawing, whatever kind of node it is.
func _layers_of(canvas: CanvasItem) -> Array:
	var sprite: Sprite2D = canvas as Sprite2D
	if sprite != null:
		return _sprite_layers(sprite)
	var sheet: AnimatedSprite2D = canvas as AnimatedSprite2D
	if sheet != null:
		return _sheet_layers(sheet)
	return CardRecord.layers_of(canvas)


static func _sprite_layers(sprite: Sprite2D) -> Array:
	if sprite.texture == null:
		return []
	var region: Rect2 = (
		sprite.region_rect
		if sprite.region_enabled
		else Rect2(Vector2.ZERO, sprite.texture.get_size())
	)
	var place: Rect2 = Rect2(sprite.offset, region.size)
	if sprite.centered:
		place.position -= region.size * 0.5
	if sprite.flip_h:
		place = Rect2(Vector2(place.end.x, place.position.y), Vector2(-place.size.x, place.size.y))
	return [CardRecord.Layer.new(sprite.texture, place, region)]


static func _sheet_layers(sheet: AnimatedSprite2D) -> Array:
	if sheet.sprite_frames == null or not sheet.sprite_frames.has_animation(sheet.animation):
		return []
	var frame: Texture2D = sheet.sprite_frames.get_frame_texture(sheet.animation, sheet.frame)
	if frame == null:
		return []
	var size: Vector2 = frame.get_size()
	var place: Rect2 = Rect2(sheet.offset, size)
	if sheet.centered:
		place.position -= size * 0.5
	if sheet.flip_h:
		place = Rect2(Vector2(place.end.x, place.position.y), Vector2(-place.size.x, place.size.y))
	return [CardRecord.Layer.new(frame, place, Rect2(Vector2.ZERO, size))]


## Holds [param layer] up as the card at [param index], placed by [param place] from the
## canvas's pixels into the thing's, and sampled smoothly when [param smooth].
func _show(
	index: int,
	layer: CardRecord.Layer,
	place: Transform2D,
	tint: Color,
	feet: Vector3,
	smooth: bool = false
) -> void:
	var source: Array = resolve(layer.texture)
	if source.is_empty():
		return
	var quad: MeshInstance3D = _quad_at(index)
	quad.visible = true

	var from: Vector2 = place * layer.rect.position
	var to: Vector2 = place * layer.rect.end
	var mirrored: bool = to.x < from.x
	var low: Vector2 = Vector2(minf(from.x, to.x), minf(from.y, to.y))
	var high: Vector2 = Vector2(maxf(from.x, to.x), maxf(from.y, to.y))
	var fire: bool = is_fire(layer)
	if fire:
		# Drawn fire licks higher and wider than the painted egg it replaces, from the
		# same root.
		var grown: Vector2 = (high - low) * FLAME_GROWTH
		var middle: float = (low.x + high.x) * 0.5
		low = Vector2(middle - grown.x * 0.5, high.y - grown.y)
		high = Vector2(middle + grown.x * 0.5, high.y)
	var size: Vector2 = (high - low) / WorldSpace.PIXELS_PER_METRE
	var centre: Vector2 = (low + high) * 0.5 / WorldSpace.PIXELS_PER_METRE

	var atlas: Vector2 = source[2]
	var start: Vector2 = source[3] + layer.region.position
	var region: Vector4 = Vector4(
		start.x / atlas.x,
		start.y / atlas.y,
		layer.region.size.x / atlas.x,
		layer.region.size.y / atlas.y
	)
	var anchor: Vector4 = Vector4(feet.x, feet.y, feet.z, LAYER_STEP * float(index))
	var flags: Vector4 = Vector4(
		1.0 if mirrored else 0.0, float(_masking), 0.0 if _lying else 1.0, 1.0 if fire else 0.0
	)
	var shade: Color = layer.tint * tint
	var wanted: Array = [source[0], centre, size, region, anchor, flags, shade, smooth]
	if _given[index] == wanted:
		return
	_given[index] = wanted

	if _lying:
		quad.position = Vector3(centre.x, FLOOR_LIFT + LIFT_STEP * index, centre.y)
		quad.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	else:
		quad.position = Vector3(centre.x, -centre.y, 0.0)
		quad.rotation = Vector3.ZERO
	quad.scale = Vector3(maxf(size.x, 0.001), maxf(size.y, 0.001), 1.0)
	quad.set_instance_shader_parameter(&"anchor", anchor)
	quad.set_instance_shader_parameter(&"flags", flags)
	if fire:
		quad.material_override = WorldMaterials.flame()
		quad.set_instance_shader_parameter(&"phase", float(get_instance_id() % 997) * 0.37)
		return
	quad.material_override = WorldMaterials.card(source[0], source[1], smooth)
	quad.set_instance_shader_parameter(&"region", region)
	quad.set_instance_shader_parameter(&"tint", shade)


## The picture behind [param texture], as its colour texture, its normal texture or null,
## their size, and where in them the texture starts. Empty for a texture there is
## nothing to read.
static func resolve(texture: Texture2D) -> Array:
	if texture == null:
		return []
	var known: Variant = _resolved.get(texture)
	if known != null:
		return known
	var base: Texture2D = texture
	var start: Vector2 = Vector2.ZERO
	var atlas: AtlasTexture = texture as AtlasTexture
	if atlas != null:
		base = atlas.atlas
		start = atlas.region.position
	var found: Array = []
	var albedo: Texture2D = null if base == null else LitTexture.diffuse_of(base)
	if albedo != null:
		var lit: CanvasTexture = base as CanvasTexture
		found = [albedo, null if lit == null else lit.normal_texture, albedo.get_size(), start]
	_resolved[texture] = found
	return found


## A painted picture held up on its own rather than read from a 2D node, for scenery the
## 3D view makes for itself: [param region] of [param texture], its bottom centre at
## [param feet] in metres, standing and leaning back [param pitch] radians, or lying flat
## northwards when [param lying]. Masked as [param masking] says; drawn as fire when
## [param fire].
static func picture(
	parent: Node3D,
	texture: Texture2D,
	region: Rect2,
	feet: Vector3,
	pitch: float,
	lying: bool,
	masking: Masking,
	fire: bool = false
) -> MeshInstance3D:
	var source: Array = resolve(texture)
	var quad: MeshInstance3D = MeshInstance3D.new()
	quad.mesh = _mesh()
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var size: Vector2 = region.size / WorldSpace.PIXELS_PER_METRE
	if lying:
		quad.position = feet + Vector3(0.0, FLOOR_LIFT, -size.y * 0.5)
		quad.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	else:
		var up: Vector3 = Vector3(0.0, cos(pitch), -sin(pitch))
		quad.position = feet + up * size.y * 0.5
		quad.rotation = Vector3(-pitch, 0.0, 0.0)
	quad.scale = Vector3(size.x, size.y, 1.0)
	parent.add_child(quad)
	var anchor: Vector4 = Vector4(feet.x, feet.y, feet.z, 0.0)
	var flags: Vector4 = Vector4(0.0, float(masking), 0.0 if lying else 1.0, 1.0 if fire else 0.0)
	quad.set_instance_shader_parameter(&"anchor", anchor)
	quad.set_instance_shader_parameter(&"flags", flags)
	if fire:
		quad.material_override = WorldMaterials.flame()
		quad.set_instance_shader_parameter(&"phase", feet.x * 3.1 + feet.z)
		return quad
	if source.is_empty():
		return quad
	var atlas: Vector2 = source[2]
	var start: Vector2 = source[3] + region.position
	quad.material_override = WorldMaterials.card(source[0], source[1])
	quad.set_instance_shader_parameter(
		&"region",
		Vector4(
			start.x / atlas.x, start.y / atlas.y, region.size.x / atlas.x, region.size.y / atlas.y
		)
	)
	quad.set_instance_shader_parameter(&"tint", Color.WHITE)
	return quad


## Whether [param canvas] draws smoothly rather than pixel by pixel: its own texture filter,
## or the nearest one above it that sets one. Nothing setting one is the project's
## default, which is pixel by pixel.
static func is_smooth(canvas: CanvasItem) -> bool:
	var item: CanvasItem = canvas
	while item != null:
		if item.texture_filter != CanvasItem.TEXTURE_FILTER_PARENT_NODE:
			return SMOOTH_FILTERS.has(item.texture_filter)
		item = item.get_parent() as CanvasItem
	return false


## Whether [param layer] is fire, which burns by its own light rather than being lit.
static func is_fire(layer: CardRecord.Layer) -> bool:
	if layer.texture != FixtureArt.texture():
		return false
	if _fire.is_empty():
		for kind: StringName in [&"brazier_flame", &"sconce_flame"]:
			_fire.append(Rect2(FixturePainter.region_of(kind)))
	return _fire.has(layer.region)


func _show_shadow(width: float) -> void:
	if width <= 0.0:
		if _blob != null:
			_blob.visible = false
		return
	if _blob == null:
		_blob = MeshInstance3D.new()
		_blob.name = "Shadow"
		_blob.mesh = _mesh()
		_blob.material_override = WorldMaterials.blob()
		_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_blob)
	_blob.visible = true
	var across: float = width / WorldSpace.PIXELS_PER_METRE
	# The shadow lies on the floor, whichever way the cards lean.
	_blob.global_rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_blob.global_position = global_position + Vector3(0.0, FLOOR_LIFT * 0.5, 0.0)
	_blob.scale = Vector3(across, across * 0.6, 1.0)


func _quad_at(index: int) -> MeshInstance3D:
	while _quads.size() <= index:
		var quad: MeshInstance3D = MeshInstance3D.new()
		quad.name = "Layer%d" % _quads.size()
		quad.mesh = _mesh()
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(quad)
		_quads.append(quad)
		_given.append([])
	return _quads[index]


## The colour everything above [param canvas] up to the thing tints it by, and its own.
func _tint_of(canvas: CanvasItem) -> Color:
	var tint: Color = canvas.self_modulate
	var node: Node = canvas
	while node != null:
		var item: CanvasItem = node as CanvasItem
		if item != null:
			tint *= item.modulate
		if node == _actor:
			break
		node = node.get_parent()
	return tint


## Everything under [param node] that could draw, in tree order.
static func _gather(node: Node, found: Array[CanvasItem]) -> void:
	var item: CanvasItem = node as CanvasItem
	if item != null:
		found.append(item)
	for child in node.get_children():
		if child is CanvasLayer:
			continue
		_gather(child, found)


## How far up or down [param canvas] is drawn relative to the thing, from the z indices
## on the way up to it.
func _depth_of(canvas: CanvasItem) -> int:
	var depth: int = 0
	var node: Node = canvas
	while node != null and node != _actor:
		var item: CanvasItem = node as CanvasItem
		if item != null:
			depth += item.z_index
			if not item.z_as_relative:
				break
		node = node.get_parent()
	return depth


## Whether [param actor] hides itself when the player cannot see it.
static func _conceals_itself(actor: Node) -> bool:
	for child in actor.get_children():
		if child is Concealable:
			return true
	return false


static func _mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad
