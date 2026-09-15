class_name Door
extends Interactable
## A door that blocks movement, light and sight while it is shut.
##
## All three come from one [member panel] rectangle, so a door cannot end up
## stopping light while the visibility sweep runs straight through it.
##
## Closed doors blocking light and vision is a stated rule in both the design
## bible and the art direction, and it is what makes a door a decision: opening
## one shows you the next room and shows the next room that you are there.

## Emitted when the door opens or shuts.
signal open_changed(is_open: bool)

## Emitted when someone tries a locked door.
signal refused(actor: Node)

const COLOUR_CLOSED: Color = Color(0.40, 0.28, 0.17)
const COLOUR_LOCKED: Color = Color(0.46, 0.20, 0.20)
const COLOUR_OPEN: Color = Color(0.20, 0.16, 0.12)
const COLOUR_OUTLINE: Color = Color(0.06, 0.05, 0.07)

## The panel, in local coordinates. Drives collision, the light occluder and the
## occlusion segments together.
@export var panel: Rect2 = Rect2(-4.0, -12.0, 8.0, 24.0)

## Whether the door is shut.
@export var closed: bool = true:
	set(value):
		if closed == value:
			return
		closed = value
		_apply_state()
		open_changed.emit(not closed)

## A locked door cannot be opened without its key. It still occupies its space
## and still blocks sight, because a lock is a gameplay state rather than an
## absence.
@export var locked: bool = false

## Key that opens this door. Empty means no key exists and the lock is absolute.
@export var key_id: StringName = &""

var _controller: VisibilityController = null
var _body: StaticBody2D = null
var _occluder: LightOccluder2D = null
var _visual: Node2D = null


func _ready() -> void:
	_controller = VisibilityController.find(self)
	_build_nodes()
	_apply_state()


func _exit_tree() -> void:
	if _controller != null:
		_controller.clear_blocker(self)


## Whether the carried keys open this door.
func can_unlock() -> bool:
	return not locked or (key_id != &"" and RunState.has_key(key_id))


## Opens a shut door, shuts an open one. A locked door consumes nothing: the key
## stays carried, so a route once opened stays open for the rest of the run.
func _on_interact(actor: Node) -> void:
	if closed and not can_unlock():
		Log.info("Door", "%s is locked" % name)
		refused.emit(actor)
		return

	if locked:
		locked = false
		Log.info("Door", "%s unlocked with %s" % [name, key_id])
	closed = not closed


func _build_nodes() -> void:
	_body = StaticBody2D.new()
	_body.collision_layer = WallGeometry.WORLD_LAYER
	_body.collision_mask = 0
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = panel.size
	var collider: CollisionShape2D = CollisionShape2D.new()
	collider.shape = shape
	collider.position = panel.get_center()
	_body.add_child(collider)
	add_child(_body)

	_occluder = WallGeometry.make_light_occluder(panel)
	add_child(_occluder)

	_visual = Node2D.new()
	_visual.draw.connect(_on_visual_draw)
	add_child(_visual)


func _apply_state() -> void:
	if _body == null:
		return

	_body.process_mode = (Node.PROCESS_MODE_INHERIT if closed else Node.PROCESS_MODE_DISABLED)
	for child in _body.get_children():
		var collider: CollisionShape2D = child as CollisionShape2D
		if collider != null:
			collider.set_deferred("disabled", not closed)

	_occluder.visible = closed

	if _controller != null:
		# An open door contributes no segments at all, which is what lets sight
		# and light run through the opening.
		if closed:
			_controller.set_blocker(self, _global_panel_segments())
		else:
			_controller.clear_blocker(self)

	if _visual != null:
		_visual.queue_redraw()


## The panel in world space. Segments are registered globally because the
## visibility sweep works in world coordinates.
func _global_panel_segments() -> PackedVector2Array:
	var origin: Vector2 = global_position
	return Occlusion.rect_to_segments(Rect2(origin + panel.position, panel.size))


func _on_visual_draw() -> void:
	var colour: Color = COLOUR_OPEN
	if closed:
		colour = COLOUR_LOCKED if locked else COLOUR_CLOSED

	var frame: Rect2 = panel if closed else Rect2(panel.position, Vector2(panel.size.x, 3.0))
	_visual.draw_rect(frame.grow(1.0), COLOUR_OUTLINE, true)
	_visual.draw_rect(frame, colour, true)
