class_name NetDelver
extends CharacterBody2D
## A player's delver in an instance (decisions 0053 and 0055).
##
## The instance server decides where it is. It moves only in Netfox's rollback tick, by
## [DelverStep] from the input its player sent, against the same walls, doors and furniture as
## offline. The player's own machine runs the same tick ahead of the server's answer, so moving
## feels immediate, and winds back to the answer when it comes.
##
## It fights by the offline rules ([DelverActions]): swinging, guarding and dodging are part of its
## rollback state, so its own player feels them at once. Where a blow lands, and what it does, the
## instance server alone decides, once a swing, when its blow can land, through the same
## [Combatant] as offline. What the server decides that changes how the delver moves, a guard
## costing stamina, a stagger, a death, is written down against the tick it happened on, so every
## running of that tick, the server's own and its player's, gives the same answer.
##
## Its state goes to the server and to its own player only: Netfox's visibility filter keeps it
## from everyone else. Other players learn of it through what they can see ([SightLedger]), as a
## [RemoteDelver], never as this.
##
## The 3D view draws it as it draws the offline delver: it answers the same questions about
## facing, pose and what it holds.

## On the instance server: it fell, struck last by [param source] ("player:" and an account,
## "creature:" and what it was, "trap", or nothing).
signal fell(source: String)
## On the instance server: it was struck by [param source].
signal struck(source: String)
## On the instance server: something it does not see for itself changed how it moves: a stagger,
## a death, a guard that cost stamina. For its player's machine to be told.
signal moved_by(tick: int, kind: StringName, amount: float)
## On the instance server: an arrow of [param kind] it loosed stopped at [param at], for the server
## to leave lying there if it fell whole. Decision 0070.
signal arrow_stopped(kind: AmmoItem, at: Vector2)

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
## The light a delver carries when told nothing else: a pitch torch, as offline.
const LIGHT: String = "res://src/resources/items/lights/pitch_torch.tres"

## Where a carried torch sits: chest height, as offline.
const TORCH_OFFSET: Vector2 = Vector2(0.0, -24.0)

## Where another player looks for this delver, from its feet: it is seen when any of these is,
## so it is not revealed or hidden by one pixel straddling a doorway.
const SIGHT_POINTS: PackedVector2Array = [
	Vector2(0.0, 0.0),
	Vector2(0.0, -20.0),
	Vector2(0.0, -40.0),
	Vector2(-14.0, -20.0),
	Vector2(14.0, -20.0),
]

## How far a delver reaches to open a door, as offline.
const REACH: float = 88.0

## How far its steps carry, and a swing, as offline.
const SPRINT_LOUDNESS: float = 600.0
const WALK_LOUDNESS: float = 272.0
const SWING_LOUDNESS: float = 380.0

## How long what the server decided is remembered by tick, in ticks: longer than any rollback.
const KEPT_TICKS: int = 256

## A tick no event has reached: the far future.
const NEVER: int = 1 << 40

@export var movement_profile: MovementProfile
@export var stamina_profile: StaminaProfile

## The peer who steers it.
var peer_id: int = 1
## Whose it is and the name other players see, from the ticket that let them in.
var account_id: String = ""
var username: String = ""

## Rollback state: how it faces, how much stamina it has, and whether its torch burns. Its swing,
## guard and dodge are its [DelverActions]'.
var facing: Facing.Direction = Facing.Direction.SOUTH
var torch_lit: bool = true
var stamina_state: Vector3:
	get:
		return _pool().to_vector()
	set(value):
		_pool().from_vector(value)
## And its mana, which a focus spends (decision 0071): rollback state like its stamina, its
## capacity its class's.
var mana: ManaPool = ManaPool.new()
var mana_state: Vector2:
	get:
		return mana.to_vector()
	set(value):
		mana.from_vector(value)

## Whether it sprinted on its last tick, for the picture.
var sprinting: bool = false
## Whether it is dead: decided by the instance server, and told to its player.
var dead: bool = false

## What its gear does to it; see [method equip].
var effects: LoadoutEffects = LoadoutEffects.new()

## The body it is drawn as, by its class, and the colours it is worn in (decision 0072).
var body: StringName = &"player"
var look: CharacterLook = CharacterLook.new()
## How far through a spell being cast or a bow being drawn, from nought to one, or below nought
## for neither, as the offline delver says it.
var action_timing: float:
	get:
		if _actions == null:
			return -1.0
		var spell: SpellDefinition = DelverActions.spell_of(effects, _actions.cast_spell)
		if spell != null:
			var cast: float = float(_actions.cast_ticks) * NetworkTime.ticktime
			return clampf(cast / maxf(spell.cast_time, 0.01), 0.0, 1.0)
		if _actions.is_drawing(effects):
			var held: float = float(_actions.charge_ticks) * NetworkTime.ticktime
			return clampf(held / maxf(effects.weapon.heavy_hold_time, 0.01), 0.0, 1.0)
		return -1.0

## What it holds, for the 3D view, which asks the offline delver the same.
var light_item: LightItem = null
var weapon: ItemDefinition = null
var shield: ItemDefinition = null
var held_dyes: Dictionary = {}
var climb_height: float = 0.0
var swing_timing: Vector3:
	get:
		if _actions == null:
			return SwingTiming.of(null, 0.0)
		return SwingTiming.of(
			_actions.current_attack(effects), _actions.swing_seconds(NetworkTime.ticktime)
		)

## Its own faint glow: lets its own player see their silhouette, and shows it to nobody else.
var glow: LightSource = null

## On the instance server: takes one arrow for its bow out of its player's bag, and says of what
## kind, or null when there is none. The server's, which keeps the bag. Decision 0070.
var spend_ammo: Callable = Callable()

var _stamina: StaminaPool = null
var _torch: Torch = null

## What the server decided, by tick: stamina a guard cost, and when a stagger and a death began
## and a stagger ends; and, from decision 0071, the ticks a blow held its mana back, mana a
## draught put back, and when a slow began and ends and how much speed it leaves.
var _drains: Dictionary = {}
var _rests: Dictionary = {}
var _mana_gains: Dictionary = {}
var _snare_from: int = NEVER
var _snare_until: int = NEVER
var _snare_keeps: float = 1.0
## The last cast whose spell has been landed, so each lands once.
var _landed_cast: int = 0
var _stagger_from: int = NEVER
var _stagger_until: int = NEVER
var _dead_from: int = NEVER
## The last swing whose blow has been landed, so each lands once.
var _landed_swing: int = 0
## Who struck it last, for whoever asks who killed it.
var _last_source: String = ""
var _footstep_timer: float = 0.0

@onready var _input: DelverInput = $Input
@onready var _actions: DelverActions = $Actions
@onready var _rollback: RollbackSynchronizer = $RollbackSynchronizer
@onready var _combat: Combatant = %Combatant
@onready var _attack_sensor: Area2D = %AttackSensor


func _enter_tree() -> void:
	# Before the synchronizer reads who owns what: the input is the player's, the rest the
	# server's.
	$Input.set_multiplayer_authority(peer_id)


func _ready() -> void:
	_torch = (load(TORCH_SCENE) as PackedScene).instantiate()
	_torch.name = "Torch"
	_torch.position = TORCH_OFFSET
	_torch.carried_flame = &"sconce_flame"
	add_child(_torch)
	if effects.light == null and effects.weapon == null:
		effects.light = load(LIGHT) as LightItem
	_show_kit()
	var profile: VisionProfile = VisionProfile.new()
	glow = LightSource.new(global_position, profile.personal_glow_radius)
	glow.dazzles = false
	# Drawn only where something draws: the instance server draws nothing.
	if not multiplayer.is_server():
		var look: DelverLook = DelverLook.new()
		look.name = "Look"
		add_child(look)
	# Only its own player and the server hear of its state.
	_rollback.visibility_filter.default_visibility = false
	_rollback.visibility_filter.set_visibility_for(peer_id, true)
	_rollback.visibility_filter.update_visibility()
	_combat.staggered.connect(_on_staggered)
	_combat.died.connect(_on_died)


## Whether this machine steers it.
func is_mine() -> bool:
	return peer_id == multiplayer.get_unique_id()


## The input its player fills.
func get_input() -> DelverInput:
	return _input


func get_stamina() -> StaminaPool:
	return _pool()


func get_torch() -> Torch:
	return _torch


func get_combatant() -> Combatant:
	return _combat if _combat != null else get_node_or_null("%Combatant") as Combatant


## Who struck it last.
func last_struck_by() -> String:
	return _last_source


## Gives it what [param worn] does to it: the weapon it swings, the shield or light it holds, how
## its armour slows it and what it resists. The same on the instance server and on its player's
## machine, which works its steps out by them.
func equip(worn: LoadoutEffects) -> void:
	effects = worn if worn != null else LoadoutEffects.new()
	if is_node_ready():
		_show_kit()


## Where another player looks for it, in world space.
func sight_points() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for offset in SIGHT_POINTS:
		points.append(global_position + offset)
	return points


func get_facing_vector() -> Vector2:
	return Facing.to_vector(facing)


func is_carrying_torch() -> bool:
	return light_item != null


func is_guarding() -> bool:
	return _actions != null and _actions.guard_up


## The pose to draw, as the offline delver is drawn: fallen, rocked, casting, drawing a bow,
## swinging, behind its guard, walking or standing.
func pose() -> StringName:
	if dead:
		return &"death"
	if is_staggered_at(NetworkTime.tick):
		return &"hit"
	var acting: StringName = _hands_pose()
	if acting != &"":
		return acting
	return &"walk" if velocity.length() > movement_profile.stop_threshold else &"idle"


## What its hands are doing, as a pose: casting, drawing a bow, swinging or guarding; or nothing.
func _hands_pose() -> StringName:
	if _actions == null:
		return &""
	if _actions.cast_spell >= 0:
		return &"cast"
	if _actions.is_drawing(effects):
		return &"draw"
	if _actions.swing != DelverActions.Swing.NONE:
		return &"attack"
	return &"block" if _actions.guard_up else &""


## Whether a stagger holds it on [param tick].
func is_staggered_at(tick: int) -> bool:
	return tick >= _stagger_from and tick < _stagger_until


## Takes something the instance server decided about its movement, written against [param tick]:
## a stagger of [param amount] ticks, a death, or stamina a guard cost. On its player's machine,
## as the server tells it; on the server, as it decides.
func take_effect(tick: int, kind: StringName, amount: float) -> void:
	match kind:
		&"stagger":
			_stagger_from = tick
			_stagger_until = tick + maxi(1, roundi(amount))
		&"death":
			_dead_from = mini(_dead_from, tick)
			dead = true
		&"drain":
			_drains[tick] = float(_drains.get(tick, 0.0)) + amount
		&"rest":
			_rests[tick] = true
		&"mana":
			_mana_gains[tick] = float(_mana_gains.get(tick, 0.0)) + amount
		&"snare":
			# Ticks it holds in the whole part, and the share of speed it leaves in the rest.
			_snare_from = tick
			_snare_until = tick + maxi(1, floori(amount))
			_snare_keeps = clampf(amount - floorf(amount), 0.0, 1.0)


## On the instance server: puts back [param amount] mana, as a mana draught does, written against
## the tick about to run so its player's machine agrees.
func grant_mana(amount: float) -> void:
	if amount > 0.0:
		_decide(&"mana", amount)


## Takes a blow, on the instance server: routed through [Combatant], as everything is hurt. A
## player's machine decides nothing of the kind, and answers nothing.
func receive_attack(packet: DamagePacket) -> DefenceOutcome:
	if dead or not multiplayer.is_server():
		return null
	# Worked out against a copy of its stamina: what a guard costs is written against the tick, so
	# it is spent inside the rollback tick that every running of it agrees on.
	var guarded: StaminaPool = StaminaPool.new(stamina_profile)
	guarded.from_vector(_pool().to_vector())
	# Who struck is noted before the blow lands: a blow that kills says who killed as it falls,
	# so the first blow being the last still names its striker.
	if not packet.source.is_empty():
		_last_source = packet.source
	var outcome: DefenceOutcome = _combat.receive(packet, get_facing_vector(), guarded)
	if outcome != null and outcome.stamina_cost > 0.0:
		_decide(&"drain", outcome.stamina_cost)
	# Struck, its mana is held back and its meditation broken (decision 0071).
	_decide(&"rest", 0.0)
	# A blow that slows, a frost nova's or a web's, slows only if it got through.
	if packet.snare_seconds > 0.0 and (outcome == null or not outcome.is_defended()):
		var held: int = ceili(packet.snare_seconds / NetworkTime.ticktime)
		_decide(&"snare", float(held) + clampf(packet.snare_keeps, 0.0, 0.999))
	if not packet.source.is_empty():
		struck.emit(packet.source)
	return outcome


## On the instance server, after every network tick loop: raises or lowers the guard to match,
## lands a swing whose blow can land, and makes the noise its steps make.
func after_ticks(delta: float) -> void:
	if dead:
		return
	_sync_guard()
	_land_due_blow()
	_land_due_cast()
	_emit_footsteps(delta)
	_forget_old(NetworkTime.tick - KEPT_TICKS)


func _rollback_tick(delta: float, tick: int, _is_fresh: bool) -> void:
	var drain: float = _drains.get(tick, 0.0)
	if drain > 0.0:
		_pool().drain(drain)
	if _rests.has(tick):
		mana.interrupt()
		_actions.break_meditation()
	var gained: float = _mana_gains.get(tick, 0.0)
	if gained > 0.0:
		mana.restore(gained)
	var down: bool = tick >= _dead_from
	var rocked: bool = is_staggered_at(tick)
	var step: DelverActions.Step = _actions.tick(
		_input,
		get_facing_vector(),
		effects,
		_pool(),
		movement_profile,
		stamina_profile,
		delta,
		not (down or rocked),
		mana,
		_input.torch_on and light_item != null
	)
	torch_lit = _input.torch_on and light_item != null
	if down:
		velocity = Vector2.ZERO
		return
	if step.dodging:
		if step.dodge_velocity != Vector2.ZERO:
			velocity = step.dodge_velocity
			facing = Facing.from_vector(step.dodge_velocity, facing)
		velocity = MovementSolver.solve_dodge(velocity, movement_profile, delta)
		_pool().tick(delta)
	else:
		var gait: DelverStep.Gait = DelverStep.Gait.new()
		gait.load_ratio = effects.load_ratio
		gait.speed_multiplier = (
			effects.move_multiplier
			* (_snare_keeps if tick >= _snare_from and tick < _snare_until else 1.0)
		)
		gait.cost_multiplier = effects.stamina_multiplier
		gait.throttle = step.throttle
		gait.may_sprint = step.may_sprint
		var result: DelverStep.Result = DelverStep.step(
			velocity,
			facing,
			_pool(),
			Vector2.ZERO if rocked else _input.steer,
			_input.sprint,
			movement_profile,
			stamina_profile,
			delta,
			gait
		)
		velocity = result.velocity
		facing = result.facing
		sprinting = result.sprinting
		# An archer at the draw, or a caster casting, turns to where it will go.
		if (_actions.is_drawing(effects) or _actions.cast_spell >= 0) and aim().length() > 0.0:
			facing = Facing.from_vector_stable(aim(), facing)
	# move_and_slide steps by the physics frame, not the network tick: scaled for the one and
	# back, as Netfox asks.
	velocity *= NetworkTime.physics_factor
	move_and_slide()
	velocity /= NetworkTime.physics_factor


func _process(_delta: float) -> void:
	if _torch != null and _torch.lit != torch_lit:
		_torch.lit = torch_lit
	if glow != null:
		glow.position = global_position


## Shows what it holds, and composes its armour onto its body and its shield into its guard.
func _show_kit() -> void:
	light_item = effects.light
	weapon = effects.weapon
	shield = effects.shield
	held_dyes = effects.dyes
	if light_item != null and _torch != null:
		_torch.radius = light_item.light_radius
		_torch.colour = light_item.light_colour
		_torch.energy = light_item.light_energy
		_torch.carried_icon = light_item.id
		_torch.carried_flame = &"sconce_flame" if light_item.occupies_a_hand() else &""
	elif _torch != null:
		_torch.carried_icon = &""
		_torch.carried_flame = &""
	var combat: Combatant = get_combatant()
	if combat == null:
		return
	var own: Resistances = combat.get_meta(&"own_resistances", combat.resistances)
	combat.set_meta(&"own_resistances", own)
	combat.set_resistances(Resistances.combine(own, effects.resistances))
	combat.use_guard(null if effects.shield == null else effects.shield.guard)


## Writes down what the server just decided, against the tick about to run, and says so.
func _decide(kind: StringName, amount: float) -> void:
	var tick: int = NetworkTime.tick
	take_effect(tick, kind, amount)
	moved_by.emit(tick, kind, amount)


func _on_staggered() -> void:
	if not multiplayer.is_server():
		return
	_decide(&"stagger", ceilf(_combat.stagger_duration / NetworkTime.ticktime))


func _on_died() -> void:
	if not multiplayer.is_server():
		return
	_decide(&"death", 0.0)
	# Nothing to strike now: a blow aimed at a fallen delver lands on whatever else is there.
	set_deferred("collision_layer", 0)
	fell.emit(_last_source)


func _sync_guard() -> void:
	var guard: GuardState = _combat.get_guard()
	if guard == null:
		return
	if _actions.guard_up and not guard.is_raised():
		guard.raise_guard(float(Time.get_ticks_msec()) / 1000.0)
	elif not _actions.guard_up and guard.is_raised():
		guard.lower_guard()


## Lands the swing under way once its blow can land, once: on whatever it connects with, as
## offline. A swing whose window came and went inside a winding back still lands, late, rather
## than never.
func _land_due_blow() -> void:
	if _actions.swing == DelverActions.Swing.NONE or _actions.swing_id == _landed_swing:
		return
	var blow: AttackDefinition = _actions.current_attack(effects)
	if blow == null or _actions.swing_seconds(NetworkTime.ticktime) < blow.windup:
		return
	_landed_swing = _actions.swing_id
	NoiseBus.announce(self, global_position, SWING_LOUDNESS * effects.noise_multiplier, &"swing")
	if blow.is_loosed():
		_loose(blow)
		return
	var candidates: Array[Node] = []
	var positions: PackedVector2Array = PackedVector2Array()
	for body in _attack_sensor.get_overlapping_bodies():
		if body == self or not body.has_method("receive_attack"):
			continue
		candidates.append(body)
		positions.append(body.global_position)
	var index: int = HitResolver.nearest_connecting_index(
		global_position, get_facing_vector(), blow, positions, HitResolver.BODY_RADIUS
	)
	if index == HitResolver.NONE:
		return
	var packet: DamagePacket = blow.make_packet(global_position)
	packet.amount *= maxf(0.0, effects.weapon_damage_scale)
	packet.guard_break = maxf(0.0, effects.weapon_guard_break_scale)
	if _actions.swing_guarded and effects.shield != null:
		packet.amount *= effects.shield.guarded_strike_share
		packet.stagger *= effects.shield.guarded_strike_share
	packet.source = "player:%s" % account_id
	var outcome: DefenceOutcome = candidates[index].call("receive_attack", packet)
	# A parried swing turns straight back on whoever swung it.
	if outcome != null and outcome.kind == DefenceOutcome.Kind.PARRIED:
		_combat.get_stagger().accumulate(outcome.attacker_stagger)


## Which way its bow is aimed, as its player sent it: a unit vector, or nought for none. Made a
## unit again here, whatever length was sent.
func aim() -> Vector2:
	var sent: Vector2 = _input.aim if _input != null else Vector2.ZERO
	if not sent.is_finite() or sent.length() < 0.5:
		return Vector2.ZERO
	return sent.normalized()


## Looses [param blow] as an arrow, on the instance server: one taken out of its player's bag, the
## way they aim, landing where it flies to on the floor it stands on. Nothing, with no arrow.
func _loose(blow: AttackDefinition) -> void:
	var kind: AmmoItem = spend_ammo.call() if spend_ammo.is_valid() else null
	if kind == null:
		return
	var packet: DamagePacket = blow.make_packet(global_position)
	packet.amount *= maxf(0.0, effects.weapon_damage_scale)
	packet.guard_break = maxf(0.0, effects.weapon_guard_break_scale)
	var arrow: Bolt = _fire(blow, packet)
	if arrow == null:
		return
	arrow.stopped.connect(func(at: Vector2) -> void: arrow_stopped.emit(kind, at))
	NoiseBus.announce(self, global_position, Archery.LOOSE_LOUDNESS, &"loose")


## Looses [param packet] as [param blow]'s bolt the way its player aims, on the floor itself among
## its walls: a delver stands apart from the floor it is on, and a bolt loosed among the delvers
## would see no stone to stop at. The bolt, or null with no floor.
func _fire(blow: AttackDefinition, packet: DamagePacket) -> Bolt:
	var floor_node: VisibilityController = VisibilityController.find(self)
	if floor_node == null or floor_node.get_parent() == null:
		return null
	packet.source = "player:%s" % account_id
	var towards: Vector2 = aim() if aim().length() > 0.0 else get_facing_vector()
	var muzzle: Vector2 = (
		global_position + Vector2(0.0, Archery.MUZZLE_HEIGHT) + towards * Archery.MUZZLE_AHEAD
	)
	return Bolt.loose(
		floor_node.get_parent(),
		muzzle,
		towards,
		blow.projectile_speed,
		blow.reach,
		packet,
		blow.projectile_look,
		self
	)


## Lands the cast just done, once, on the instance server: a bolt loosed, a wisp thrown, a ward
## raised or a nova burst, as offline (decision 0071).
func _land_due_cast() -> void:
	if _actions.cast_done_id == _landed_cast:
		return
	_landed_cast = _actions.cast_done_id
	var spell: SpellDefinition = DelverActions.spell_of(effects, _actions.cast_done_spell)
	var floor_node: VisibilityController = VisibilityController.find(self)
	if spell == null or floor_node == null:
		return
	var towards: Vector2 = aim() if aim().length() > 0.0 else get_facing_vector()
	match spell.kind:
		SpellDefinition.Kind.BOLT:
			_fire(spell.blow, spell.blow.make_packet(global_position))
		SpellDefinition.Kind.LIGHT:
			Wisp.throw(floor_node.get_parent(), global_position, towards, spell)
		SpellDefinition.Kind.WARD:
			_combat.barrier.raise(spell.ward_amount, spell.ward_seconds)
		SpellDefinition.Kind.NOVA:
			for body in Spellcasting.within(self, spell.blow.reach):
				var packet: DamagePacket = spell.blow.make_packet(global_position)
				packet.source = "player:%s" % account_id
				body.call(&"receive_attack", packet)
	NoiseBus.announce(self, global_position, Spellcasting.CAST_LOUDNESS, &"cast")


## The noise its steps make, as offline: a sprint carries through a wall, a walk does not.
func _emit_footsteps(delta: float) -> void:
	if velocity.length() < 24.0:
		_footstep_timer = 0.0
		return
	_footstep_timer -= delta
	if _footstep_timer > 0.0:
		return
	_footstep_timer = 0.32 if sprinting else 0.52
	var loudness: float = (
		(SPRINT_LOUDNESS if sprinting else WALK_LOUDNESS) * effects.noise_multiplier
	)
	if loudness > 0.0:
		NoiseBus.announce(self, global_position, loudness, &"footstep")


func _forget_old(before: int) -> void:
	for kept: Dictionary in [_drains, _rests, _mana_gains]:
		for tick: int in kept.keys():
			if tick < before:
				kept.erase(tick)


func _pool() -> StaminaPool:
	if _stamina == null:
		_stamina = StaminaPool.new(
			stamina_profile if stamina_profile != null else StaminaProfile.new()
		)
	return _stamina
