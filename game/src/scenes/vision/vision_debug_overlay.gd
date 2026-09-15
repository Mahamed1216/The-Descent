extends Node2D
## Debug visualisation for darkness, toggled with the debug_visibility action.
##
## The roadmap asks for this because darkness failures are hard to see by eye:
## a room that looks correctly black might be black for the wrong reason, and a
## concealment bug shows up as nothing at all. This draws the machinery on top
## of the scene so the cause is visible rather than inferred.
##
## Available in debug builds only. An exported build must never ship a key that
## reveals the level, which in multiplayer would be a cheat handed to the player.

const DRAW_LAYER: int = 110

const COLOUR_POLYGON: Color = Color(0.25, 0.85, 1.0, 0.13)
const COLOUR_POLYGON_EDGE: Color = Color(0.35, 0.9, 1.0, 0.75)
const COLOUR_SEGMENT: Color = Color(1.0, 0.35, 0.35, 0.85)
const COLOUR_LIGHT: Color = Color(1.0, 0.8, 0.3, 0.55)
const COLOUR_LIGHT_OFF: Color = Color(0.45, 0.45, 0.5, 0.45)
const COLOUR_EXPLORED: Color = Color(0.4, 0.5, 0.8, 0.16)
const COLOUR_CONCEALED: Color = Color(1.0, 0.3, 0.6, 0.9)
const COLOUR_REVEALED: Color = Color(0.4, 1.0, 0.5, 0.9)

var _enabled: bool = false
var _controller: VisibilityController = null


func _ready() -> void:
	z_index = DRAW_LAYER
	z_as_relative = false
	visible = false

	if not OS.is_debug_build():
		# Not merely hidden: removed, so there is no way to switch it on.
		queue_free()
		return

	_controller = VisibilityController.find(self)
	if _controller == null:
		Log.warn("VisionDebug", "no VisibilityController found")


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("debug_visibility"):
		return
	_enabled = not _enabled
	visible = _enabled
	Log.info("VisionDebug", "overlay %s" % ("on" if _enabled else "off"))
	queue_redraw()


func _process(_delta: float) -> void:
	if _enabled:
		queue_redraw()


func _draw() -> void:
	if not _enabled or _controller == null:
		return

	var field: VisionField = _controller.get_field()
	_draw_explored()
	_draw_polygon(field)
	_draw_segments()
	_draw_lights()
	_draw_concealables()


func _draw_polygon(field: VisionField) -> void:
	var polygon: PackedVector2Array = field.get_polygon()
	if polygon.size() < 3:
		return
	draw_colored_polygon(polygon, COLOUR_POLYGON)
	draw_polyline(polygon + PackedVector2Array([polygon[0]]), COLOUR_POLYGON_EDGE, 1.0)


func _draw_segments() -> void:
	# Drawn from the blockers the controller actually holds, so a wall that was
	# never registered shows up here as a missing red line rather than as
	# geometry that silently fails to block sight.
	var segments: PackedVector2Array = _controller.get_segments()
	var index: int = 0
	while index + 1 < segments.size():
		draw_line(segments[index], segments[index + 1], COLOUR_SEGMENT, 1.0)
		index += 2


func _draw_lights() -> void:
	for node in get_tree().get_nodes_in_group("torch"):
		var torch: Torch = node as Torch
		if torch == null:
			continue
		var source: LightSource = torch.get_light_source()
		var colour: Color = COLOUR_LIGHT if source.enabled else COLOUR_LIGHT_OFF
		draw_arc(source.position, source.radius, 0.0, TAU, 40, colour, 1.0)
		draw_circle(source.position, 2.0, colour)


func _draw_explored() -> void:
	var explored: ExploredMap = _controller.get_explored_map()
	var size: float = float(explored.get_cell_size())
	for cell: Vector2i in explored.get_cells():
		var centre: Vector2 = explored.cell_centre(cell)
		draw_rect(
			Rect2(centre - Vector2(size, size) * 0.5, Vector2(size, size)), COLOUR_EXPLORED, true
		)


func _draw_concealables() -> void:
	for node in get_tree().get_nodes_in_group("concealable_debug"):
		var concealable: Concealable = node as Concealable
		if concealable == null:
			continue
		var colour: Color = COLOUR_CONCEALED if concealable.is_concealed() else COLOUR_REVEALED
		draw_arc(concealable.global_position, 7.0, 0.0, TAU, 12, colour, 1.0)
