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
## A picture of furniture that has a model ([PropModels]) is stood up as that model instead:
## upright where the picture meets the floor, lit and blacked out wherever the player cannot
## see, like the stone. Which model is the picture's painted kind, so a
## crate's model breaks exactly when its picture does. Flames drawn after a model with fire
## in it burn where the model says its fires are.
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

## How far a held thing turns of the way its holder turns to either side: enough that its
## face shows as much as the painting of it side on did.
const HELD_SIDE_TURN: float = 0.62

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

## Which painted kind each prop and fixture picture is, by atlas and region.
static var _painted: Dictionary = {}

## How high the ground is under a point of the plane, in metres, so a thing standing on
## the stairs stands on its step. Level ground when nothing says otherwise.
var ground: Callable = func(_point: Vector2) -> float: return 0.0

## The floor's walls, in pixels on the plane: what hangs on a wall hangs on one of these.
var walls: Array[Rect2] = []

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

## The model standing in for each layer that has one, and which kind it is, or null and
## nothing for a layer drawn as a card.
var _models: Array[MeshInstance3D] = []
var _model_kinds: Array[StringName] = []

## Where the fires of this sync's models burn, in metres in the world, and how wide each
## is drawn, in the order the thing draws its flames; and how many have been lit so far.
var _seats: Array[Array] = []
var _next_seat: int = 0

## This sync's models with coals or glass in them, each with its model and the light that
## burns in it if one does, to glow while their fire burns.
var _glowing: Array[Array] = []

## The layer the thing's body is drawn at this sync, or less than nought for none: what is
## held is in front of the body after it and behind it before it.
var _body_index: int = -1

## How far towards the camera the rest of this canvas's pictures are drawn, in metres, to
## stay in front of a model held among them: the fingers round a torch's handle.
var _push: float = 0.0

## The light this canvas draws, when it is a torch's: a lantern's glass glows while it burns.
var _light: Torch = null

## The wall face this thing hangs on, found once for where it stands: where, which way it
## looks, and the spot it was found for.
var _hung_on: Array = []

## The thing's body drawn as its model, when its sheet has one, and the sheet it stands in
## for this sync; see [CharacterView].
var _character: CharacterView = null
var _sheet: AnimatedSprite2D = null

## The thing's body drawn as a creature built in code, when it is one; see [CreatureView].
var _creature: CreatureView = null

## Whether the light in the extraction gate's arch is drawn this sync: the gate stands open.
var _veiled: bool = false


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
	_seats.clear()
	_next_seat = 0
	_glowing.clear()
	_veiled = false
	_body_index = _body_layer()
	var modelled: bool = _draw_character(feet)
	for canvas in _canvases:
		if not is_instance_valid(canvas) or not canvas.is_visible_in_tree():
			continue
		if canvas is ContactShadow:
			shadow_width = (canvas as ContactShadow).width
			continue
		if modelled and canvas == _sheet:
			continue
		var place: Transform2D = to_actor * canvas.get_global_transform()
		var tint: Color = _tint_of(canvas)
		var smooth: bool = is_smooth(canvas)
		_push = 0.0
		_light = canvas.get_parent() as Torch
		for layer: CardRecord.Layer in _layers_of(canvas):
			if modelled and _held_by_model(layer):
				continue
			_show(used, layer, place, tint, feet, smooth or layer.smooth)
			used += 1
	for index in range(used, _quads.size()):
		_quads[index].visible = false
		_hide_model(index)
	# Coals glow while a flame burns over them, which is while the thing draws one; a
	# lantern's glass while the light it carries burns.
	# The gate's veil while the 2D world draws the light in its arch.
	for glowing in _glowing:
		var light: Torch = glowing[2]
		var burning: bool = _next_seat > 0 or _veiled
		_glow(glowing[0], glowing[1], light.lit if light != null else burning)
	_show_shadow(shadow_width)


## Draws the thing's body as its model when its sheet has one, standing at [param feet], and
## notes the fires of what the model holds for the flames the 2D world draws to burn in.
## Whether it is drawn as a model.
func _draw_character(feet: Vector3) -> bool:
	_sheet = null
	# What names the model: the sheet, for the cast drawn from sheets; for a creature with no
	# sheet, the picture standing in for it (`enemy_visual.gd`).
	var named: CanvasItem = null
	for canvas in _canvases:
		if not is_instance_valid(canvas) or not canvas.is_visible_in_tree():
			continue
		if _sheet == null and canvas is AnimatedSprite2D:
			_sheet = canvas as AnimatedSprite2D
		if (
			named == null
			and CharacterModels.has_model(canvas.get_meta(CharacterArt.CHARACTER, &""))
		):
			named = canvas
	var id: StringName = &"" if named == null else named.get_meta(CharacterArt.CHARACTER, &"")
	if not CharacterModels.has_model(id):
		if _character != null:
			_character.visible = false
		return _draw_creature(feet)
	if _character == null or _character.get_id() != id:
		if _character != null:
			_character.queue_free()
		_character = CharacterView.new()
		add_child(_character)
		if not _character.show_as(id):
			_character.queue_free()
			_character = null
			return false
	_character.update(
		get_process_delta_time(),
		_actor,
		named.get_meta(CharacterArt.POSE, &"idle"),
		feet,
		_tint_of(named),
		_masking == Masking.AT_ANCHOR
	)
	_seats.append_array(_character.fires())
	return true


## Draws the thing's body as a creature built in code when one of its pictures names one
## ([CreatureModels]), standing at [param feet]. Whether it is drawn as one.
##
## The picture names it, and leaves its body undrawn, only while the 3D view is drawing the
## floor; see `enemy_visual.gd`. What else it draws, a health bar, is still drawn as a card.
func _draw_creature(feet: Vector3) -> bool:
	var drawn: CanvasItem = null
	for canvas in _canvases:
		if (
			is_instance_valid(canvas)
			and canvas.is_visible_in_tree()
			and CreatureModels.has_model(canvas.get_meta(CharacterArt.CHARACTER, &""))
		):
			drawn = canvas
			break
	if drawn == null:
		if _creature != null:
			_creature.visible = false
		return false
	var id: StringName = drawn.get_meta(CharacterArt.CHARACTER)
	if _creature == null or _creature.get_id() != id:
		if _creature != null:
			_creature.queue_free()
		_creature = CreatureView.new()
		add_child(_creature)
		_creature.show_as(id)
	_creature.update(
		get_process_delta_time(),
		_actor,
		drawn.get_meta(CharacterArt.POSE, &"idle"),
		feet,
		_tint_of(drawn),
		_masking == Masking.AT_ANCHOR
	)
	return true


## Whether [param layer] is something a model draws for itself: what its hands hold, and the
## fingers the 2D world draws back over a torch's handle, cut from the sheet.
func _held_by_model(layer: CardRecord.Layer) -> bool:
	if HeldModels.KINDS.has(painted_kind(layer)):
		return true
	if _sheet == null:
		return false
	var frame: Texture2D = null
	if _sheet.sprite_frames != null and _sheet.sprite_frames.has_animation(_sheet.animation):
		frame = _sheet.sprite_frames.get_frame_texture(_sheet.animation, _sheet.frame)
	var source: Array = resolve(layer.texture)
	var sheet: Array = resolve(frame)
	return not source.is_empty() and not sheet.is_empty() and source[0] == sheet[0]


## The layer the thing's body will be drawn at this sync, counting the pictures drawn before
## it, or less than nought when it has no body.
func _body_layer() -> int:
	var counted: int = 0
	for canvas in _canvases:
		if not is_instance_valid(canvas) or not canvas.is_visible_in_tree():
			continue
		if canvas is ContactShadow:
			continue
		if canvas is AnimatedSprite2D:
			return counted
		counted += _layers_of(canvas).size()
	return -1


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
	var kind: StringName = painted_kind(layer)
	if PropModels.has_model(kind):
		_show_model(index, kind, layer, place)
		return
	if kind == &"portal_veil" and PropModels.has_model(&"portal"):
		# The light in the gate's arch is the gate model's own veil, burning while drawn.
		_veiled = true
		_hide_model(index)
		_quad_at(index).visible = false
		_given[index] = []
		return
	_hide_model(index)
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
		if _next_seat < _seats.size():
			# A model with fire in it: the flame burns where the model says.
			_seat_fire(index, quad, grown)
			return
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
	var anchor: Vector4 = Vector4(feet.x, feet.y, feet.z, LAYER_STEP * float(index) + _push)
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


## Stands the model of [param kind] at the card [param index], where [param layer]'s
## picture meets the floor: upright whatever the cards lean, mirrored with the picture,
## lit and shadowed by the scene. Notes where its fires burn, for the flames drawn after it.
func _show_model(index: int, kind: StringName, layer: CardRecord.Layer, place: Transform2D) -> void:
	_quad_at(index).visible = false
	_given[index] = []
	var model: PropModels.PropModel = PropModels.model_of(kind)
	var node: MeshInstance3D = _model_at(index)
	if _model_kinds[index] != kind:
		_model_kinds[index] = kind
		node.mesh = model.mesh
		node.remove_meta(&"burning")
		for surface in model.finishes.size():
			var finish: StringName = model.finishes[surface]
			var tinted: Color = model.tints[surface]
			node.set_surface_override_material(
				surface,
				(
					WorldMaterials.see_through(finish, tinted, model.opacity)
					if model.opacity < 1.0
					else WorldMaterials.prop(finish, tinted)
				)
			)
	node.visible = true
	if not model.embers.is_empty():
		_glowing.append([node, model, _light if model.held else null])

	# The picture stands on the middle of its bottom edge, and so does the model; what hangs
	# on a wall hangs on the face nearest where the thing stands, facing the room.
	var from: Vector2 = place * layer.rect.position
	var to: Vector2 = place * layer.rect.end
	var mirror: Basis = Basis.from_scale(Vector3(-1.0 if to.x < from.x else 1.0, 1.0, 1.0))
	var stands: Transform3D
	if model.hung:
		var face: Array = _face_hung_on()
		var turn: Basis = Basis(Vector3.UP, atan2(face[1].x, face[1].y))
		stands = Transform3D(
			turn * mirror, WorldSpace.to_view(face[0], float(ground.call(face[0])))
		)
	elif model.held and _lying:
		# Dropped as loot: lying on its back, face up, on the middle of the floor its picture
		# covers, its foot to the south.
		var dropped: Vector2 = _actor.global_position + (from + to) * 0.5
		var flat: Basis = Basis(Vector3.RIGHT, -PI * 0.5) * mirror
		var bounds: AABB = model.mesh.get_aabb()
		var rest: Vector3 = Vector3(0.0, -bounds.position.z, model.height * 0.5)
		stands = Transform3D(flat, WorldSpace.to_view(dropped, float(ground.call(dropped))) + rest)
	elif model.held:
		stands = _held_at(model, from, to, index)
	elif model.lying:
		# Its picture lies flat over the floor it covers, and the model lies on the middle of it.
		var middle: Vector2 = _actor.global_position + (from + to) * 0.5
		var spread: Basis = mirror
		if model.fits > 0.0:
			# As wide as the picture: a cloud or a fire drawn as far as it spreads.
			spread = mirror.scaled(Vector3.ONE * absf(to.x - from.x) / model.fits)
		stands = Transform3D(spread, WorldSpace.to_view(middle, float(ground.call(middle))))
	else:
		var foot: Vector2 = _actor.global_position + Vector2((from.x + to.x) * 0.5, 0.0)
		var lift: float = WorldSpace.metres(maxf(0.0, -maxf(from.y, to.y)))
		stands = Transform3D(mirror, WorldSpace.to_view(foot, float(ground.call(foot)) + lift))
	if not node.global_transform.is_equal_approx(stands):
		node.global_transform = stands
	for flame in model.flames:
		_seats.append([stands * flame, model.flame_width * absf(stands.basis.get_scale().y)])


## Where a model held in a hand stands: upright where the camera sees the picture it stands
## for on the thing's leaning card, from [param from] to [param to] in the thing's pixels, at
## the depth that picture is drawn at, as tall as it looks, and turned the way the thing
## faces. The cast are cards, so a torch held at a hand's height in the room would float
## clear of the hand the card shows; stood here it is in that hand, and in front of or behind
## the body exactly as its picture was.
func _held_at(model: PropModels.PropModel, from: Vector2, to: Vector2, index: int) -> Transform3D:
	var across: float = (from.x + to.x) * 0.5
	var foot: Vector3 = _upright(Vector2(across, maxf(from.y, to.y)), index)
	var top: Vector3 = _upright(Vector2(across, minf(from.y, to.y)), index)
	var scale: float = maxf(top.y - foot.y, 0.01) / maxf(model.height, 0.01)
	# Clear of the body's own picture, by half its thickness and a little, and everything
	# after it in this canvas clear of it in turn.
	var clear: float = model.depth * scale * 0.5 + 0.01
	var in_front: bool = _body_index < 0 or index > _body_index
	foot.z += clear if in_front else -clear
	_push += clear * 2.0 if in_front else 0.0
	var turn: float = 0.0
	if _actor.has_method(&"get_facing_vector"):
		var facing: Vector2 = _actor.call(&"get_facing_vector")
		if not facing.is_zero_approx():
			turn = atan2(facing.x, facing.y)
	# Turned only part of the way to the side, as the painting narrowed it: square to the
	# side, a shield is a black edge.
	if absf(turn) <= PI * 0.5:
		turn *= HELD_SIDE_TURN
	var mirror: float = -1.0 if to.x < from.x else 1.0
	var size: Basis = Basis.from_scale(Vector3(mirror * scale, scale, scale))
	return Transform3D(Basis(Vector3.UP, turn) * size, foot)


## Where the camera sees [param point] of the thing's leaning card, given in the thing's
## pixels, on the upright plane layer [param index] is drawn at: the same ray the card shader
## tests a card's depth along.
func _upright(point: Vector2, index: int) -> Vector3:
	var on_card: Vector3 = (
		global_transform * (Vector3(point.x, -point.y, 0.0) / WorldSpace.PIXELS_PER_METRE)
	)
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return on_card
	var eye: Vector3 = camera.global_position
	var ray: Vector3 = on_card - eye
	var plane: float = global_position.z + LAYER_STEP * float(index) + _push
	if absf(ray.z) < 0.0001:
		return on_card
	return eye + ray * ((plane - eye.z) / ray.z)


## The wall face the thing hangs on, as where on the plane and the way it looks: found once
## for where it stands, and looking south from where it stands when no wall is near.
func _face_hung_on() -> Array:
	var at: Vector2 = _actor.global_position
	if _hung_on.size() == 3 and (_hung_on[2] as Vector2).is_equal_approx(at):
		return _hung_on
	var face: Array = WallFaces.nearest(walls, at)
	if face.is_empty():
		face = [at, Vector2.DOWN]
	_hung_on = [face[0], face[1], at]
	return _hung_on


## Lights or darkens the coals of [param model], shown by [param node], as [param burning].
func _glow(node: MeshInstance3D, model: PropModels.PropModel, burning: bool) -> void:
	if node.get_meta(&"burning", not burning) == burning:
		return
	node.set_meta(&"burning", burning)
	for surface in model.embers:
		node.set_surface_override_material(
			surface,
			WorldMaterials.prop(
				model.finishes[surface],
				model.tints[surface],
				model.glow if burning else Color.BLACK,
				model.glow_energy if burning else 0.0
			)
		)


## Burns the next of this sync's model fires on the card [param index]: the flame the 2D
## world drew, [param grown] as the painted one grows, but as wide as the model says and
## standing where its fire burns, tested for depth there.
func _seat_fire(index: int, quad: MeshInstance3D, grown: Vector2) -> void:
	var seat: Array = _seats[_next_seat]
	_next_seat += 1
	var burns: Vector3 = seat[0]
	var width: float = seat[1]
	var size: Vector2 = Vector2(width, width * grown.y / maxf(grown.x, 0.001))
	var local: Vector3 = to_local(burns)
	var anchor: Vector4 = Vector4(burns.x, burns.y, burns.z, LAYER_STEP)
	var flags: Vector4 = Vector4(0.0, float(_masking), 1.0, 1.0)
	var wanted: Array = [&"seated", local, size, anchor, flags]
	if _given[index] == wanted:
		return
	_given[index] = wanted
	quad.position = local + Vector3(0.0, size.y * 0.5, 0.0)
	quad.rotation = Vector3.ZERO
	quad.scale = Vector3(size.x, size.y, 1.0)
	quad.set_instance_shader_parameter(&"anchor", anchor)
	quad.set_instance_shader_parameter(&"flags", flags)
	quad.material_override = WorldMaterials.flame()
	quad.set_instance_shader_parameter(
		&"phase", float(get_instance_id() % 997) * 0.37 + float(_next_seat) * 1.7
	)


## The painted kind [param layer] shows, as [PropPainter] or [FixturePainter] names it, or
## nothing for any other picture.
static func painted_kind(layer: CardRecord.Layer) -> StringName:
	var source: Array = resolve(layer.texture)
	if source.is_empty():
		return &""
	if _painted.is_empty():
		for kind: StringName in PropPainter.LAYOUT.keys():
			_painted[_painted_key(PropPainter.ATLAS, Rect2(PropPainter.LAYOUT[kind]))] = kind
		for kind: StringName in FixturePainter.LAYOUT.keys():
			_painted[_painted_key(FixtureArt.ATLAS, Rect2(FixturePainter.LAYOUT[kind]))] = kind
		# Every item whose icon has a model: what is held, and loot lying on the floor.
		for kind: StringName in ItemPainter.LAYOUT.keys():
			if PropModels.has_model(kind):
				_painted[_painted_key(ItemArt.ATLAS, Rect2(ItemPainter.region_of(kind)))] = kind
	var path: String = (source[0] as Texture2D).resource_path
	var start: Vector2 = source[3]
	return _painted.get(
		_painted_key(path, Rect2(start + layer.region.position, layer.region.size)), &""
	)


static func _painted_key(path: String, region: Rect2) -> String:
	return "%s|%s" % [path, region]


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
		for kind: StringName in [&"brazier_flame", &"sconce_flame", &"jet_flame"]:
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
		_models.append(null)
		_model_kinds.append(&"")
	return _quads[index]


## The model at layer [param index], made on first use. Top level, so it stands upright
## where it is put rather than leaning with the cards; still hidden with them. It throws
## no shadow, because a prop blocks no light in the game; see [PropModels].
func _model_at(index: int) -> MeshInstance3D:
	_quad_at(index)
	if _models[index] == null:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "Model%d" % index
		node.top_level = true
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_models[index] = node
	return _models[index]


func _hide_model(index: int) -> void:
	if index < _models.size() and _models[index] != null:
		_models[index].visible = false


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
