class_name Concealable
extends Node2D
## Marks an entity that must not be drawn when the player cannot see it.
##
## Add as a child of anything that would leak information by being on screen:
## enemies, loot, traps, corpses, other players. The [VisibilityController]
## hides the owner whenever no sampled point is visible.
##
## Darkness is enforced by hiding the node rather than by drawing dark pixels.
## A sprite that is merely tinted black is still present, still positioned, and
## still readable by anyone willing to look at the scene tree.
##
## This is the client half of the rule. Once Phase 11 adds multiplayer the
## authoritative server must also refuse to send entities the player cannot see,
## because anything the client is told can be recovered regardless of what it
## chooses to draw.

## Emitted when the entity becomes visible or hidden, for AI and audio that
## should react to being spotted.
signal concealment_changed(concealed: bool)

## Node hidden and shown. Defaults to the parent.
@export var target: NodePath

## Radius around the owner used to place sample points. An entity is revealed if
## any sample is visible, so a creature is not hidden by a single pixel of its
## body straddling a doorway.
@export_range(0.0, 64.0, 0.5) var sample_radius: float = 6.0

## Extra samples spread around the owner, on top of its centre and origin.
@export_range(0, 12, 1) var sample_ring_points: int = 4

## Start hidden, so an entity never flashes on screen for the frame before the
## first visibility pass runs.
@export var start_concealed: bool = true

var _concealed: bool = true
var _target_node: CanvasItem = null
var _controller: VisibilityController = null


func _ready() -> void:
	_target_node = (
		(get_node_or_null(target) if not target.is_empty() else get_parent()) as CanvasItem
	)
	if _target_node == null:
		Log.warn("Concealable", "no CanvasItem target for %s" % get_path())
		return

	if start_concealed:
		_target_node.visible = false

	_controller = VisibilityController.find(self)
	if _controller == null:
		# A scene with no darkness leaves entities plainly visible rather than
		# invisible, so a missing controller is obvious instead of silent.
		Log.warn("Concealable", "no VisibilityController found, staying visible")
		_target_node.visible = true
		return
	_controller.add_concealable(self)


func _exit_tree() -> void:
	if _controller != null:
		_controller.remove_concealable(self)


## Whether the entity is currently hidden from the player.
func is_concealed() -> bool:
	return _concealed


## Points the visibility test samples, in world space.
func get_sample_points() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array([global_position])
	if sample_radius <= 0.0 or sample_ring_points <= 0:
		return points

	for index in sample_ring_points:
		var angle: float = TAU * float(index) / float(sample_ring_points)
		points.append(global_position + Vector2.RIGHT.rotated(angle) * sample_radius)
	return points


## Applies a visibility decision from the controller.
func apply_visibility(is_visible: bool) -> void:
	if _target_node == null:
		return
	var concealed: bool = not is_visible
	if concealed == _concealed:
		return

	_concealed = concealed
	_target_node.visible = is_visible
	concealment_changed.emit(concealed)
