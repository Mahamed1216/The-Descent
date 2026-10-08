class_name RemoteEyes
extends Node2D
## A creature's eyes glinting in the dark, as a player is shown them online (decision 0055).
##
## Shown only where the instance server says the offline rule for a glint allows: a creature that
## has noticed something, near, in line of sight, whose body is not seen. Where its eyes are and
## their colour; nothing of what it is. Drawn on the screen over the darkness, as offline, since
## the dark would otherwise swallow the very thing a glint is.

## The group of the canvas layer glints are drawn on, shared with the offline glints.
const GLINT_GROUP: String = "glint_layer"
const GLINT_LAYER: int = 1

## Their colour.
var colour: Color = Color(1.0, 0.85, 0.4)

var _glint: Node2D = null


func _ready() -> void:
	_glint = Node2D.new()
	_glint.name = "%sGlint" % name
	_glint.draw.connect(_on_glint_draw)
	_layer().add_child.call_deferred(_glint)
	tree_exiting.connect(_on_leaving)


## Takes what the server says of them: where, and their colour.
func take(said: Dictionary) -> void:
	var at: Vector2 = Vector2(float(said.get("x", position.x)), float(said.get("y", position.y)))
	if at.is_finite():
		position = at
	var tint: Variant = said.get("c")
	if tint is Color:
		colour = tint


func _process(_delta: float) -> void:
	if _glint == null or not is_instance_valid(_glint):
		return
	_glint.position = WorldView.to_screen(self, global_position)
	_glint.queue_redraw()


func _on_glint_draw() -> void:
	var tint: Color = colour
	tint.a = 0.75
	_glint.draw_rect(Rect2(-5.0, -2.0, 4.0, 4.0), tint, true)
	_glint.draw_rect(Rect2(1.0, -2.0, 4.0, 4.0), tint, true)


func _layer() -> CanvasLayer:
	var existing: Node = get_tree().get_first_node_in_group(GLINT_GROUP)
	if existing != null:
		return existing as CanvasLayer
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "GlintLayer"
	layer.layer = GLINT_LAYER
	layer.add_to_group(GLINT_GROUP)
	get_tree().current_scene.add_child.call_deferred(layer)
	return layer


func _on_leaving() -> void:
	if _glint != null and is_instance_valid(_glint):
		_glint.queue_free()
		_glint = null
