class_name VisionMask
extends Node
## The player's sight drawn into a texture that lies over the floor, for the 3D picture.
##
## The 2D screen is masked by painting black wedges over everything outside the sight
## polygon; see [ShadowOverlay]. The 3D picture cannot be painted over like that. Walls
## stand up out of the floor, so a wedge painted on the screen covers the wrong stone:
## the top of a wall the player is looking at, and the floor of a lit room beyond it that
## they are not. So the same polygon is drawn here into a texture in world space, and
## every surface of the 3D view looks itself up in it; see `vision.gdshaderinc`.
##
## Drawn from the display polygon, the one the overlay uses, so the wall a sight line ends
## on is drawn and nothing that stands anywhere is. With no field yet the texture is black,
## which blacks out the whole view: the safe answer, never a fallback to showing the level.

## Pixels of floor to one texel of mask. Walls are sixteen texels thick at four.
const PIXELS_PER_TEXEL: float = 4.0

## The global shader values the mask is published through. Declared in `project.godot`.
const MASK_PARAMETER: StringName = &"vision_mask"
const RECT_PARAMETER: StringName = &"vision_mask_rect"
const ON_PARAMETER: StringName = &"vision_mask_on"

## What each channel of the mask says: red where the screen may draw, which reaches into
## the walls sight lines end on; green where the player actually sees open floor.
const DRAWN: Color = Color(1.0, 0.0, 0.0, 1.0)
const SEEN: Color = Color(1.0, 1.0, 0.0, 1.0)

var _viewport: SubViewport = null
var _pen: Node2D = null
var _covered: Rect2 = Rect2()
var _polygon: PackedVector2Array = PackedVector2Array()
var _sight: PackedVector2Array = PackedVector2Array()
var _origin: Vector2 = Vector2.ZERO


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "Mask"
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.size = Vector2i(4, 4)
	add_child(_viewport)

	_pen = Node2D.new()
	_pen.name = "Pen"
	_pen.draw.connect(_on_pen_draw)
	_viewport.add_child(_pen)


func _exit_tree() -> void:
	# Another scene drawing 3D without darkness must not inherit this floor's mask.
	RenderingServer.global_shader_parameter_set(ON_PARAMETER, 0.0)


## Lays the mask over [param bounds], the floor in world pixels, and turns it on.
func cover(bounds: Rect2) -> void:
	var texels: Vector2i = Vector2i(
		maxi(1, ceili(bounds.size.x / PIXELS_PER_TEXEL)),
		maxi(1, ceili(bounds.size.y / PIXELS_PER_TEXEL))
	)
	_viewport.size = texels
	# Exactly the texels' worth of floor, so a texel's centre is where the shader looks.
	_covered = Rect2(bounds.position, Vector2(texels) * PIXELS_PER_TEXEL)
	var metres: Rect2 = WorldSpace.rect_metres(_covered)
	RenderingServer.global_shader_parameter_set(MASK_PARAMETER, _viewport.get_texture())
	RenderingServer.global_shader_parameter_set(
		RECT_PARAMETER, Vector4(metres.position.x, metres.position.y, metres.size.x, metres.size.y)
	)
	RenderingServer.global_shader_parameter_set(ON_PARAMETER, 1.0)
	_redraw()


## Draws what [param field] lets the player see.
##
## Two polygons: the display polygon, which says what may be drawn at all, and the sight
## polygon inside it, which stops at the faces of walls and says where there is open floor
## in view. Stone is cut away where it stands between the camera and floor of that second
## kind; see `surface.gdshader`.
func show_field(field: VisionField) -> void:
	_polygon = field.get_display_polygon()
	_sight = field.get_polygon()
	_origin = field.get_origin()
	_redraw()


## The floor the mask covers, in world pixels.
func get_covered() -> Rect2:
	return _covered


## The mask itself: white where the player sees.
func get_texture() -> Texture2D:
	return _viewport.get_texture() if _viewport != null else null


## Where [param point], in world pixels, falls in the mask's texels.
func texel_of(point: Vector2) -> Vector2:
	return (point - _covered.position) / PIXELS_PER_TEXEL


func _redraw() -> void:
	if _pen == null:
		return
	_pen.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _on_pen_draw() -> void:
	_fill(_polygon, DRAWN)
	_fill(_sight, SEEN)


## [param polygon] as a fan of triangles from the viewer, in [param colour]. It is sorted
## by angle round the viewer and never folds back on itself, which is what the overlay's
## wedges rely on too. A wedge of no width, where a sight line steps into a wall, is a
## triangle that covers nothing.
func _fill(polygon: PackedVector2Array, colour: Color) -> void:
	var count: int = polygon.size()
	if count < 3:
		return
	var points: PackedVector2Array = PackedVector2Array()
	points.resize(count + 1)
	points[0] = texel_of(_origin)
	for index in count:
		points[index + 1] = texel_of(polygon[index])
	var fan: PackedInt32Array = PackedInt32Array()
	fan.resize(count * 3)
	for index in count:
		fan[index * 3] = 0
		fan[index * 3 + 1] = index + 1
		fan[index * 3 + 2] = (index + 1) % count + 1
	var colours: PackedColorArray = PackedColorArray()
	colours.resize(count + 1)
	colours.fill(colour)
	RenderingServer.canvas_item_add_triangle_array(_pen.get_canvas_item(), fan, points, colours)
