class_name Player
extends CharacterBody2D
## The player actor.
##
## This node only orchestrates. Every rule worth testing lives in
## [code]src/domain/player/[/code] as plain objects: [MovementSolver],
## [StaminaPool], [Facing] and [InteractionSelector]. Keeping the formulas out
## of the scene is what lets Phase 4 combat reuse them and lets the tests assert
## them without building a scene tree.
##
## Facing is tracked separately from velocity on purpose. An actor backing away
## through a doorway while watching a threat is a real situation in this game,
## and blocking and aiming in Phase 4 depend on that separation existing.

## Emitted when the animation state changes. Placeholder art listens to this
## today; a real AnimationTree will listen to it later.
signal state_changed(new_state: State)
## Emitted whenever stamina moves, for meters and audio.
signal stamina_changed(current: float, capacity: float)
## Emitted when the highlighted interaction target changes, for the prompt UI.
signal interaction_target_changed(target: Node)
## Emitted when the actor runs itself out of stamina.
signal exhausted
## Emitted when an exhausted actor can act again.
signal recovered
## Emitted when a swing begins, so art can play an anticipation frame.
signal attack_started(attack: AttackDefinition)
## Emitted when a swing connects with something.
signal attack_landed(target: Node, outcome: DefenceOutcome)
## Emitted when the player dies. The run ends on this.
signal died

enum State { IDLE, WALK, SPRINT, DODGE, ATTACK, BLOCK, STAGGERED, DEAD }

## How far the actor can reach to interact, in pixels. The sensor shape must be
## at least this large or candidates are never seen in the first place.
const INTERACTION_RANGE: float = 22.0

@export var movement_profile: MovementProfile
@export var stamina_profile: StaminaProfile

## The weapon in hand. Phase 5 replaces this with a real inventory item.
@export var weapon: WeaponDefinition

## Carried weight over carrying capacity. 0 is empty, 1 is full, above 1 is
## overloaded. Phase 5 inventory drives this; until then it is a tuning handle.
@export_range(0.0, 3.0, 0.01) var carried_load_ratio: float = 0.0

## Set false to take control away during cutscenes, menus and death.
@export var input_enabled: bool = true

var facing: Facing.Direction = Facing.Direction.SOUTH
var state: State = State.IDLE

var _stamina: StaminaPool
var _dodge_seconds_left: float = 0.0
var _dodge_cooldown_left: float = 0.0
var _interaction_target: Node = null

var _swing: AttackDefinition = null
var _swing_elapsed: float = 0.0
var _swing_landed: bool = false
var _charge_started_at: float = -1.0

@onready var _sensor: Area2D = %InteractionSensor
@onready var _attack_sensor: Area2D = %AttackSensor
@onready var _combat: Combatant = %Combatant


func _ready() -> void:
	if movement_profile == null:
		movement_profile = MovementProfile.new()
		Log.warn("Player", "no MovementProfile assigned, using defaults")
	if stamina_profile == null:
		stamina_profile = StaminaProfile.new()
		Log.warn("Player", "no StaminaProfile assigned, using defaults")

	_stamina = StaminaPool.new(stamina_profile)
	_stamina.exhausted.connect(func() -> void: exhausted.emit())
	_stamina.recovered.connect(func() -> void: recovered.emit())
	_emit_stamina()

	_combat.died.connect(_on_died)
	_combat.staggered.connect(func() -> void: _cancel_actions())


func _physics_process(delta: float) -> void:
	_dodge_cooldown_left = maxf(0.0, _dodge_cooldown_left - delta)

	if _combat.is_dead():
		velocity = MovementSolver.solve(
			velocity, Vector2.ZERO, movement_profile, false, carried_load_ratio, delta
		)
		move_and_slide()
		return

	if _combat.get_stagger().is_staggered():
		_process_staggered(delta)
		return

	var steering: Vector2 = _read_steering()
	var before: float = _stamina.get_current()

	if _swing != null:
		_process_swing(steering, delta)
	elif _dodge_seconds_left > 0.0:
		_process_dodge(delta)
	else:
		_process_guard()
		_process_walking(steering, delta)
		_try_start_dodge(steering)

	_stamina.tick(delta)
	if not is_equal_approx(before, _stamina.get_current()):
		_emit_stamina()

	move_and_slide()
	_update_facing(steering)
	_update_interaction_target()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not _combat.can_act():
		return

	if event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("attack"):
		# Charging begins on press. Which swing it becomes is decided on release,
		# so a tap is a light slash and a hold commits to a heavy one.
		_charge_started_at = _now()
	elif event.is_action_released("attack"):
		_release_swing()


## Current stamina pool, shared by sprinting, dodging and combat.
func get_stamina() -> StaminaPool:
	return _stamina


## Health, stagger and guard.
func get_combatant() -> Combatant:
	return _combat


## Whether a swing is in progress.
func is_attacking() -> bool:
	return _swing != null


## Whether the guard is raised, protecting or mid recovery.
func is_guarding() -> bool:
	var guard: GuardState = _combat.get_guard()
	return guard != null and guard.is_raised()


## Takes a blow. Routed through [Combatant] so the player is hurt by exactly the
## same rules as everything else.
func receive_attack(packet: DamagePacket) -> DefenceOutcome:
	return _combat.receive(packet, get_facing_vector(), _stamina)


## Whether the actor is mid dodge. Phase 4 uses this for invulnerability frames.
func is_dodging() -> bool:
	return _dodge_seconds_left > 0.0


## The interactable currently highlighted, or [code]null[/code].
func get_interaction_target() -> Node:
	return _interaction_target


## Unit vector for the direction currently faced.
func get_facing_vector() -> Vector2:
	return Facing.to_vector(facing)


## Triggers the highlighted interactable, if there is one.
func interact() -> bool:
	if _interaction_target == null:
		return false
	if not _interaction_target.has_method("interact"):
		return false
	_interaction_target.call("interact", self)
	return true


func _read_steering() -> Vector2:
	if not input_enabled:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_up", "move_down")


## Raises or lowers the guard to match the button.
##
## Raising is what opens the parry window, so this is deliberately edge driven:
## holding the button does not keep re-raising and re-earning a window.
func _process_guard() -> void:
	var guard: GuardState = _combat.get_guard()
	if guard == null:
		return

	var wants_guard: bool = input_enabled and Input.is_action_pressed("block")
	if wants_guard and not guard.is_raised():
		guard.raise_guard(_now())
	elif not wants_guard and guard.is_raised():
		guard.lower_guard()


## Turns a held attack button into a swing.
func _release_swing() -> void:
	if _charge_started_at < 0.0 or weapon == null or _swing != null:
		return

	var held: float = _now() - _charge_started_at
	_charge_started_at = -1.0

	var attack: AttackDefinition = weapon.swing_for(held)
	if attack == null or not _stamina.try_spend(attack.stamina_cost):
		return

	# Swinging drops the guard. A weapon cannot be in two places at once.
	var guard: GuardState = _combat.get_guard()
	if guard != null:
		guard.lower_guard()

	_swing = attack
	_swing_elapsed = 0.0
	_swing_landed = false
	_set_state(State.ATTACK)
	attack_started.emit(attack)


## Runs the current swing, landing it once when the active window opens.
func _process_swing(steering: Vector2, delta: float) -> void:
	_swing_elapsed += delta

	if not _swing_landed and _swing.is_active_at(_swing_elapsed):
		_swing_landed = true
		_land_swing()

	# Attacks commit the actor rather than rooting it, so positioning still
	# matters but a swing is not a decision to stand still.
	var throttled: Vector2 = steering * weapon.attack_move_multiplier
	velocity = MovementSolver.solve(
		velocity, throttled, movement_profile, false, carried_load_ratio, delta
	)

	if _swing.phase_at(_swing_elapsed) == AttackDefinition.Phase.DONE:
		_swing = null
		_set_state(State.IDLE)


## Applies the swing to whatever it connects with.
func _land_swing() -> void:
	var candidates: Array[Node] = []
	var positions: PackedVector2Array = PackedVector2Array()

	for body in _attack_sensor.get_overlapping_bodies():
		if body == self or not body.has_method("receive_attack"):
			continue
		candidates.append(body)
		positions.append(body.global_position)

	var index: int = HitResolver.nearest_connecting_index(
		global_position, get_facing_vector(), _swing, positions, 6.0
	)
	if index == HitResolver.NONE:
		return

	var packet: DamagePacket = _swing.make_packet(global_position)
	var outcome: DefenceOutcome = candidates[index].call("receive_attack", packet)

	# A parried swing turns straight back on the attacker, which is the whole
	# reward for the parry.
	if outcome != null and outcome.kind == DefenceOutcome.Kind.PARRIED:
		_combat.get_stagger().accumulate(outcome.attacker_stagger)

	attack_landed.emit(candidates[index], outcome)


func _process_staggered(delta: float) -> void:
	_cancel_actions()
	velocity = MovementSolver.solve(
		velocity, Vector2.ZERO, movement_profile, false, carried_load_ratio, delta
	)
	_stamina.tick(delta)
	move_and_slide()
	_set_state(State.STAGGERED)


## Drops everything in progress. Used on stagger and death.
func _cancel_actions() -> void:
	_swing = null
	_charge_started_at = -1.0
	_dodge_seconds_left = 0.0
	var guard: GuardState = _combat.get_guard()
	if guard != null:
		guard.lower_guard()


func _on_died() -> void:
	_cancel_actions()
	input_enabled = false
	_set_state(State.DEAD)
	Log.info("Player", "died on floor %d" % RunState.floor_number)
	died.emit()


## Seconds since the scene started, as the clock for guard and charge timing.
func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _process_walking(steering: Vector2, delta: float) -> void:
	var guarding: bool = is_guarding()
	# A raised guard is a commitment: it rules out sprinting, and slows the
	# actor to whatever the weapon allows. Backing away behind a shield has to
	# be slower than simply running.
	var sprinting: bool = not guarding and _wants_to_sprint(steering)
	if sprinting:
		# Draining is allowed to empty the pool, which is how sprinting drives
		# an actor into exhaustion rather than stopping politely at one point.
		_stamina.drain(stamina_profile.sprint_cost_per_second * delta)

	var throttled: Vector2 = steering
	if guarding and weapon != null:
		throttled = steering * weapon.block_move_multiplier

	velocity = MovementSolver.solve(
		velocity, throttled, movement_profile, sprinting, carried_load_ratio, delta
	)

	if guarding:
		_set_state(State.BLOCK)
	elif steering == Vector2.ZERO:
		_set_state(State.IDLE)
	else:
		_set_state(State.SPRINT if sprinting else State.WALK)


func _process_dodge(delta: float) -> void:
	_dodge_seconds_left = maxf(0.0, _dodge_seconds_left - delta)
	velocity = MovementSolver.solve_dodge(velocity, movement_profile, delta)
	_set_state(State.DODGE)


func _try_start_dodge(steering: Vector2) -> void:
	if not input_enabled or not Input.is_action_just_pressed("dodge"):
		return
	if _dodge_cooldown_left > 0.0:
		return
	if not _stamina.try_spend(stamina_profile.dodge_cost):
		return

	# The dodge commits to a direction. Without steering it goes where the
	# actor is already facing, so it is never a free reposition.
	var direction: Vector2 = (
		steering.normalized() if steering != Vector2.ZERO else get_facing_vector()
	)
	velocity = direction * movement_profile.dodge_speed
	_dodge_seconds_left = movement_profile.dodge_duration
	_dodge_cooldown_left = movement_profile.dodge_cooldown
	facing = Facing.from_vector(direction, facing)
	_set_state(State.DODGE)


func _wants_to_sprint(steering: Vector2) -> bool:
	if not input_enabled or steering == Vector2.ZERO:
		return false
	if not Input.is_action_pressed("sprint"):
		return false
	return not _stamina.is_exhausted()


func _update_facing(steering: Vector2) -> void:
	# Facing follows steering rather than velocity, so momentum from a dodge or
	# a shove does not spin the character around.
	if _dodge_seconds_left > 0.0 or steering == Vector2.ZERO:
		return
	facing = Facing.from_vector_stable(steering, facing)


func _update_interaction_target() -> void:
	var candidates: Array[Node] = []
	var positions: PackedVector2Array = PackedVector2Array()

	for area in _sensor.get_overlapping_areas():
		if not area.has_method("can_interact"):
			continue
		if not area.call("can_interact", self):
			continue
		candidates.append(area)
		positions.append(area.global_position)

	var index: int = InteractionSelector.pick_best_index(
		global_position, get_facing_vector(), positions, INTERACTION_RANGE
	)
	var chosen: Node = null if index == InteractionSelector.NONE else candidates[index]

	if chosen != _interaction_target:
		_interaction_target = chosen
		interaction_target_changed.emit(chosen)


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	state = new_state
	state_changed.emit(new_state)


func _emit_stamina() -> void:
	stamina_changed.emit(_stamina.get_current(), _stamina.get_capacity())
