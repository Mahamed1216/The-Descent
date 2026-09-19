class_name Combatant
extends Node
## Everything an actor needs in order to be hurt.
##
## Owns the [HealthPool], [StaggerMeter] and [GuardState], and runs an incoming
## blow through all three in the right order. The player and every enemy carry
## one, so a skeleton and a knight are wounded, staggered and guard-broken by
## exactly the same rules rather than by two parallel implementations.
##
## It decides nothing about geometry or input. The owning actor supplies its own
## facing and stamina, because only the actor knows which way it is looking and
## what it has left to spend.

## Emitted for every blow that lands, blocked or not.
signal hit_taken(outcome: DefenceOutcome, result: DamageResult)
## Emitted when a blow is parried. The attacker should be staggered in response.
signal parried(attacker_stagger: float)
## Emitted when a guard fails for want of stamina.
signal guard_broken
## Emitted when this actor is reeling and cannot act.
signal staggered
## Emitted when the actor can act again.
signal recovered
## Emitted once, when the actor dies.
signal died

@export_range(1.0, 2000.0, 1.0) var health_capacity: float = 100.0

## How this actor answers each damage kind. Null means no resistance at all.
@export var resistances: Resistances

## How this actor guards. Null means it cannot block or parry, which is correct
## for most catacomb skeletons.
@export var block_profile: BlockProfile

## Impact needed to stagger this actor.
@export_range(1.0, 2000.0, 1.0) var stagger_threshold: float = 55.0

## Impact shed per second, so chip hits never add up to a stagger.
@export_range(0.0, 500.0, 1.0) var stagger_decay: float = 20.0

## How long a stagger lasts.
@export_range(0.05, 5.0, 0.05) var stagger_duration: float = 0.55

var _health: HealthPool
var _stagger: StaggerMeter
var _guard: GuardState


func _ready() -> void:
	_health = HealthPool.new(health_capacity)
	_stagger = StaggerMeter.new(stagger_threshold, stagger_decay, stagger_duration)
	if block_profile != null:
		_guard = GuardState.new(block_profile)

	_health.died.connect(func() -> void: died.emit())
	_stagger.staggered.connect(func() -> void: staggered.emit())
	_stagger.recovered.connect(func() -> void: recovered.emit())


func _process(delta: float) -> void:
	_stagger.tick(delta)


func get_health() -> HealthPool:
	return _health


func get_stagger() -> StaggerMeter:
	return _stagger


## The guard, or [code]null[/code] for an actor that cannot block.
func get_guard() -> GuardState:
	return _guard


## Whether this actor can act right now.
func can_act() -> bool:
	return not _health.is_dead() and not _stagger.is_staggered()


func is_dead() -> bool:
	return _health.is_dead()


## Replaces this actor's resistance profile.
##
## Armour composes six worn pieces into a single [Resistances] and hands it over
## here, which is why understanding armour needed no change to the damage code
## at all. It also closes the Phase 4 gap where the player had none assigned and
## took fully unmitigated damage.
func set_resistances(profile: Resistances) -> void:
	resistances = profile


## Takes a blow.
##
## [param facing] is which way the actor is looking, used to decide whether its
## guard covers the blow. [param stamina] may be null for actors that do not
## guard. Returns the defence outcome so the attacker can react to a parry.
func receive(packet: DamagePacket, facing: Vector2, stamina: StaminaPool = null) -> DefenceOutcome:
	var outcome: DefenceOutcome = _resolve_defence(packet, facing, stamina)

	if outcome.stamina_cost > 0.0 and stamina != null:
		stamina.drain(outcome.stamina_cost)

	if outcome.kind == DefenceOutcome.Kind.PARRIED:
		parried.emit(outcome.attacker_stagger)
		hit_taken.emit(outcome, DamageResult.new())
		return outcome

	if outcome.kind == DefenceOutcome.Kind.GUARD_BROKEN:
		guard_broken.emit()
		_stagger.force_stagger()

	var landed: DamagePacket = packet.duplicate_packet()
	landed.amount = packet.amount * outcome.damage_multiplier
	var result: DamageResult = _health.apply(landed, resistances)

	# Stagger is scaled by the same resistance profile, so a large creature
	# shrugs off blows that would rock a lighter one.
	var impact: float = packet.stagger * outcome.damage_multiplier
	if resistances != null:
		impact *= resistances.stagger
	_stagger.accumulate(impact)

	hit_taken.emit(outcome, result)
	return outcome


## Restores this actor to full. For run start and respawn.
func reset() -> void:
	_health.reset()
	_stagger.reset()
	if _guard != null:
		_guard.reset()


func _resolve_defence(
	packet: DamagePacket, facing: Vector2, stamina: StaminaPool
) -> DefenceOutcome:
	if _guard == null or block_profile == null:
		return DefenceOutcome.new()

	var owner_node: Node2D = get_parent() as Node2D
	var position: Vector2 = Vector2.ZERO if owner_node == null else owner_node.global_position
	var available: float = 0.0 if stamina == null else stamina.get_current()

	return DefenceResolver.resolve(
		_guard.phase_at(_now()), facing, position, packet, block_profile, available
	)


## Seconds since the scene started, as the guard timeline's clock.
func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
