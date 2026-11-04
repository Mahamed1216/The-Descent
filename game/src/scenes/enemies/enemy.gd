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

enum State { IDLE, INVESTIGATE, CHASE, ATTACK, STAGGERED, DEAD, FLEE }

## Perception runs at this many ticks per second rather than every frame. The
## sweep is cheap but a floor holds many creatures, and nothing about sight
## changes meaningfully inside a sixtieth of a second.
const SENSE_HZ: float = 10.0

## Every creature on a floor joins this group, for anything that shows something about
## them, such as their health bars.
const GROUP: StringName = &"creature"

## What stolen gold is dropped as.
const GOLD_SCENE: String = "res://src/scenes/items/gold_pile.tscn"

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

## How much of its distance a shooter lets something come within before it steps away
## rather than shooting.
const CROWDED: float = 0.65

## How far from the line of a shot another creature must stand for the shot to be clear, in
## pixels: a body's width and a bolt's.
const CLEAR_SHOT: float = 30.0

## How far apart a pack that holds a line stands, shoulder to shoulder, in pixels.
const FORMATION_GAP: float = 52.0

## How long a creature must wait between blinks, how far short of its prey one lands, how long
## it runs after blinking away from a blow it struck, and the light of a blink.
const BLINK_COOLDOWN: float = 4.0
const BLINK_ARRIVAL: float = 90.0
const BLINK_FLEE: float = 1.2
const BLINK_LIGHT: float = 110.0
const BLINK_FLASH_SECONDS: float = 0.35
const VOID_LIGHT: Color = Color(0.7, 0.45, 1.0)

## The pale gold of a lamplighter's lamp.
const CARRIED_LIGHT: Color = Color(1.0, 0.88, 0.6)

## How close a delver must come beneath a creature hanging from the ceiling to make it out
## up there, in pixels, even in good light: a shape in the dark of the vault until then.
const SPOT_RANGE: float = 200.0

## Where along a breath it leaves fire burning, as a share of its reach; how wide the fire is,
## in pixels; and how much of the breath's burning it sets each time it catches.
const FIRE_LEFT_AT: float = 0.65
const FIRE_LEFT_RADIUS: float = 60.0
const FIRE_LEFT_SHARE: float = 0.35

@export var definition: EnemyDefinition

## Stable index assigned by [FloorBuilder] in spawn order, handed to the corpse
## so what a body holds depends on which body it is rather than on when it died.
var loot_source_id: int = 0

## How much more health this creature has, and how much harder it hits, than its
## definition says: set by [FloorBuilder] from the biome and the depth, before it is ready.
var health_scale: float = 1.0
var damage_scale: float = 1.0

## The first of the pack this creature came with, or null for the first itself or one that
## came alone; and which of the pack it is. Set by [FloorBuilder].
var pack_leader: Enemy = null
var pack_slot: int = 0

## Where the creature is in a swing, for the 3D view to play the swing to match; see
## [SwingTiming].
var swing_timing: Vector3:
	get:
		if not _swinging or definition == null:
			return SwingTiming.of(null, 0.0)
		return SwingTiming.of(_attack, _swing_elapsed)

var state: State = State.IDLE

## Whether it stands as still as a statue, asleep until something comes near or strikes it;
## see [member EnemyDefinition.wakes_within].
var dormant: bool = false

## How far up the creature is, from nought on the floor to one hanging from the ceiling, for
## the 3D view to draw it there; see [member EnemyDefinition.ambush_reach].
var lift: float = 0.0

## Whether it is slowed, and how badly: by a frost nova's blow, which slows what it lands on;
## see [Snare]. Decision 0071.
var snare: Snare = Snare.new()

## The blow being struck, while one is, for the 3D view to play it: its main attack, or the
## close one; see [member EnemyDefinition.close_attack]. Null between blows.
var current_attack: AttackDefinition:
	get:
		return _attack if _swinging else null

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

## Where several might be perceived, as in an instance with many delvers (decision 0055): answers
## every living one on this creature's floor. Each look, the creature tries the one it can see,
## nearest first, by the same sight rule perception applies; seeing none, it goes on looking for
## the last. Nothing is decided by where any of them really is.
var _sense_candidates: Callable = Callable()

## Gold it has cut from purses, carried until it falls; and how much longer it runs.
var _stolen: int = 0
var _flee_left: float = 0.0

## Whether it is hanging from the ceiling, waiting; and the bodies it collides as on the floor.
var _hanging: bool = false
var _carried_light: Torch = null
var _blink_cooldown_left: float = 0.0
var _attack: AttackDefinition = null
var _floor_layer: int = 0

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
	_floor_layer = collision_layer
	if definition.ambush_reach > 0.0:
		_hang()
	dormant = definition.wakes_within > 0.0
	if definition.carries_light > 0.0:
		_carried_light = FireLight.kindle(self, definition.carries_light, CARRIED_LIGHT)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	_attack_cooldown_left = maxf(0.0, _attack_cooldown_left - delta)
	_stamina.tick(delta)
	snare.tick(delta)

	if _combat.get_stagger().is_staggered():
		_process_staggered(delta)
		return

	_sense(delta)

	if _hanging:
		_watch_from_above()
		return
	if dormant:
		_sleep()
		return
	if lift > 0.0:
		# Dropping: nothing to do but fall until it lands.
		lift = move_toward(lift, 0.0, delta / maxf(definition.drop_seconds, 0.01))
		velocity = Vector2.ZERO
		if lift <= 0.0:
			NoiseBus.announce(self, global_position, 520.0, &"landing")
		return

	# A shadow until it is nearly on you, whatever the light.
	if definition.seen_within > 0.0:
		_show_within(definition.seen_within)
	_blink_cooldown_left = maxf(0.0, _blink_cooldown_left - delta)

	if _swinging:
		_process_swing(delta)
	elif _flee_left > 0.0:
		_process_flee(delta)
	else:
		_process_behaviour(delta)

	_emit_footsteps(delta)
	# Slowed, it covers less ground for the same intent; the speed it means to go is kept, so it
	# picks up again the moment the slow lifts.
	var held: float = snare.speed_multiplier()
	velocity *= held
	move_and_slide()
	velocity /= maxf(held, 0.01)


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


## Offers every delver [param provider] answers, an array of them, as what this creature may try
## to perceive; see [member _sense_candidates].
func set_sense_candidates(provider: Callable) -> void:
	_sense_candidates = provider


## Takes a blow. The same entry point every combatant exposes.
func receive_attack(packet: DamagePacket) -> DefenceOutcome:
	# Struck, a sleeper wakes.
	if dormant:
		_wake()
	# Being hit tells a creature where the blow came from, whatever it can see.
	_perception.hear(
		global_position,
		NoiseEvent.new(packet.origin, 1600.0, &"struck"),
		definition.perception_profile,
		_segments_near(1600.0 * definition.perception_profile.hearing_sensitivity)
	)
	var outcome: DefenceOutcome = _combat.receive(packet, _facing, _stamina)
	# A blow that slows, a frost nova's, slows only if it got through.
	if packet.snare_seconds > 0.0 and (outcome == null or not outcome.is_defended()):
		snare.catch(packet.snare_seconds, packet.snare_keeps)
	return outcome


func _apply_definition() -> void:
	if definition.movement_profile == null:
		definition.movement_profile = MovementProfile.new()
	if definition.stamina_profile == null:
		definition.stamina_profile = StaminaProfile.new()
	if definition.perception_profile == null:
		definition.perception_profile = PerceptionProfile.new()

	_stamina = StaminaPool.new(definition.stamina_profile)


## Gives the combatant beneath this creature's health, stagger and guard. Done as this
## enters the tree, before the combatant is ready: it makes its health and its guard from
## these when it is, which is before this creature is, and set any later every creature
## fought with the defaults, a hundred health and no guard, whatever it was written as.
func _enter_tree() -> void:
	var combat: Combatant = get_node_or_null("Combatant") as Combatant
	if definition == null or combat == null or combat.is_node_ready():
		return
	combat.health_capacity = definition.health * health_scale
	combat.resistances = definition.resistances
	combat.block_profile = definition.block_profile
	combat.stagger_threshold = definition.stagger_threshold
	combat.stagger_decay = definition.stagger_decay
	combat.stagger_duration = definition.stagger_duration
	# As big as it was written: a rat is a rat's width, and slips through a pack.
	var body: CollisionShape2D = get_node_or_null("Body") as CollisionShape2D
	if body != null and body.shape is CircleShape2D:
		var circle: CircleShape2D = body.shape.duplicate() as CircleShape2D
		circle.radius = definition.body_radius
		body.shape = circle
	# And able to reach as far as its blow does: a drake's breath goes further than the
	# sensor a skeleton needs.
	var sensor: CollisionShape2D = get_node_or_null("AttackSensor/AttackShape") as CollisionShape2D
	if sensor != null and sensor.shape is CircleShape2D:
		var needed: float = sensor_reach(definition)
		if needed > (sensor.shape as CircleShape2D).radius:
			var wider: CircleShape2D = sensor.shape.duplicate() as CircleShape2D
			wider.radius = needed
			sensor.shape = wider


## The one place a live position is offered to this creature.
func _sense(delta: float) -> void:
	_sense_accumulator += delta
	var interval: float = 1.0 / SENSE_HZ
	if _sense_accumulator < interval:
		return
	if _sense_candidates.is_valid():
		_sense_candidate = _choose_candidate()
		if _sense_candidate == null:
			_sense_nothing()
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
		_segments_for(_sense_candidate.global_position),
		_lights(),
		elapsed
	)


## Which of the delvers on offer to look for: the nearest it can see, by its own sight; seeing
## none, the one it was looking for, while it is still on offer. Null with nobody on offer.
func _choose_candidate() -> Node2D:
	var offered: Array = _sense_candidates.call()
	var profile: PerceptionProfile = definition.perception_profile
	var segments: PackedVector2Array = PackedVector2Array()
	var looked_up: bool = false
	var lights: Array[LightSource] = _lights()
	var seen: Node2D = null
	var nearest: float = INF
	var still_offered: bool = false
	for entry: Variant in offered:
		if not is_instance_valid(entry):
			continue
		var body: Node2D = entry as Node2D
		if body == _sense_candidate:
			still_offered = true
		var distance: float = global_position.distance_to(body.global_position)
		if distance >= nearest or distance > profile.sight_range:
			continue
		# The walls looked up once, and only for somebody near enough to be seen at all.
		if not looked_up:
			segments = _segments_near(_sight_reach())
			looked_up = true
		if Sight.can_see(global_position, _facing, body.global_position, profile, segments, lights):
			seen = body
			nearest = distance
	if seen != null:
		return seen
	return _sense_candidate if still_offered else null


## A look with nobody to look for: what it knew fades as it would have, unseen.
func _sense_nothing() -> void:
	var elapsed: float = _sense_accumulator
	_sense_accumulator = 0.0
	var no_lights: Array[LightSource] = []
	_perception.sense(
		global_position,
		_facing,
		global_position + Vector2(1.0e6, 1.0e6),
		definition.perception_profile,
		PackedVector2Array(),
		no_lights,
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

	# A shooter backs off from what it can see coming, still facing it: at once when it is
	# right on top of it, and otherwise between shots.
	var crowded: bool = (
		definition.keep_distance > 0.0
		and _perception.is_target_visible()
		and distance < definition.keep_distance
	)
	if crowded and (distance < definition.keep_distance * CROWDED or _attack_cooldown_left > 0.0):
		_facing = to_goal / maxf(distance, 0.001)
		velocity = MovementSolver.solve(
			velocity, -_facing, definition.movement_profile, false, 0.0, delta
		)
		_set_state(State.CHASE)
		return

	# A shooter turns to aim before it looses, rather than shooting where it was looking.
	if definition.attack != null and definition.attack.is_loosed() and distance > 0.001:
		_facing = to_goal / distance
	if _try_attack(distance):
		return

	# Across the room in a blink, to just short of what it can see.
	if (
		definition.blink_reach > 0.0
		and _blink_cooldown_left <= 0.0
		and _perception.is_target_visible()
		and distance > definition.blink_reach
	):
		if blink_to(goal - (to_goal / distance) * BLINK_ARRIVAL):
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
	# Holding a line: heading for a place beside the leader rather than for the mark itself.
	var place: Vector2 = formation_place(goal)
	if not place.is_equal_approx(goal):
		var to_place: Vector2 = place - global_position
		if to_place.length() > ARRIVAL_DISTANCE * 0.5:
			steering = to_place.normalized()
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
	# Something in under the main blow is met with the close one.
	var chosen: AttackDefinition = definition.attack
	var close: AttackDefinition = definition.close_attack
	if close != null and distance_to_goal <= close.reach * definition.engage_ratio:
		chosen = close
	# Nothing is shot at that is not seen, nor through another creature in the way.
	if chosen.is_loosed():
		if not _perception.is_target_visible():
			return false
		if not has_clear_shot(_perception.get_last_known_position()):
			return false
	var engage: float = chosen.reach * definition.engage_ratio
	if distance_to_goal > engage:
		return false
	if not _stamina.try_spend(chosen.stamina_cost):
		return false

	_attack = chosen
	_swinging = true
	_swing_elapsed = 0.0
	_swing_landed = false
	_attack_cooldown_left = definition.attack_cooldown
	_set_state(State.ATTACK)
	NoiseBus.announce(self, global_position, 400.0, &"swing")
	return true


func _process_swing(delta: float) -> void:
	_swing_elapsed += delta
	# Aiming: a shot follows what it can see until the moment it is loosed.
	var aiming: bool = (
		_attack.is_loosed() and _attack.phase_at(_swing_elapsed) == AttackDefinition.Phase.WINDUP
	)
	if aiming and _perception.is_target_visible():
		var at: Vector2 = _perception.get_last_known_position() - global_position
		if not at.is_zero_approx():
			_facing = at.normalized()
	velocity = MovementSolver.solve(
		velocity, Vector2.ZERO, definition.movement_profile, false, 0.0, delta
	)

	if not _swing_landed and _attack.is_active_at(_swing_elapsed):
		_swing_landed = true
		_land_swing()

	if _attack.phase_at(_swing_elapsed) == AttackDefinition.Phase.DONE:
		_swinging = false
		_set_state(State.IDLE)


## Applies the swing to whatever it physically touches.
##
## This uses the attack sensor rather than perception on purpose: a swing
## connects with what is actually in front of the creature, which is a physical
## question rather than a question of knowledge.
func _land_swing() -> void:
	if _attack.is_loosed():
		_loose()
		return
	# A breath leaves the stone it washed over burning, whether or not it caught anyone.
	if _attack.leaves_fire > 0.0:
		FirePatch.kindle(
			get_parent(),
			global_position + _facing * _attack.reach * FIRE_LEFT_AT,
			FIRE_LEFT_RADIUS,
			_attack.leaves_fire,
			_attack.burn * FIRE_LEFT_SHARE
		)
	var candidates: Array[Node] = []
	var positions: PackedVector2Array = PackedVector2Array()

	for body in _attack_sensor.get_overlapping_bodies():
		if body == self or not body.has_method("receive_attack"):
			continue
		candidates.append(body)
		positions.append(body.global_position)

	var index: int = HitResolver.nearest_connecting_index(
		global_position, _facing, _attack, positions, HitResolver.BODY_RADIUS
	)
	if index == HitResolver.NONE:
		return

	var packet: DamagePacket = _attack.make_packet(global_position)
	packet.amount *= damage_scale
	packet.source = "creature:%s" % definition.id
	var outcome: DefenceOutcome = candidates[index].call("receive_attack", packet)
	if outcome != null and outcome.kind == DefenceOutcome.Kind.PARRIED:
		# Parried. The reward for the player's timing is this opening.
		_combat.get_stagger().force_stagger(outcome.attacker_stagger * 0.012)
	elif outcome != null and not outcome.is_defended():
		_rob(candidates[index])
		# Strike, and gone into the dark.
		if definition.blinks_after_hit > 0.0:
			var away: Vector2 = global_position - (candidates[index] as Node2D).global_position
			if blink_to(global_position + away.normalized() * definition.blinks_after_hit):
				_flee_left = maxf(_flee_left, BLINK_FLEE)
	NoiseBus.announce(self, global_position, 520.0, &"impact")


## Cuts gold from the purse of [param victim], struck by a blow that landed, when this is a
## creature that steals; then runs.
func _rob(victim: Node) -> void:
	if definition.steals_gold <= 0 or not victim is Player or RunState.carried == null:
		return
	var taken: int = mini(definition.steals_gold, RunState.carried.gold)
	if taken <= 0:
		return
	RunState.carried.gold -= taken
	_stolen += taken
	_flee_left = definition.flee_seconds
	victim.call("tell", "The %s cut %d gold from your purse." % [definition.display_name, taken])
	Log.info("Enemy", "%s stole %d gold" % [name, taken])


## How far the sensor a blow is landed through must reach for [param creature]'s attack to
## connect at its full reach: nought for a creature with no blow struck by hand.
static func sensor_reach(creature: EnemyDefinition) -> float:
	if creature == null:
		return 0.0
	var reach: float = 0.0
	for blow: AttackDefinition in [creature.attack, creature.close_attack]:
		if blow != null and not blow.is_loosed():
			reach = maxf(reach, blow.reach + HitResolver.BODY_RADIUS + 4.0)
	return reach


## Where this creature heads for, closing on [param mark]: the mark itself, or for one of a
## pack that holds a line, a place beside its leader as the leader faces the mark, the
## second on its right, the third on its left, and so on outwards.
func formation_place(mark: Vector2) -> Vector2:
	if not definition.holds_formation or pack_leader == null:
		return mark
	if not is_instance_valid(pack_leader) or pack_leader.state == State.DEAD:
		return mark
	var ahead: Vector2 = mark - pack_leader.global_position
	if ahead.is_zero_approx():
		return mark
	var rank: int = int(ceil(float(pack_slot) / 2.0))
	var side: float = 1.0 if pack_slot % 2 == 1 else -1.0
	var beside: Vector2 = ahead.normalized().orthogonal() * side * FORMATION_GAP * float(rank)
	return mark + beside


## Whether nothing else stands in the line from here to [param mark]: no creature a bolt
## would strike first. What it shoots strikes whoever is in the way, so it waits for a
## clear line, and a delver can stand behind a knight.
func has_clear_shot(mark: Vector2) -> bool:
	var line: Vector2 = mark - global_position
	if line.is_zero_approx():
		return true
	for node: Variant in get_tree().get_nodes_in_group(GROUP):
		var other: Enemy = node as Enemy
		if other == null or other == self or other.state == State.DEAD:
			continue
		var at: Vector2 = other.global_position - global_position
		var along: float = at.dot(line) / line.length_squared()
		if along <= 0.0 or along >= 1.0:
			continue
		if (at - line * along).length() < CLEAR_SHOT:
			return false
	return true


## Asleep as a statue: unmoving, until something it can see comes within reach.
func _sleep() -> void:
	velocity = Vector2.ZERO
	if not _perception.has_last_known() or not _perception.is_target_visible():
		return
	if (
		global_position.distance_to(_perception.get_last_known_position())
		<= definition.wakes_within
	):
		_wake()


func _wake() -> void:
	if not dormant:
		return
	dormant = false
	_set_state(State.CHASE)
	NoiseBus.announce(self, global_position, 700.0, &"waking")
	Log.info("Enemy", "%s woke" % name)


## Whether it is hanging from the ceiling, waiting for something to pass beneath.
func is_hanging() -> bool:
	return _hanging


## Goes up to the ceiling to wait: out of reach and out of the fight, not a creature anything
## can lock on to or strike, until it drops.
func _hang() -> void:
	_hanging = true
	lift = 1.0
	collision_layer = 0
	remove_from_group(GROUP)


## Drops on what it can see when it has come close enough beneath. Only on what it knows:
## a delver it has not seen walks under it unharmed.
func _watch_from_above() -> void:
	velocity = Vector2.ZERO
	_show_hanging()
	if not _perception.has_last_known() or not _perception.is_target_visible():
		return
	var below: Vector2 = _perception.get_last_known_position()
	if global_position.distance_to(below) > definition.ambush_reach:
		return
	_hanging = false
	_set_drawn(true)
	collision_layer = _floor_layer
	add_to_group(GROUP)
	set_facing(below - global_position)
	_set_state(State.CHASE)
	NoiseBus.announce(self, global_position, 700.0, &"drop")
	Log.info("Enemy", "%s dropped from the ceiling" % name)


## Draws a creature hanging from the ceiling only for a viewer nearly beneath it: up in the
## vault it is a shape against the dark, and torchlight on the floor below does not show it.
func _show_hanging() -> void:
	_show_within(SPOT_RANGE)


## Draws the creature only for a viewer within [param reach] pixels of it.
func _show_within(reach: float) -> void:
	var viewer: Node2D = null if _controller == null else _controller.get_viewer()
	var near: bool = viewer != null and viewer.global_position.distance_to(global_position) <= reach
	_set_drawn(near)


func _set_drawn(drawn: bool) -> void:
	var visual: CanvasItem = get_node_or_null("Visual") as CanvasItem
	if visual != null and visual.visible != drawn:
		visual.visible = drawn


## Blinks to [param where] in an instant: a step through the Void. Only to somewhere open,
## along a line that crosses no wall or shut door, so nothing blinks through stone. A flash
## of the Void's own light where it left and where it arrives, and a sound. Whether it went.
func blink_to(where: Vector2) -> bool:
	if _controller != null:
		if _controller.is_inside_stone(where):
			return false
		var segments: PackedVector2Array = _controller.get_segments()
		for index in range(0, segments.size() - 1, 2):
			var crossed: Variant = Geometry2D.segment_intersects_segment(
				global_position, where, segments[index], segments[index + 1]
			)
			if crossed != null:
				return false
	_flash(global_position)
	global_position = where
	_flash(where)
	velocity = Vector2.ZERO
	_blink_cooldown_left = BLINK_COOLDOWN
	NoiseBus.announce(self, where, 360.0, &"blink")
	return true


## A brief violet light where something stepped through the Void.
func _flash(at: Vector2) -> void:
	if get_parent() == null:
		return
	var light: Torch = FireLight.kindle(get_parent(), BLINK_LIGHT, VOID_LIGHT)
	light.global_position = at
	get_tree().create_timer(BLINK_FLASH_SECONDS).timeout.connect(light.queue_free)


## How much gold it is carrying that was cut from a purse.
func get_stolen() -> int:
	return _stolen


## Runs from where it last knew its victim to be, as fast as it can.
func _process_flee(delta: float) -> void:
	_flee_left -= delta
	var away: Vector2 = -_facing
	if _perception.has_last_known():
		var from: Vector2 = global_position - _perception.get_last_known_position()
		if not from.is_zero_approx():
			away = from.normalized()
	_facing = away
	velocity = MovementSolver.solve(velocity, away, definition.movement_profile, true, 0.0, delta)
	_set_state(State.FLEE)


## Looses a bolt the way it faces, from about chest height, as far as its attack reaches.
func _loose() -> void:
	var packet: DamagePacket = _attack.make_packet(global_position)
	packet.amount *= damage_scale
	packet.source = "creature:%s" % definition.id
	var muzzle: Vector2 = global_position + Vector2(0.0, -20.0) + _facing * 20.0
	Bolt.loose(
		get_parent(),
		muzzle,
		_facing,
		_attack.projectile_speed,
		_attack.reach,
		packet,
		_attack.projectile_look,
		self
	)
	NoiseBus.announce(self, global_position, 420.0, &"loose")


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
	# Another creature's steps and swings are not the player's: followed, the floor's creatures
	# would gather on each other. Only a creature's death cry is worth going to see.
	if event.source is Enemy and event.kind != &"death":
		return
	var reach: float = event.loudness * definition.perception_profile.hearing_sensitivity
	# Out of earshot even through open air: nothing to hear, and no wall to look up.
	if global_position.distance_to(event.position) > reach:
		return
	_perception.hear(global_position, event, definition.perception_profile, _segments_near(reach))


func _on_staggered() -> void:
	_swinging = false


func _on_died() -> void:
	# A shadow no longer: the dead are seen like anything else on the floor.
	_set_drawn(true)
	_set_state(State.DEAD)
	velocity = Vector2.ZERO
	# Collision is dropped so a corpse is not a wall the player fights past.
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	NoiseBus.announce(self, global_position, 600.0, &"death")
	# The body becomes searchable only now. A lootable corpse that existed
	# before the kill would show up in interaction targeting mid fight.
	_corpse.activate(definition.display_name)
	# Deferred: a body can fall inside a physics step, when nothing may be added to it.
	_leave_behind.call_deferred()
	died.emit(global_position)


## What falls out of the body besides its loot: what it stole, on the floor where it fell;
## and the foul air a carrier was full of.
func _leave_behind() -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	if _stolen > 0:
		var pile: GoldPile = (load(GOLD_SCENE) as PackedScene).instantiate()
		pile.setup(_stolen)
		_stolen = 0
		parent.add_child(pile)
		pile.global_position = global_position + Vector2(0.0, 12.0)
	if definition.death_cloud_radius > 0.0:
		PoisonCloud.release(
			parent,
			global_position,
			definition.death_cloud_radius,
			definition.death_cloud_seconds,
			definition.death_cloud_dose
		)


## The walls that can stand between this creature and anything within [param reach] of it.
func _segments_near(reach: float) -> PackedVector2Array:
	if _controller == null:
		return PackedVector2Array()
	return _controller.get_segments_near(global_position, reach)


## The walls that can matter to whether [param target] is seen: none, past all sight, since sight
## ends at its range before any wall is asked about.
func _segments_for(target: Vector2) -> PackedVector2Array:
	if global_position.distance_to(target) > definition.perception_profile.sight_range:
		return PackedVector2Array()
	return _segments_near(_sight_reach())


## How far what this creature sees by reaches: its sight, and past it the widest light, since
## whether a player in sight is lit is asked of every light near them.
func _sight_reach() -> float:
	var widest: float = 0.0
	for light in _lights():
		widest = maxf(widest, light.radius)
	return definition.perception_profile.sight_range + widest


func _lights() -> Array[LightSource]:
	var empty: Array[LightSource] = []
	return empty if _controller == null else _controller.get_lights()


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	state = new_state
	state_changed.emit(new_state)
