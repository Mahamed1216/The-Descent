extends Node2D
## Paints everything outside the visibility polygon solid black.
##
## This is what makes a corner actually conceal a room rather than merely leave
## it unlit. Light occlusion alone cannot do it: a lit chamber around a bend is
## brightly lit and must still be invisible until the player has line of sight
## to it.
##
## The shadow is built as a ring of quads rather than with a boolean clip. The
## visibility polygon is star shaped around the viewer and sorted by angle, so
## each neighbouring pair of vertices defines a wedge, and extending that wedge
## outward to beyond the screen covers everything the viewer cannot see.
##
## A boolean difference was tried first and is wrong here:
## [method Geometry2D.clip_polygons] returns the cut out region as a second,
## reverse wound polygon, and drawing every returned piece fills the visible
## area straight back in, blacking out the whole screen.
##
## It draws from the same polygon the concealment pass uses, so what is painted
## black and what the game refuses to reveal are by construction the same region.

## Drawn above the world and below the interface.
const DRAW_LAYER: int = 100

## Margin added around the camera rectangle so no seam shows at the screen edge
## while the camera is moving.
const SCREEN_MARGIN: float = 48.0

var _polygon: PackedVector2Array = PackedVector2Array()
var _origin: Vector2 = Vector2.ZERO
var _controller: VisibilityController = null


func _ready() -> void:
	z_index = DRAW_LAYER
	z_as_relative = false
	# Darkness must not be lit by the very torches it is hiding things from.
	# Without this the black wedges sit inside the torch radius and glow orange.
	light_mask = 0

	_controller = VisibilityController.find(self)
	if _controller == null:
		Log.warn("ShadowOverlay", "no VisibilityController found, drawing nothing")
		return
	_controller.field_updated.connect(_on_field_updated)


func _process(_delta: float) -> void:
	# The wedges are world space but their outer edge follows the camera, so
	# this redraws as the view moves even when the polygon is unchanged.
	queue_redraw()


func _draw() -> void:
	if _controller == null:
		return

	var screen: Rect2 = _screen_rect()
	if _polygon.size() < 3:
		# No field yet, or the viewer can see nothing at all. Black is the safe
		# answer: never fall back to showing the level.
		draw_rect(screen, Color.BLACK, true)
		return

	# Far enough that every wedge runs past the corner of the screen.
	var reach: float = _furthest_corner_distance(screen) + SCREEN_MARGIN
	for index in _polygon.size():
		var near_a: Vector2 = _polygon[index]
		var near_b: Vector2 = _polygon[(index + 1) % _polygon.size()]
		draw_colored_polygon(
			PackedVector2Array([near_a, near_b, _project(near_b, reach), _project(near_a, reach)]),
			Color.BLACK
		)


func _on_field_updated(field: VisionField) -> void:
	_polygon = field.get_polygon()
	_origin = field.get_origin()
	queue_redraw()


## Pushes a polygon vertex outward from the viewer to [param reach].
func _project(point: Vector2, reach: float) -> Vector2:
	var offset: Vector2 = point - _origin
	if offset.length_squared() < 0.0001:
		return point
	return _origin + offset.normalized() * reach


func _furthest_corner_distance(rect: Rect2) -> float:
	var corners: PackedVector2Array = PackedVector2Array(
		[
			rect.position,
			rect.position + Vector2(rect.size.x, 0.0),
			rect.position + rect.size,
			rect.position + Vector2(0.0, rect.size.y),
		]
	)
	var furthest: float = 0.0
	for corner in corners:
		furthest = maxf(furthest, _origin.distance_to(corner))
	return furthest


## The camera's visible region in world coordinates, generously padded.
func _screen_rect() -> Rect2:
	var canvas: Transform2D = get_viewport().get_canvas_transform()
	var scale: Vector2 = canvas.get_scale()
	if is_zero_approx(scale.x) or is_zero_approx(scale.y):
		return Rect2(_origin - Vector2(512.0, 512.0), Vector2(1024.0, 1024.0))

	var size: Vector2 = get_viewport().get_visible_rect().size / scale
	var top_left: Vector2 = -canvas.origin / scale
	return Rect2(top_left, size).grow(SCREEN_MARGIN)
