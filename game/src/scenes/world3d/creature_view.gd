class_name CreatureView
extends Node3D
## A creature built in code ([CreatureModels]) drawn standing where the 2D world has it,
## moving as it moves.
##
## Made by [CardView] in place of the creature's card, as [CharacterView] is for the rigged
## cast, and read from the 2D world the same way every frame: which pose the creature is in,
## which way it faces, how fast it moves and how far through its swing it is. Nothing the game
## decides is decided here.
##
## There are no clips. Each part is turned by hand about its joint: legs swing as far and as
## fast as the creature really walks, so its feet keep to the floor; the body bobs with each
## step; a bite or a blow is drawn back while the swing winds up, snaps forward in the moment
## it can land and recovers after; a hit jerks it back; a death tips it over, and it stays
## down.
##
## Lit and blacked out as the furniture is, and nothing of it throws a shadow, as nothing of
## a card did.

## How far a leg swings either side of hanging straight, in radians, at a walk.
const LEG_SWING: float = 0.6

## How far an arm swings with the walk, and how far it is raised winding up a blow.
const ARM_SWING: float = 0.35
const ARM_RAISE: float = 2.3

## How high the body bobs with each step, as a share of the creature's height.
const BOB: float = 0.025

## How far a bite lunges, as a share of the creature's height, and how far the body leans
## into it, in radians.
const LUNGE: float = 0.35
const LEAN: float = 0.35

## How long a flinch lasts and how far it throws the body back, in radians.
const FLINCH_SECONDS: float = 0.25
const FLINCH: float = 0.35

## How long a death takes to tip the creature over.
const FALL_SECONDS: float = 0.45

## How fast the body turns to face where the creature faces, in radians a second.
const TURN_RATE: float = 14.0

## Below this speed, in metres a second, a creature is standing rather than walking.
const STILL: float = 0.05

## How fast a creature at rest breathes, in breaths a second, and how far its body rises
## with each, as a share of its height.
const BREATH_RATE: float = 0.35
const BREATH: float = 0.012

## How far a creature crouches into a blow as it winds up, as a share of its height.
const CROUCH: float = 0.05

## How far a tail is cocked back and lashed across in a sweep, in radians, and how far the
## body twists with it.
const TAIL_LASH: float = 1.7
const TWIST: float = 0.4

## How far a splayed leg sweeps either side of its rest, in radians, at a walk.
const SWEEP_SWING: float = 0.4

## How high above the floor a creature hanging from the ceiling has its feet, in metres: just
## under the top of the walls.
const CEILING: float = 2.7

var _id: StringName = &""
var _parts: Array[CreatureModels.Part] = []
var _nodes: Array[MeshInstance3D] = []
var _rig: Node3D = null

var _pose: StringName = &""
var _yaw: float = 0.0
var _turned: bool = false
var _step: float = 0.0
var _gait: float = 0.0
var _flinch: float = 0.0
var _fallen: float = 0.0

## Whether it dies on its back with its legs curled in, as a spider does, rather than tipped
## onto its side.
var _curls: bool = false

## How far through a breath it is, and how far into a sweep of its tail (from cocked back at
## less than nought to lashed across at one), or nought when it is not sweeping.
var _breath: float = 0.0
var _sweep: float = 0.0


## Builds [param id]'s model, or returns false when it has none.
func show_as(id: StringName) -> bool:
	if _id == id and _rig != null:
		return true
	if not CreatureModels.has_model(id):
		return false
	_id = id
	name = "Creature_%s" % id
	top_level = true
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	_parts = CreatureModels.parts_of(id)
	for part in _parts:
		var node: MeshInstance3D = MeshInstance3D.new()
		node.mesh = part.mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in part.finishes.size():
			node.set_surface_override_material(
				surface, WorldMaterials.prop(part.finishes[surface], part.tints[surface])
			)
		node.position = part.joint
		_rig.add_child(node)
		_nodes.append(node)
		if part.role == CreatureModels.Role.SWEEP:
			_curls = true
	return true


## The creature this draws, or nothing yet.
func get_id() -> StringName:
	return _id


## The pose being drawn.
func get_pose() -> StringName:
	return _pose


## Which way the body faces, in radians turned from facing south.
func get_yaw() -> float:
	return _yaw


## The part nodes, in the order [CreatureModels] built them.
func get_part_nodes() -> Array[MeshInstance3D]:
	return _nodes


## Draws the creature standing at [param feet], doing what [param actor] does in
## [param pose], [param delta] seconds on. Tint and masking are taken for the same call
## [CharacterView] takes; the furniture's material is masked by what the player sees
## wherever it is drawn.
func update(
	delta: float, actor: Node2D, pose: StringName, feet: Vector3, _tint: Color, _masked: bool
) -> void:
	if _rig == null:
		return
	visible = true
	if pose != _pose:
		if pose == &"hit":
			_flinch = FLINCH_SECONDS
		# Fallen as far as it has: from its feet, unless it began to fall before it came into sight.
		_fallen = 0.0
		if pose == &"death":
			_fallen = clampf(CharacterArt.fallen_for(actor) / FALL_SECONDS, 0.0, 1.0)
		_pose = pose
	if pose != &"death" and actor != null and actor.has_method(&"get_facing_vector"):
		_turn(actor.call(&"get_facing_vector"), delta)
	var drawn: float = CreatureModels.scale_of(_id)
	global_transform = Transform3D(Basis(Vector3.UP, _yaw).scaled(Vector3.ONE * drawn), feet)

	# The rig is in the creature's own metres, as built; the scale is on this node.
	var tall: float = CreatureModels.height_of(_id) / drawn
	var speed: float = _speed_of(actor)
	var moving: float = clampf(speed / 0.6, 0.0, 1.0) if pose != &"death" else 0.0
	_gait = move_toward(_gait, moving, delta * 4.0)
	if speed > STILL:
		_step += delta * speed / maxf(CreatureModels.stride_of(_id), 0.05) * PI
	_flinch = maxf(0.0, _flinch - delta)
	if pose == &"death":
		_fallen = minf(1.0, _fallen + delta / FALL_SECONDS)

	var strike: float = _strike_of(actor) if pose == &"attack" else 0.0
	# A sleeper stands as still as the statues round it: not even breathing.
	var asleep: Variant = null if actor == null else actor.get(&"dormant")
	if not (asleep is bool and asleep):
		_breath = fmod(_breath + delta * BREATH_RATE * TAU, TAU)
	# The close blow, swept with the tail: the head stays where it is and the tail does the work.
	_sweep = 0.0
	if strike != 0.0 and is_sweeping(actor):
		_sweep = strike
		strike = 0.0
	var flinch: float = sin(PI * _flinch / FLINCH_SECONDS) if _flinch > 0.0 else 0.0

	# The whole body: tipped onto its side in death, thrown back by a hit.
	var fall: float = _fallen * _fallen
	# On its side, or for a spider on its back, lifted clear of the floor it would sink into.
	var over: float = PI if _curls else PI * 0.5
	var rest: Vector3 = Vector3(0.0, tall, 0.0) if _curls else Vector3(tall * 0.25, 0.0, 0.0)
	# Hanging from the ceiling, upside down, feet to the stone; turning over as it drops.
	var hang: float = lift_of(actor)
	var flip: Basis = Basis(Vector3.FORWARD, PI * smoothstep(0.0, 1.0, hang))
	_rig.transform = Transform3D(
		flip * Basis(Vector3.FORWARD, fall * over) * Basis(Vector3.RIGHT, -flinch * FLINCH),
		rest * fall + Vector3(0.0, hang * CEILING / drawn, 0.0)
	)
	for index in _parts.size():
		_pose_part(_parts[index], _nodes[index], tall, strike)


## Turns [param node], drawing [param part], for this frame: the walk, and [param strike],
## how far into its blow the creature is, from drawn back at less than nought to fully
## struck at one.
func _pose_part(
	part: CreatureModels.Part, node: MeshInstance3D, tall: float, strike: float
) -> void:
	var swing: float = sin(_step + part.phase * TAU) * _gait
	var at: Vector3 = part.joint
	var turn: Basis = Basis.IDENTITY
	match part.role:
		CreatureModels.Role.BODY:
			at.y += absf(sin(_step)) * BOB * tall * _gait
			# Breathing at rest, and crouching into a blow as it winds up.
			at.y += sin(_breath) * BREATH * tall * (1.0 - _gait)
			at.y -= maxf(-strike, 0.0) * CROUCH * tall
			at.z += maxf(strike, 0.0) * LUNGE * tall * 0.3
			turn = Basis(Vector3.UP, -_sweep * TWIST) * Basis(Vector3.RIGHT, strike * LEAN)
		CreatureModels.Role.HEAD:
			at.y += absf(sin(_step)) * BOB * tall * _gait
			at.y += sin(_breath - 0.6) * BREATH * tall * (1.0 - _gait)
			at.z += strike * LUNGE * tall
			turn = Basis(Vector3.RIGHT, strike * 0.3)
		CreatureModels.Role.LEG:
			turn = Basis(Vector3.RIGHT, swing * LEG_SWING)
		CreatureModels.Role.SWEEP:
			# Splayed out sideways: swept forward and back round the hip, lifted as it comes
			# forward, and drawn up under the body in a bite.
			var forward: float = swing * SWEEP_SWING * part.side
			var raised: float = maxf(0.0, swing) * 0.25 + maxf(strike, 0.0) * 0.3
			# Dead, the legs draw in and curl over the body.
			raised += _fallen * 1.1
			turn = Basis(Vector3.UP, forward) * Basis(Vector3.BACK, raised * part.side)
		CreatureModels.Role.ARM:
			# The arm that strikes is raised as the blow winds up and brought down through it;
			# both strike for a creature that uses both.
			var raise: float = 0.0
			if strike < 0.0:
				raise = -strike * ARM_RAISE
			elif strike > 0.0:
				raise = (1.0 - strike) * ARM_RAISE * 0.4 - strike * 0.3
			turn = Basis(Vector3.RIGHT, -raise + swing * ARM_SWING * (1.0 - absf(strike)))
		CreatureModels.Role.AIM:
			# Held out before the body, and kicked up a little as what it bears looses.
			var kick: float = maxf(strike, 0.0) * 0.25
			turn = Basis(Vector3.RIGHT, -(CreatureModels.AIM_RAISE + kick) + swing * 0.08)
		CreatureModels.Role.TAIL:
			var sway: float = sin(_step * 0.5 + 1.3) * 0.35 + swing * 0.2 + sin(_breath) * 0.08
			turn = Basis(Vector3.UP, sway - _sweep * TAIL_LASH)
	node.transform = Transform3D(turn, at)


## Whether [param actor] is striking with its close blow: a drake's tail.
static func is_sweeping(actor: Node) -> bool:
	if actor == null:
		return false
	var blow: Variant = actor.get(&"current_attack")
	var definition: Variant = actor.get(&"definition")
	if not blow is AttackDefinition or not definition is EnemyDefinition:
		return false
	return blow == (definition as EnemyDefinition).close_attack


## How far up [param actor] is, from nought on the floor to one hanging from the ceiling.
static func lift_of(actor: Node) -> float:
	var lift: Variant = null if actor == null else actor.get(&"lift")
	return clampf(lift, 0.0, 1.0) if lift is float else 0.0


## How far into its blow [param actor] is: drawn back towards minus one while the swing winds
## up, snapped to one while it can land, easing back to nought as it recovers.
static func _strike_of(actor: Node) -> float:
	var timing: Variant = null if actor == null else actor.get(&"swing_timing")
	var swing: Vector3 = timing if timing is Vector3 else SwingTiming.of(null, 0.0)
	if not SwingTiming.is_swinging(swing):
		return 0.0
	var through: float = swing.x
	if through < swing.y:
		return -through / maxf(swing.y, 0.001)
	if through <= swing.z:
		return 1.0
	return 1.0 - (through - swing.z) / maxf(1.0 - swing.z, 0.001)


## How fast [param actor] crosses the floor, in metres a second.
static func _speed_of(actor: Node2D) -> float:
	if actor == null:
		return 0.0
	var velocity: Variant = actor.get(&"velocity")
	if velocity is Vector2:
		return WorldSpace.metres((velocity as Vector2).length())
	return 0.0


## Turns the body towards [param facing], a direction on the plane, at [constant TURN_RATE].
func _turn(facing: Vector2, delta: float) -> void:
	if facing.is_zero_approx():
		return
	var wanted: float = atan2(facing.x, facing.y)
	if not _turned:
		_yaw = wanted
		_turned = true
		return
	var gap: float = wrapf(wanted - _yaw, -PI, PI)
	_yaw = wrapf(_yaw + clampf(gap, -TURN_RATE * delta, TURN_RATE * delta), -PI, PI)
