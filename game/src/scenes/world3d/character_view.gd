class_name CharacterView
extends Node3D
## One of the cast drawn as its model: rigged, animated, lit by the floor's fires and kept as
## dark as the cards were.
##
## Made by [CardView] for a thing whose sheet has a model ([CharacterModels]), in place of
## the card of that sheet. Everything it shows is read from the 2D world every frame, as the
## cards are: which pose the sheet plays, which way the thing faces, how fast it moves, how
## far through its swing it is and what it holds. Nothing the game decides is decided here.
##
## Poses blend into each other. A walk plays as fast as the thing really moves, so its feet
## keep to the floor; an attack is played to the swing, so the blow comes down in the moment
## it can land; a guard rises and holds; a hit plays once; a death plays once and stays down.
##
## What is held is held in the hands: the weapon in the right, a torch in the left, a shield
## strapped along the left forearm, and a lantern worn in the light slot hung at the left hip.
## A creature's gear is held the same way; see [constant CharacterModels.CARRIED].
##
## Nothing of it throws a shadow, as nothing of a card did: a body blocks no light in the
## game, and a torch held at the hip would black out the floor the game says it lights.

## Where things are held: the two hands, and the belt.
const RIGHT: StringName = CharacterModels.RIGHT
const LEFT: StringName = CharacterModels.LEFT
const HIP: StringName = &"hip"

## How far each pose takes to blend into from whatever was playing, in seconds.
## How much of the draw clip is the draw, as far as full draw: the reaching to the quiver, nocking
## and drawing, before the aim is held and the arrow loosed; and how much of the casting clip comes
## before its release, the gathering and the raising of the hands. Read from the clips by
## `capture_clip` (decision 0072).
const DRAW_SHARE: float = 0.56
const CAST_SHARE: float = 0.9

const BLENDS: Dictionary = {
	&"idle": 0.2,
	&"walk": 0.2,
	&"attack": 0.08,
	&"block": 0.12,
	&"guard": 0.12,
	&"hit": 0.06,
	&"death": 0.15,
}

## How fast a hit plays: a flinch is over before the stagger is.
const HIT_RATE: float = 1.4

## The fastest and slowest a walk is played to keep its feet on the floor. Past these it
## slides a little rather than scurrying or wading.
const WALK_RATES: Vector2 = Vector2(0.5, 1.8)

## How fast the body turns to face where the thing faces, in radians a second: quick enough
## to keep up with the game, slow enough that eight facings read as one turning body.
const TURN_RATE: float = 14.0

## How far past the wrist a fist closes, and how far out from the forearm a shield is
## strapped, in metres.
const PALM_REACH: float = 0.07
const ARM_THICKNESS: float = 0.06

## How far above straight ahead a gripped thing points out of a fist at rest: a blade level
## and a torch held up.
const TILTS: Dictionary = {&"pitch_torch": 0.95}
const BLADE_TILT: float = -0.25

## Where a lantern worn at the belt hangs from, from the hips, in metres: out to the left, a
## little forward.
const HIP_HANG: Vector3 = Vector3(0.2, -0.05, 0.08)

var _id: StringName = &""
var _model: Node3D = null
## The look last worn, so it is only set when it changes.
var _worn: Array[Color] = []
var _skeleton: Skeleton3D = null
var _player: AnimationPlayer = null
var _body: MeshInstance3D = null

## The skeleton's own space, centimetres and all, to the model's, in metres.
var _to_model: Transform3D = Transform3D.IDENTITY

## The bones held things hang from, by name.
var _bones: Dictionary = {}

## What is held where: the kind, its node, and for a gripped thing where it sits in the hand.
var _held: Dictionary = {}

## Each hand's pose in the idle's first frame, and its forearm's, by bone: what grips are
## set against.
var _relaxed: Dictionary = {}

## The shield arm as the guard holds it up, each bone's turn by bone: laid over an attack
## struck from behind a raised shield, so the shield stays up while the blade strikes.
var _guard_arm: Dictionary = {}

## Whether the shield is up this frame: in a guard, or struck from behind.
var _shield_up: bool = false

var _pose: StringName = &""
var _yaw: float = 0.0
var _turned: bool = false
var _swing_at: float = -1.0


## Builds [param id]'s model, or returns false when it has none.
func show_as(id: StringName) -> bool:
	if _id == id and _model != null:
		return true
	if not CharacterModels.has_model(id):
		return false
	var scene: PackedScene = load(CharacterModels.scene_path(id)) as PackedScene
	if scene == null:
		return false
	_id = id
	name = "Character_%s" % id
	top_level = true
	_model = scene.instantiate() as Node3D
	add_child(_model)
	_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_player = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		_body = node as MeshInstance3D
	if _skeleton == null or _player == null or _body == null:
		return false
	_body.material_override = WorldMaterials.character(id)
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Played by hand, a frame at a time, so a swing can be followed exactly and what is held
	# is placed by the pose of the frame it is drawn in.
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_to_model = _local_to(_skeleton, _model)
	for bone in ["Hips", "Spine", "LeftForeArm", "LeftHand", "RightForeArm", "RightHand"]:
		_bones[bone] = _skeleton.find_bone(bone)
	# Grips are set in the idle's first frame: the pose the body is most often in, and one
	# with the hands relaxed as they would be round a handle.
	_start(&"idle")
	_player.advance(0.0)
	for bone: String in ["LeftHand", "RightHand"]:
		var hand: int = _bones[bone]
		if hand >= 0:
			_relaxed[hand] = [_frame_of(hand), _frame_of(_skeleton.get_bone_parent(hand))]
	for hand: StringName in CharacterModels.carried_by(id):
		_hold(hand, CharacterModels.carried_by(id)[hand])
	_guard_arm = _raised_arm()
	return true


## The character this draws, or nothing yet.
func get_id() -> StringName:
	return _id


## Draws the character standing at [param feet], doing what [param actor] does in the pose
## its sheet plays, [param delta] seconds on: tinted [param tint], and masked at the spot it
## stands on when [param masked], as a card would be.
func update(
	delta: float, actor: Node2D, pose: StringName, feet: Vector3, tint: Color, masked: bool
) -> void:
	if _model == null:
		return
	visible = true
	if actor != null and actor.has_method(&"get_facing_vector"):
		_turn(actor.call(&"get_facing_vector"), delta)
	# Up a ladder, over the wall it crosses.
	var raised: Variant = null if actor == null else actor.get(&"climb_height")
	if raised is float and raised > 0.0:
		feet += Vector3(0.0, raised, 0.0)
	var placed: Basis = Basis(Vector3.UP, _yaw).scaled(Vector3.ONE * CharacterModels.SCALE)
	# Hanging from the ceiling, upside down, its feet to the stone; turning over as it drops.
	var hang: float = CreatureView.lift_of(actor)
	if hang > 0.0:
		placed = placed * Basis(Vector3.FORWARD, PI * smoothstep(0.0, 1.0, hang))
		feet += Vector3(0.0, hang * CreatureView.CEILING, 0.0)
	global_transform = Transform3D(placed, feet)
	var holdings: Dictionary = holdings_of(actor, _id)
	var dyes: Dictionary = dyes_of(actor)
	for place: StringName in [RIGHT, LEFT, HIP]:
		_hold(place, holdings.get(place, &""), dyes.get(place, Color.WHITE))
	var clip: StringName = _clip_for(pose, holdings)
	# A creature's close blow swept with its tail, and a sleeper standing stone still, each
	# played as its own clip where the model has one.
	if clip == &"attack" and _has_clip(&"sweep") and CreatureView.is_sweeping(actor):
		clip = &"sweep"
	if clip == &"idle" and _has_clip(&"dormant") and _is_dormant(actor):
		clip = &"dormant"
	_animate(delta, clip, actor)
	var guarded: bool = clip == &"attack" and _is_shielded(holdings) and _guards(actor)
	_shield_up = clip == &"guard" or guarded
	if guarded:
		# Struck from behind the shield: the blade swings, the shield arm stays up.
		for bone: int in _guard_arm:
			_skeleton.set_bone_pose_rotation(bone, _guard_arm[bone])
	_body.set_instance_shader_parameter(
		&"anchor", Vector4(feet.x, feet.y, feet.z, 1.0 if masked else 0.0)
	)
	_body.set_instance_shader_parameter(&"tint", tint)
	_wear(actor)
	_place_held()


## Wears [param actor]'s look, the colours of its cloth, leather, metal and skin, when it has one
## and it has changed (decision 0072).
func _wear(actor: Node) -> void:
	var look: Variant = null if actor == null else actor.get(&"look")
	var worn: Array[Color] = (
		(look as CharacterLook).colours()
		if look is CharacterLook
		else CharacterLook.new().colours()
	)
	if worn == _worn:
		return
	_worn = worn
	for index in CharacterLook.PARTS.size():
		_body.set_instance_shader_parameter(
			StringName("look_%s" % CharacterLook.PARTS[index]), worn[index]
		)


## The fires burning on what the character holds, each where it burns in the world and how
## wide it is drawn, for the flames the 2D world draws to burn there.
func fires() -> Array[Array]:
	var found: Array[Array] = []
	for place: StringName in _held:
		var held: Array = _held[place]
		var model: PropModels.PropModel = PropModels.model_of(held[0])
		var node: MeshInstance3D = held[1]
		for flame in model.flames:
			found.append([node.global_transform * flame, model.flame_width * CharacterModels.SCALE])
	return found


## What is held at [param place], or nothing.
func held_at(place: StringName) -> StringName:
	return _held[place][0] if _held.has(place) else &""


## The pose being played, as the clip it plays.
func get_pose() -> StringName:
	return _pose


## Which way the body faces, in radians turned from facing south.
func get_yaw() -> float:
	return _yaw


## What [param actor], drawn as [param id], holds where, as [HeldModels] kinds: a creature
## its gear, and a delver what is equipped. The weapon is in the right hand; a shield has the
## left; a light needing a hand is in the left when no shield is, and one worn in the light
## slot hangs at the hip.
static func holdings_of(actor: Node, id: StringName) -> Dictionary:
	var found: Dictionary = CharacterModels.carried_by(id).duplicate()
	if actor == null:
		return found
	# Drawn as their look when they have no model of their own; see [ItemLooks].
	var weapon: ItemDefinition = actor.get(&"weapon") as ItemDefinition
	if weapon != null and HeldModels.builds(ItemLooks.resolve(weapon.id)):
		found[RIGHT] = ItemLooks.resolve(weapon.id)
	var shield: ItemDefinition = actor.get(&"shield") as ItemDefinition
	if shield != null and HeldModels.builds(ItemLooks.resolve(shield.id)):
		found[LEFT] = ItemLooks.resolve(shield.id)
	var light: LightItem = actor.get(&"light_item") as LightItem
	var carrying: bool = actor.has_method(&"is_carrying_torch") and actor.call(&"is_carrying_torch")
	if light != null and carrying and HeldModels.builds(light.id):
		if not light.occupies_a_hand():
			found[HIP] = light.id
		elif not found.has(LEFT):
			found[LEFT] = light.id
	return found


## The colour each held thing is dyed, by where it is held: the weapon in the right hand, the
## shield or else the light in the left, the light at the hip. White for undyed. Decision 0040.
static func dyes_of(actor: Node) -> Dictionary:
	var found: Dictionary = {}
	var dyes: Variant = null if actor == null else actor.get(&"held_dyes")
	if not dyes is Dictionary:
		return found
	var held: Dictionary = dyes as Dictionary
	var light: Color = held.get(&"light", Color.WHITE)
	found[RIGHT] = held.get(&"weapon", Color.WHITE)
	found[LEFT] = held.get(&"shield", Color.WHITE) if actor.get(&"shield") != null else light
	found[HIP] = light
	return found


## The clip [param pose] is played as: the guard behind a shield for a block with one up,
## and the idle for any pose this model was not animated in.
func _clip_for(pose: StringName, holdings: Dictionary) -> StringName:
	if pose == &"block" and _has_clip(&"guard") and _is_shielded(holdings):
		return &"guard"
	# A bow drawn and a spell cast are swung as an attack by a body not animated in them.
	if (pose == &"draw" or pose == &"cast") and not _has_clip(pose):
		return &"attack" if _has_clip(&"attack") else &"idle"
	return pose if _has_clip(pose) else &"idle"


## Whether [param holdings] put a shield on the left arm.
static func _is_shielded(holdings: Dictionary) -> bool:
	var left: StringName = holdings.get(LEFT, &"")
	return left != &"" and PropModels.model_of(left).carry == HeldModels.Carry.STRAPPED


## Whether [param actor] has its guard up.
static func _guards(actor: Node) -> bool:
	return actor != null and actor.has_method(&"is_guarding") and bool(actor.call(&"is_guarding"))


## The shield arm's bones as the guard clip holds them at its fullest, or nothing for a
## model with no guard.
func _raised_arm() -> Dictionary:
	var raised: Dictionary = {}
	if not _has_clip(&"guard"):
		return raised
	var guard: Animation = _player.get_animation(_name_of(&"guard"))
	var hold: float = float(guard.get_meta(CharacterModels.HOLD_TIME, 0.0))
	var root: Node = _player.get_node(_player.root_node)
	var skeleton: String = String(root.get_path_to(_skeleton))
	for name in ["LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand"]:
		var bone: int = _skeleton.find_bone(name)
		var track: int = guard.find_track(
			NodePath("%s:%s" % [skeleton, name]), Animation.TYPE_ROTATION_3D
		)
		if bone >= 0 and track >= 0:
			raised[bone] = guard.rotation_track_interpolate(track, hold)
	return raised


func _has_clip(pose: StringName) -> bool:
	return _player.has_animation(_name_of(pose))


static func _name_of(pose: StringName) -> StringName:
	return StringName("%s/%s" % [CharacterModels.LIBRARY, pose])


## Plays [param pose] from [param into] seconds through it: from the start, blended into from
## whatever played before, or part of the way through already, with nothing blended in.
func _start(pose: StringName, into: float = 0.0) -> void:
	_pose = pose
	_swing_at = -1.0
	if into <= 0.0:
		_player.play(_name_of(pose), BLENDS.get(pose, 0.15))
		return
	_player.play(_name_of(pose), 0.0)
	_player.seek(minf(into, _player.current_animation_length - 0.001), true)


## Moves the clip on by as much as the game has moved on.
func _animate(delta: float, pose: StringName, actor: Node2D) -> void:
	if pose != _pose:
		# A body that began to fall before it came into sight goes on from as far as it has fallen.
		_start(pose, CharacterArt.fallen_for(actor) if pose == &"death" else 0.0)
	var clip: Animation = _player.get_animation(_name_of(pose))
	var at: float = _player.current_animation_position
	var step: float = delta
	match pose:
		&"walk":
			var ground: float = float(clip.get_meta(CharacterModels.GROUND_SPEED, 0.0))
			ground *= CharacterModels.SCALE
			if ground > 0.01:
				var rate: float = _speed_of(actor) / ground
				step = delta * clampf(rate, WALK_RATES.x, WALK_RATES.y)
		&"idle":
			# Asleep without a clip of its own, it does not so much as breathe.
			if _is_dormant(actor):
				step = 0.0
		&"attack", &"sweep":
			var timing: Variant = null if actor == null else actor.get(&"swing_timing")
			var swing: Vector3 = timing if timing is Vector3 else SwingTiming.of(null, 0.0)
			if not SwingTiming.is_swinging(swing):
				step = 0.0
			else:
				if swing.x < _swing_at - 0.3:
					# A new swing begun before the last one's pose was left.
					_player.seek(0.0, true)
					at = 0.0
				_swing_at = swing.x
				var strike: float = float(clip.get_meta(CharacterModels.STRIKE_TIME, 0.0))
				step = maxf(0.0, SwingTiming.clip_time(swing, strike, clip.length) - at)
		&"block", &"guard":
			var hold: float = float(clip.get_meta(CharacterModels.HOLD_TIME, clip.length))
			step = clampf(hold - at, 0.0, delta)
		&"draw":
			# An arrow reached for, nocked and drawn over as long as the bow is drawn, and held at
			# full draw: the first part of the clip, as far as its aim (decision 0072).
			var drawn: float = clampf(_action_of(actor), 0.0, 1.0)
			step = maxf(0.0, drawn * clip.length * DRAW_SHARE - at)
		&"cast":
			# The gathering and the raised hands over the cast, the release as the spell lands.
			var cast: float = clampf(_action_of(actor), 0.0, 1.0)
			step = maxf(0.0, cast * clip.length * CAST_SHARE - at)
		&"hit":
			step = clampf(clip.length - 0.001 - at, 0.0, delta * HIT_RATE)
		&"death", &"dormant":
			step = clampf(clip.length - 0.001 - at, 0.0, delta)
	_player.advance(step)


## How far [param actor] is through a spell or a draw, or below nought for neither.
static func _action_of(actor: Node) -> float:
	var acting: Variant = null if actor == null else actor.get(&"action_timing")
	return float(acting) if acting is float else -1.0


## Whether [param actor] is a sleeper not yet woken.
static func _is_dormant(actor: Node) -> bool:
	var asleep: Variant = null if actor == null else actor.get(&"dormant")
	return asleep is bool and asleep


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


## Holds [param kind] at [param place], dyed [param dye], or nothing there for no kind.
func _hold(place: StringName, kind: StringName, dye: Color = Color.WHITE) -> void:
	if held_at(place) == kind and (not _held.has(place) or _held[place][3] == dye):
		return
	if _held.has(place):
		(_held[place][1] as Node).queue_free()
		_held.erase(place)
	if kind == &"" or not HeldModels.builds(kind):
		return
	var model: PropModels.PropModel = PropModels.model_of(kind)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Held_%s" % place
	node.top_level = true
	node.mesh = model.mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for surface in model.finishes.size():
		node.set_surface_override_material(
			surface, WorldMaterials.prop(model.finishes[surface], model.tints[surface] * dye)
		)
	add_child(node)
	var grip: Transform3D = Transform3D.IDENTITY
	if model.carry == HeldModels.Carry.GRIPPED:
		grip = _grip_in(_hand_of(place), model, TILTS.get(kind, BLADE_TILT))
	_held[place] = [kind, node, grip, dye]


## Stands everything held where this frame's pose puts it.
func _place_held() -> void:
	for place: StringName in _held:
		var held: Array = _held[place]
		var model: PropModels.PropModel = PropModels.model_of(held[0])
		var node: MeshInstance3D = held[1]
		var in_model: Transform3D
		match model.carry:
			HeldModels.Carry.STRAPPED:
				in_model = _strapped(place, model)
			HeldModels.Carry.HUNG:
				in_model = _hung(place, model)
			_:
				in_model = _frame_of(_hand_of(place)) * held[2]
		node.global_transform = global_transform * in_model


## Where a gripped thing sits in the fist of [param hand], worked out once from the idle's
## relaxed hands: the fist closed round its grip just past the wrist, pointing [param tilt]
## radians above straight ahead, its flat facing out from the body. It turns with the hand
## after, so a blade swings as the arm does.
func _grip_in(hand: int, model: PropModels.PropModel, tilt: float) -> Transform3D:
	if not _relaxed.has(hand):
		return Transform3D.IDENTITY
	var frame: Transform3D = _relaxed[hand][0]
	var wrist: Vector3 = frame.origin
	var along: Vector3 = (wrist - (_relaxed[hand][1] as Transform3D).origin).normalized()
	var pointing: Vector3 = Vector3(0.0, sin(tilt), cos(tilt))
	var out: Vector3 = Vector3(signf(wrist.x) if wrist.x != 0.0 else 1.0, 0.0, 0.0)
	var basis: Basis = Basis(pointing.cross(out), pointing, out)
	var held: Transform3D = Transform3D(basis, wrist + along * PALM_REACH - basis * model.grip)
	return frame.affine_inverse() * held


## A shield strapped along the forearm on the side of [param place]: upright, its back on
## the forearm and its face turned out from the chest, so it hangs at the side with the arm
## down and covers the body with the arm raised before it.
func _strapped(place: StringName, model: PropModels.PropModel) -> Transform3D:
	var hand: int = _hand_of(place)
	if hand < 0:
		return Transform3D.IDENTITY
	var wrist: Vector3 = _frame_of(hand).origin
	var elbow: Vector3 = _frame_of(_skeleton.get_bone_parent(hand)).origin
	var strap: Vector3 = elbow.lerp(wrist, 0.6)
	if _pose == &"death":
		# Let go of as the body falls: lying flat on the floor beside the arm, face up.
		var flat: Basis = Basis(Vector3.RIGHT, -PI * 0.5)
		var centre: Vector3 = Vector3(0.0, model.height * 0.5, model.depth * 0.5)
		return Transform3D(flat, Vector3(strap.x, 0.0, strap.z) - flat * centre)
	# Up in a guard, it faces the way the body faces, whatever a blow struck from behind it
	# does to the shoulders; otherwise it faces out from the chest.
	var out: Vector3 = Vector3.BACK
	if not _shield_up:
		var chest: Vector3 = _frame_of(_bones.get("Spine", -1)).origin
		out = Vector3(strap.x - chest.x, 0.0, strap.z - chest.z)
		out = out.normalized() if out.length() > 0.02 else Vector3.BACK
	var basis: Basis = Basis(Vector3.UP.cross(out), Vector3.UP, out)
	# Raised, the fist that holds it is in front of the forearm: the shield is held clear of it.
	var clear: float = ARM_THICKNESS + (PALM_REACH if _shield_up else 0.0)
	return Transform3D(basis, strap + out * clear - basis * model.grip)


## A lantern hung by its ring: from the fist of [param place]'s hand, or from the belt.
func _hung(place: StringName, model: PropModels.PropModel) -> Transform3D:
	var from: Vector3
	if place == HIP:
		from = _frame_of(_bones.get("Hips", -1)).origin + HIP_HANG
	else:
		var hand: int = _hand_of(place)
		var wrist: Vector3 = _frame_of(hand).origin
		var elbow: Vector3 = _frame_of(_skeleton.get_bone_parent(hand)).origin
		from = wrist + (wrist - elbow).normalized() * PALM_REACH
	return Transform3D(Basis.IDENTITY, from - model.grip)


## [param bone]'s pose this frame in the model's space, in metres and unscaled.
func _frame_of(bone: int) -> Transform3D:
	if bone < 0:
		return Transform3D.IDENTITY
	var pose: Transform3D = _to_model * _skeleton.get_bone_global_pose(bone)
	return Transform3D(pose.basis.orthonormalized(), pose.origin)


func _hand_of(place: StringName) -> int:
	return _bones.get("RightHand" if place == RIGHT else "LeftHand", -1)


## [param node]'s transform relative to [param ancestor], from the transforms in between.
static func _local_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var found: Transform3D = Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != ancestor:
		var spatial: Node3D = at as Node3D
		if spatial != null:
			found = spatial.transform * found
		at = at.get_parent()
	return found
