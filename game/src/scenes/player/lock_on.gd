class_name LockOn
extends Node
## Locks the player onto a creature: they turn to face it and keep facing it, so a swing
## or a raised guard goes straight at it while they move however they like.
##
## A part of the [Player], like [Supplies]. The player asks it which way to face and aim;
## everything about choosing a target and letting go of it is here.
##
## Only what the player can see can be locked on to, and the lock lets go the moment the
## darkness hides its target. A lock that went on tracking a creature nobody can see would
## turn the player's body into a compass pointing at it, and the design bible's first rule
## is that darkness conceals. It also lets go when the target dies or gets too far away.
##
## Creatures only, for now. Once other parties share the floor, another player is a target
## on exactly the same terms.

## Emitted when a target is taken, or let go of (null).
signal target_changed(target: Node2D)

## How far away a creature may be to be locked on to, and how far it may get before the
## lock lets go, in pixels. Further than a torch reaches either way: a creature in a lit
## room across the floor can be fought, and one in the dark cannot be seen to lock on to.
const REACH: float = 420.0
const HOLD: float = 560.0

## How much a creature off to the side counts against it when choosing, against how far
## away it is: one straight ahead is preferred to a nearer one behind.
const ASIDE_WEIGHT: float = 1.5

var _player: Player = null
var _target: Node2D = null


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		Log.warn("LockOn", "expected a Player parent")


func _physics_process(_delta: float) -> void:
	if _target != null and not can_hold(_target):
		release()


## Locks on to the best target, or lets go of the one held. Returns whether a target is
## held afterwards.
func toggle() -> bool:
	if is_locked():
		release()
		return false
	var chosen: Node2D = best_target()
	if chosen == null:
		return false
	_target = chosen
	target_changed.emit(_target)
	return true


## Lets go of the target, if one is held.
func release() -> void:
	if _target == null:
		return
	_target = null
	target_changed.emit(null)


## Whether a target is held.
func is_locked() -> bool:
	return _target != null and is_instance_valid(_target)


## The creature locked on to, or null.
func get_target() -> Node2D:
	return _target if is_locked() else null


## Which way the target is from the player, as a unit vector, or nothing without one.
func aim() -> Vector2:
	if not is_locked() or _player == null:
		return Vector2.ZERO
	var offset: Vector2 = _target.global_position - _player.global_position
	return Vector2.ZERO if offset.length_squared() < 0.0001 else offset.normalized()


## The creature best to lock on to: one the player can see, alive and in reach, the one
## straight ahead preferred to one off to the side, and the nearer of two. Null if none.
func best_target() -> Node2D:
	if _player == null or not _player.is_inside_tree():
		return null
	var facing: Vector2 = Facing.to_vector(_player.facing)
	var chosen: Node2D = null
	var best: float = INF
	for node in _player.get_tree().get_nodes_in_group(Enemy.GROUP):
		var creature: Node2D = node as Node2D
		if creature == null or not _can_see(creature):
			continue
		var offset: Vector2 = creature.global_position - _player.global_position
		var distance: float = offset.length()
		if distance > REACH:
			continue
		var aside: float = 0.0 if distance < 0.001 else absf(facing.angle_to(offset)) / PI
		var score: float = distance * (1.0 + aside * ASIDE_WEIGHT)
		if score < best:
			best = score
			chosen = creature
	return chosen


## Whether [param creature] can go on being held: seen, alive, and not too far.
func can_hold(creature: Node2D) -> bool:
	if not _can_see(creature) or _player == null:
		return false
	return creature.global_position.distance_to(_player.global_position) <= HOLD


## Seen and alive: in the tree, not hidden by the dark, and not dead.
static func _can_see(creature: Node2D) -> bool:
	if not is_instance_valid(creature) or not creature.is_inside_tree():
		return false
	if creature.is_queued_for_deletion() or not creature.is_visible_in_tree():
		return false
	if not creature.has_method("get_combatant"):
		return true
	var combatant: Combatant = creature.call("get_combatant") as Combatant
	return combatant == null or not combatant.is_dead()
