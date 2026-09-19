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
## It draws from the same sweep the concealment pass uses, so what is painted black
## and what the game refuses to reveal are by construction the same region, with
## one deliberate difference: a sight line that ends on a wall is carried through
## that wall, so the wall itself is drawn. [WallReveal] explains why, and why that
## can never show anything standing anywhere.

## Drawn above the world and below the interface.
const DRAW_LAYER: int = 100

## Margin added around the camera rectangle so no seam shows at the screen edge
## while the camera is moving.
const SCREEN_MARGIN: float = 96.0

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
	# Each wedge is a convex quad, drawn directly rather than triangulated. The
	# display polygon puts two vertices on one sight line wherever it steps into a
	# wall, and the triangulator rejects the zero width wedge between them with an
	# error every frame. As a primitive it simply covers nothing, which is right.
	var black: PackedColorArray = PackedColorArray(
		[Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK]
	)
	for index in _polygon.size():
		var near_a: Vector2 = _polygon[index]
		var near_b: Vector2 = _polygon[(index + 1) % _polygon.size()]
		draw_primitive(
			PackedVector2Array([near_a, near_b, _project(near_b, reach), _project(near_a, reach)]),
			black,
			PackedVector2Array()
		)


func _on_field_updated(field: VisionField) -> void:
	# The display polygon, so the wall a sight line ends on is drawn instead of
	# blacked out. It reaches only into solids, so it reveals nothing that stands
	# anywhere; concealment still reads the polygon that stops at the surface.
	_polygon = field.get_display_polygon()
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
		return Rect2(_origin - Vector2(1024.0, 1024.0), Vector2(2048.0, 2048.0))

	var size: Vector2 = get_viewport().get_visible_rect().size / scale
	var top_left: Vector2 = -canvas.origin / scale
	return Rect2(top_left, size).grow(SCREEN_MARGIN)
