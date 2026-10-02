class_name Enemy
extends CharacterBody2D
## A creature that hunts by what it can actually perceive.
##
## The rule this class exists to keep: **nothing here reads the player's
## position in order to decide anything.** The only place a live position is
## touched is the single call to [method EnemyPerception.sense], which decides
## for itself whether the creature is allowed to know it. Movement then steers
## towards [method EnemyPerception.get_last_known_position], which is stale by
## design.
##
## That is what lets a player break line of sight, close a door, or step out of
## the light and have the creature walk to where they used to be.
##
## The AI is a small explicit state machine, per the repository rules. Beehave
## comes later, if and when this outgrows itself.

## Emitted when the creature dies, carrying where it fell.
signal died(at_position: Vector2)
## Emitted on each state change, for art and audio.
signal state_changed(new_state: State)

enum State { IDLE, INVESTIGATE, CHASE, ATTACK, STAGGERED, DEAD }

## Perception runs at this many ticks per second rather than every frame. The
## sweep is cheap but a floor holds many creatures, and nothing about sight
## changes meaningfully inside a sixtieth of a second.
const SENSE_HZ: float = 10.0

## Every creature on a floor joins this group, for anything that shows something about
## them, such as their health bars.
const GROUP: StringName = &"creature"

## How close counts as having reached a last known position.
const ARRIVAL_DISTANCE: float = 32.0

## How fast an idle creature sweeps its gaze, in radians per second.
##
## Slow on purpose. A creature that never looks around is a permanent blind spot
## a player could walk past forever; one that spins is impossible to read. This
## speed makes timing a crossing a real decision.
const SCAN_SPEED: float = 0.9

## How far either side of its resting facing an idle creature looks.
const SCAN_ARC: float = 0.7

## How close a creature will hold while it has no swing ready, as a share of its
## own reach. Above one, so it waits just outside the range it would be hit at.
const HOLD_RATIO: float = 1.25

## How much of that holding is sideways rather than backwards. Mostly sideways,
## so it circles rather than retreats and stays something to be dealt with.
const CIRCLE_BIAS: float = 0.85

## How hard it gives ground while circling.
const GIVE_GROUND: float = 0.45

@export var definition: EnemyDefinition

## Stable index assigned by [FloorBuilder] in spawn order, handed to the corpse
## so what a body holds depends on which body it is rather than on when it died.
var loot_source_id: int = 0

## Where the creature is in a swing, for the 3D view to play the swing to match; see
## [SwingTiming].
var swing_timing: Vector3:
	get:
		if not _swinging or definition == null:
			return SwingTiming.of(null, 0.0)
		return SwingTiming.of(definition.attack, _swing_elapsed)

var state: State = State.IDLE

var _perception: EnemyPerception = EnemyPerception.new()
var _stamina: StaminaPool
var _facing: Vector2 = Vector2.DOWN
var _resting_facing: Vector2 = Vector2.DOWN
var _scan_phase: float = 0.0
var _sense_accumulator: float = 0.0
var _attack_cooldown_left: float = 0.0

## Which way round this creature works while it waits. Fixed per creature, so
## two of them do not orbit in lockstep.
var _circle_direction: float = 1.0
var _swing_elapsed: float = 0.0
var _swinging: bool = false
var _swing_landed: bool = false
var _footstep_timer: float = 0.0
var _controller: VisibilityController = null
var _bus: NoiseBus = null

## The node whose position is offered to perception each tick.
##
## Deliberately named a candidate rather than a target: it is what the creature
## is allowed to try to perceive, not what it knows. Nothing outside
## [method _sense] may read it.
var _sense_candidate: Node2D = null

@onready var _combat: Combatant = %Combatant
@onready var _attack_sensor: Area2D = %AttackSensor
@onready var _corpse: Corpse = %Corpse


func _ready() -> void:
	if definition == null:
		definition = EnemyDefinition.new()
		Log.warn("Enemy", "no EnemyDefinition assigned, using defaults")

	add_to_group(GROUP)
	_apply_definition()
	_corpse.loot_table = definition.loot_table
	_corpse.source_id = loot_source_id
	_controller = VisibilityController.find(self)
	_bus = NoiseBus.find(self)
	if _bus != null:
		_bus.noise_emitted.connect(_on_noise)

	# Each creature senses on its own offset tick, so a room full of them does
	# not all do their work on the same frame. Derived from the node path rather
	# than drawn at random, because the engineering rules forbid an unseeded
	# source and a floor must replay identically from its seed.
	var spread: int = absi(DeterministicRng.fnv1a_64(str(get_path())) % 1000)
	_sense_accumulator = float(spread) * 0.001 / SENSE_HZ
	_scan_phase = float(spread) * 0.001 * TAU
	_circle_direction = 1.0 if spread % 2 == 0 else -1.0

	_combat.died.connect(_on_died)
	_combat.staggered.connect(_on_staggered)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	_attack_cooldown_left = maxf(0.0, _attack_cooldown_left - delta)
	_stamina.tick(delta)

	if _combat.get_stagger().is_staggered():
		_process_staggered(delta)
		return

	_sense(delta)

	if _swinging:
		_process_swing(delta)
	else:
		_process_behaviour(delta)

	_emit_footsteps(delta)
	move_and_slide()


## What this creature currently knows. Read-only for anything outside it.
func get_perception() -> EnemyPerception:
	return _perception


## Health, stagger and guard.
func get_combatant() -> Combatant:
	return _combat


func get_stamina() -> StaminaPool:
	return _stamina


## Which way it is looking.
func get_facing_vector() -> Vector2:
	return _facing


## Points the creature somewhere. Becomes the centre of its idle gaze sweep.
func set_facing(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		return
	_facing = direction.normalized()
	_resting_facing = _facing


## Offers [param node] as the thing this creature may try to perceive.
##
## Handing it over does not tell the creature anything. Whether any of it is
## ever known depends entirely on light, line of sight, range and noise.
func set_sense_candidate(node: Node2D) -> void:
	_sense_candidate = node


## Takes a blow. The same entry point every combatant exposes.
func receive_attack(packet: DamagePacket) -> DefenceOutcome:
	# Being hit tells a creature where the blow came from, whatever it can see.
	_perception.hear(
		global_position,
		NoiseEvent.new(packet.origin, 1600.0, &"struck"),
		definition.perception_profile,
		_segments()
	)
	return _combat.receive(packet, _facing, _stamina)


func _apply_definition() -> void:
	if definition.movement_profile == null:
		definition.movement_profile = MovementProfile.new()
	if definition.stamina_profile == null:
		definition.stamina_profile = StaminaProfile.new()
	if definition.perception_profile == null:
		definition.perception_profile = PerceptionProfile.new()

	_stamina = StaminaPool.new(definition.stamina_profile)

	_combat.health_capacity = definition.health
	_combat.resistances = definition.resistances
	_combat.block_profile = definition.block_profile
	_combat.stagger_threshold = definition.stagger_threshold
	_combat.stagger_decay = definition.stagger_decay
	_combat.stagger_duration = definition.stagger_duration


## The one place a live position is offered to this creature.
func _sense(delta: float) -> void:
	_sense_accumulator += delta
	var interval: float = 1.0 / SENSE_HZ
	if _sense_accumulator < interval:
		return
	if _sense_candidate == null or not is_instance_valid(_sense_candidate):
		return

	var elapsed: float = _sense_accumulator
	_sense_accumulator = 0.0
	_perception.sense(
		global_position,
		_facing,
		_sense_candidate.global_position,
		definition.perception_profile,
		_segments(),
		_lights(),
		elapsed
	)


## Steers on what is known, never on what is true.
func _process_behaviour(delta: float) -> void:
	if not _perception.has_last_known():
		_idle(delta)
		return

	var goal: Vector2 = _perception.get_last_known_position()
	var to_goal: Vector2 = goal - global_position
	var distance: float = to_goal.length()

	if _try_attack(distance):
		return

	# Nothing ready to swing with, and close enough to be hit. Give ground and
	# work round rather than standing in the player's face waiting for a
	# cooldown, which is what made a fight into walking up and pressing attack
	# until one of you fell over. Backing off forces the player to close the
	# distance again, and a re-approach is a moment they have to time.
	if _is_holding_off() and distance < _reach() * HOLD_RATIO:
		_circle(to_goal / distance, delta)
		_set_state(State.CHASE if _perception.is_target_visible() else State.INVESTIGATE)
		return

	if distance <= ARRIVAL_DISTANCE:
		# Arrived at the last known position and found nothing. Stand and look.
		_idle(delta)
		_set_state(State.INVESTIGATE)
		return

	var steering: Vector2 = to_goal / distance
	_facing = steering
	velocity = MovementSolver.solve(
		velocity, steering, definition.movement_profile, false, 0.0, delta
	)
	_set_state(State.CHASE if _perception.is_target_visible() else State.INVESTIGATE)


## Whether this creature has no swing ready and should not be standing in reach.
func _is_holding_off() -> bool:
	return _attack_cooldown_left > 0.0 and definition.attack != null


func _reach() -> float:
	return 0.0 if definition.attack == null else definition.attack.reach


## Gives ground and works round, while waiting for a swing to come back.
##
## Mostly sideways and partly backwards, so the creature stays a threat rather
## than fleeing, and so two of them do not end up stacked on the same spot. Which
## way round is fixed per creature and derived from its node path, because the
## engineering rules forbid an unseeded source and a floor must replay
## identically from its seed.
func _circle(towards: Vector2, delta: float) -> void:
	var sideways: Vector2 = towards.orthogonal() * _circle_direction
	var steering: Vector2 = (sideways * CIRCLE_BIAS - towards * GIVE_GROUND).normalized()
	# Still facing the player while it backs away. A creature that turns its back
	# is a creature that cannot punish the approach it is inviting.
	_facing = towards
	velocity = MovementSolver.solve(
		velocity, steering, definition.movement_profile, false, 0.0, delta
	)


func _idle(delta: float) -> void:
	velocity = MovementSolver.solve(
		velocity, Vector2.ZERO, definition.movement_profile, false, 0.0, delta
	)
	# Sweeping its gaze rather than staring, so a player has to time a crossing
	# instead of walking past a permanent blind spot.
	_scan_phase += delta * SCAN_SPEED
	_facing = _resting_facing.rotated(sin(_scan_phase) * SCAN_ARC)
	if state != State.INVESTIGATE:
		_set_state(State.IDLE)


## Starts a swing when something is close enough to hit.
func _try_attack(distance_to_goal: float) -> bool:
	if definition.attack == null or _attack_cooldown_left > 0.0:
		return false
	var engage: float = definition.attack.reach * definition.engage_ratio
	if distance_to_goal > engage:
		return false
	if not _stamina.try_spend(definition.attack.stamina_cost):
		return false

	_swinging = true
	_swing_elapsed = 0.0
	_swing_landed = false
	_attack_cooldown_left = definition.attack_cooldown
	_set_state(State.ATTACK)
	NoiseBus.announce(self, global_position, 400.0, &"swing")
	return true


func _process_swing(delta: float) -> void:
	_swing_elapsed += delta
	velocity = MovementSolver.solve(
		velocity, Vector2.ZERO, definition.movement_profile, false, 0.0, delta
	)

	if not _swing_landed and definition.attack.is_active_at(_swing_elapsed):
		_swing_landed = true
		_land_swing()

	if definition.attack.phase_at(_swing_elapsed) == AttackDefinition.Phase.DONE:
		_swinging = false
		_set_state(State.IDLE)


## Applies the swing to whatever it physically touches.
##
## This uses the attack sensor rather than perception on purpose: a swing
## connects with what is actually in front of the creature, which is a physical
## question rather than a question of knowledge.
func _land_swing() -> void:
	var candidates: Array[Node] = []
	var positions: PackedVector2Array = PackedVector2Array()

	for body in _attack_sensor.get_overlapping_bodies():
		if body == self or not body.has_method("receive_attack"):
			continue
		candidates.append(body)
		positions.append(body.global_position)

	var index: int = HitResolver.nearest_connecting_index(
		global_position, _facing, definition.attack, positions, HitResolver.BODY_RADIUS
	)
	if index == HitResolver.NONE:
		return

	var outcome: DefenceOutcome = candidates[index].call(
		"receive_attack", definition.attack.make_packet(global_position)
	)
	if outcome != null and outcome.kind == DefenceOutcome.Kind.PARRIED:
		# Parried. The reward for the player's timing is this opening.
		_combat.get_stagger().force_stagger(outcome.attacker_stagger * 0.012)
	NoiseBus.announce(self, global_position, 520.0, &"impact")


func _process_staggered(delta: float) -> void:
	_swinging = false
	velocity = MovementSolver.solve(
		velocity, Vector2.ZERO, definition.movement_profile, false, 0.0, delta
	)
	_set_state(State.STAGGERED)
	move_and_slide()


## Heavier creatures announce themselves as they move, so a player can hear
## something coming before seeing it.
func _emit_footsteps(delta: float) -> void:
	if definition.footstep_loudness <= 0.0 or velocity.length() < 32.0:
		return
	_footstep_timer -= delta
	if _footstep_timer > 0.0:
		return
	_footstep_timer = 0.45
	NoiseBus.announce(self, global_position, definition.footstep_loudness, &"footstep")


func _on_noise(event: NoiseEvent) -> void:
	if event.source == self or state == State.DEAD:
		return
	_perception.hear(global_position, event, definition.perception_profile, _segments())


func _on_staggered() -> void:
	_swinging = false


func _on_died() -> void:
	_set_state(State.DEAD)
	velocity = Vector2.ZERO
	# Collision is dropped so a corpse is not a wall the player fights past.
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	NoiseBus.announce(self, global_position, 600.0, &"death")
	# The body becomes searchable only now. A lootable corpse that existed
	# before the kill would show up in interaction targeting mid fight.
	_corpse.activate(definition.display_name)
	died.emit(global_position)


func _segments() -> PackedVector2Array:
	return PackedVector2Array() if _controller == null else _controller.get_segments()


func _lights() -> Array[LightSource]:
	var empty: Array[LightSource] = []
	return empty if _controller == null else _controller.get_lights()


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	state = new_state
	state_changed.emit(new_state)
