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

## The panel, in local coordinates. Drives collision, the light occluder and the
## occlusion segments together.
@export var panel: Rect2 = Rect2(-32.0, -64.0, 64.0, 128.0)

## Which wall of its first room the door sits in. Decides which way the panel is
## cut in half for light; see [method RoomGeometry.door_halves]. The default
## matches the default panel, which is deep along x.
@export var side: int = RoomSide.Side.EAST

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
var _occluders: Array[LightOccluder2D] = []
var _visual: Node2D = null


func _ready() -> void:
	_controller = VisibilityController.find(self)
	_build_nodes()
	_apply_state()
	# The sight segments are registered in world space, so they have to follow
	# the door when it moves. The floor builder once added doors to the tree first
	# and put them in their doorways afterwards, and every shut door on a
	# generated floor blocked sight at the floor's origin instead of where it
	# stood: its collision and its light occluder moved with it, so it looked
	# shut and stopped light, while the player and every creature saw straight
	# through it. The builder now places first, and this covers anything else
	# that moves a door.
	set_notify_transform(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and closed and _controller != null:
		_controller.set_blocker(self, _global_panel_segments(), _global_halves())


func _exit_tree() -> void:
	if _controller != null:
		_controller.clear_blocker(self)


## The nearest point of the leaf to [param from]: a door is reached by reaching
## its face, from whichever side the actor is on.
func interaction_point(from: Vector2) -> Vector2:
	var leaf: Rect2 = Rect2(global_position + panel.position, panel.size)
	return Vector2(
		clampf(from.x, leaf.position.x, leaf.end.x), clampf(from.y, leaf.position.y, leaf.end.y)
	)


## Whether the carried keys open this door.
func can_unlock() -> bool:
	return not locked or (key_id != &"" and RunState.has_key(key_id))


## Open, close, unlock, or the word that says why none of them will happen.
##
## A locked door is still offered as a target rather than skipped, so pressing the
## button on it answers instead of doing nothing: a door that ignores you reads as
## broken, and one that says it is locked reads as a lock.
func get_prompt(actor: Node) -> String:
	if not closed:
		return "Close"
	if not locked:
		return "Open"
	if can_unlock():
		return "Unlock"
	return "Unlock with a skeleton key" if _carries_skeleton_key(actor) else "Locked"


## What the door says when it will not open, in words a player can act on.
##
## A lock whose key exists points at the key. One with none says so, so nobody
## spends a run searching a floor for something that was never on it.
func refusal() -> String:
	if key_id == &"":
		return "Locked. No key opens it."
	return "Locked. It needs a key."


## Opens a shut door, shuts an open one. A locked door consumes nothing: the key
## stays carried, so a route once opened stays open for the rest of the run.
func _on_interact(actor: Node) -> void:
	if closed and not can_unlock():
		# A skeleton key bought above ground turns any lock once, and breaks in it.
		var supplies: Supplies = _supplies_of(actor)
		if supplies != null and supplies.spend_skeleton_key():
			locked = false
			closed = false
			Log.info("Door", "%s opened with a skeleton key" % name)
			if actor.has_method("tell"):
				actor.call("tell", "The skeleton key turns, and snaps in the lock.")
			return
		Log.info("Door", "%s is locked" % name)
		if actor != null and actor.has_method("tell"):
			actor.call("tell", refusal())
		refused.emit(actor)
		return

	if locked:
		locked = false
		Log.info("Door", "%s unlocked with %s" % [name, key_id])
	closed = not closed


func _carries_skeleton_key(actor: Node) -> bool:
	var supplies: Supplies = _supplies_of(actor)
	return supplies != null and supplies.carries_skeleton_key()


## What [param actor] carries to use on the way, if it carries anything: a player
## does, and anything else that tries a door does not.
func _supplies_of(actor: Node) -> Supplies:
	if actor == null or not actor.has_method("get_supplies"):
		return null
	return actor.call("get_supplies") as Supplies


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

	# One occluder per half, so light from one room stops at the middle of the door
	# instead of lighting the face the other room sees.
	for half in RoomGeometry.door_halves(panel, side):
		var occluder: LightOccluder2D = WallGeometry.make_light_occluder(half)
		add_child(occluder)
		_occluders.append(occluder)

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

	for occluder in _occluders:
		occluder.visible = closed

	if _controller != null:
		# An open door contributes no segments at all, which is what lets sight
		# and light run through the opening.
		if closed:
			_controller.set_blocker(self, _global_panel_segments(), _global_halves())
		else:
			_controller.clear_blocker(self)

	if _visual != null:
		_visual.queue_redraw()


## The panel in world space. Segments are registered globally because the
## visibility sweep works in world coordinates.
func _global_panel_segments() -> PackedVector2Array:
	var origin: Vector2 = global_position
	return Occlusion.rect_to_segments(Rect2(origin + panel.position, panel.size))


## The two halves in world space, registered as separate solids so a sight line
## from one room is carried through the near half only and the far half stays
## black on screen.
func _global_halves() -> Array[Rect2]:
	var halves: Array[Rect2] = []
	for half in RoomGeometry.door_halves(panel, side):
		halves.append(Rect2(global_position + half.position, half.size))
	return halves


## The leaf, and the lock plate if it wants a key.
##
## Open, the leaves are drawn folded against the jambs with the passage clear
## between them, which is the same shape the sight system reports: an open door
## registers no segments at all.
func drawn_fixtures() -> Array[StringName]:
	var across: bool = side == RoomSide.Side.NORTH or side == RoomSide.Side.SOUTH
	var leaf: String = "door_%s_%s" % ["shut" if closed else "open", "h" if across else "v"]
	var drawn: Array[StringName] = [StringName(leaf)]
	if closed and locked:
		drawn.append(&"lock")
	return drawn


func _on_visual_draw() -> void:
	# The leaf fills the panel it blocks, whatever size the passage is, so what is
	# drawn and what stops a body are the same rectangle.
	for kind in drawn_fixtures():
		if kind == &"lock":
			FixtureArt.draw(_visual, kind)
		else:
			FixtureArt.draw_in(_visual, kind, panel)
