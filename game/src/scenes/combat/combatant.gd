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

## How fast burning is taken, a second: fast, so it is over quickly and hurts while it lasts.
const BURN_RATE: float = 8.0

## How far behind a body a blow must come from to strike its back, as the facing's dot with
## the way the blow comes: well round behind the shoulders.
const BEHIND: float = -0.35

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

## How much of any dose this body takes besides what its resistances say: below one for a
## body an organ has changed; see [OrganItem].
var poison_taken: float = 1.0

## How much harder every blow lands on this body besides any curse: above one for a body an
## organ has opened to harm; see [OrganItem].
var damage_taken: float = 1.0

## How much of a blow still lands through what the gear wards off: below one while an ability
## shields the body; see [ItemAbility]. Kept apart from [member damage_taken], which an organ
## owns.
var ward: float = 1.0

## The curse on this body, if any; see [Curse].
var curse: Curse = Curse.new()

## A ward raised about this body by a spell, turning the next blow; see [Barrier]. Decision 0071.
var barrier: Barrier = Barrier.new()

var _health: HealthPool
var _stagger: StaggerMeter
var _guard: GuardState
var _poison: PoisonMeter = PoisonMeter.new()
var _burning: PoisonMeter = PoisonMeter.new(BURN_RATE)

## The guard this actor was authored with, kept so that putting a shield down gives
## it back rather than leaving the actor guarding with a shield it no longer holds.
var _own_block_profile: BlockProfile = null
var _own_block_profile_taken: bool = false


func _ready() -> void:
	_health = HealthPool.new(health_capacity)
	_stagger = StaggerMeter.new(stagger_threshold, stagger_decay, stagger_duration)
	_take_own_block_profile()
	if block_profile != null:
		_guard = GuardState.new(block_profile)

	_health.died.connect(func() -> void: died.emit())
	_stagger.staggered.connect(func() -> void: staggered.emit())
	_stagger.recovered.connect(func() -> void: recovered.emit())


func _process(delta: float) -> void:
	_stagger.tick(delta)
	curse.tick(delta)
	barrier.tick(delta)
	var taken: float = _poison.tick(delta)
	var burnt: float = _burning.tick(delta)
	if burnt > 0.0 and not _health.is_dead():
		_health.apply(DamagePacket.new(burnt, DamageType.Kind.FIRE, 0.0), null)
		if _health.is_dead():
			_burning.cure()
	if taken > 0.0 and not _health.is_dead():
		# Already reduced for this body when the dose went in.
		_health.apply(DamagePacket.new(taken, DamageType.Kind.POISON, 0.0), null)
		if _health.is_dead():
			_poison.cure()


## Makes this body able to take [param capacity], at full health: a class's health, set as a run
## begins (decision 0069). Before it is in the tree, its pool is simply made at that size.
func set_health_capacity(capacity: float) -> void:
	health_capacity = maxf(1.0, capacity)
	if _health != null:
		_health.mirror(health_capacity, health_capacity)


## The poison in this body.
func get_poison() -> PoisonMeter:
	return _poison


## Whether a blow from [param origin] comes at this body's back, as it faces [param facing]:
## from behind its shoulders, where it cannot see the blow coming.
func is_behind(origin: Vector2, facing: Vector2) -> bool:
	var body: Node2D = get_parent() as Node2D
	if body == null or facing.is_zero_approx():
		return false
	var from: Vector2 = origin - body.global_position
	if from.is_zero_approx():
		return false
	return facing.normalized().dot(from.normalized()) < BEHIND


## The burning on this body: what a burning blow or a jet of flame set alight.
func get_burning() -> PoisonMeter:
	return _burning


## Sets this body burning by [param amount], as a jet of flame does: only as much as it
## takes fire at all.
func take_fire(amount: float) -> void:
	if _health.is_dead():
		return
	var dose: float = amount
	if resistances != null:
		dose *= resistances.multiplier_for(DamageType.Kind.FIRE)
	_burning.add(dose)


## Breathes in a dose of [param amount], as from a cloud: no blow to block or flinch from,
## only as much of it as this body takes poison at all.
func take_poison(amount: float) -> void:
	if _health.is_dead():
		return
	var dose: float = amount * maxf(0.0, poison_taken)
	if resistances != null:
		dose *= resistances.multiplier_for(DamageType.Kind.POISON)
	_poison.add(dose)


func get_health() -> HealthPool:
	return _health


func get_stagger() -> StaggerMeter:
	return _stagger


## The guard, or [code]null[/code] for an actor that cannot block.
func get_guard() -> GuardState:
	return _guard


## Guards with [param profile], as a shield in the off hand does, or with this
## actor's own guard again when [param profile] is null.
##
## A new guard state rather than the old one retuned: a guard raised with a blade
## and then carried on with a shield would keep the blade's parry timing for the
## rest of that raise.
func use_guard(profile: BlockProfile) -> void:
	_take_own_block_profile()
	var chosen: BlockProfile = profile if profile != null else _own_block_profile
	if chosen == block_profile and (_guard != null or chosen == null):
		return
	block_profile = chosen
	_guard = null if chosen == null else GuardState.new(chosen)


## The guard this actor was authored with, which it guards with when nothing in its hand
## gives it another. Null for an actor that cannot guard at all.
func get_own_block_profile() -> BlockProfile:
	_take_own_block_profile()
	return _own_block_profile


## Remembers the authored guard the first time anybody asks, which may be before
## this node is ready: equipment composes during its own ready, and children are
## made ready before their parent.
func _take_own_block_profile() -> void:
	if _own_block_profile_taken:
		return
	_own_block_profile_taken = true
	_own_block_profile = block_profile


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
	landed.amount = (
		packet.amount
		* outcome.damage_multiplier
		* curse.damage_multiplier()
		* maxf(0.0, damage_taken)
		* maxf(0.0, ward)
		* (packet.backstab if is_behind(packet.origin, facing) else 1.0)
	)
	# A ward turns what it can of the first blow to reach the body, and is spent on it.
	landed.amount = barrier.absorb(landed.amount)
	var result: DamageResult = _health.apply(landed, resistances)
	# A dose goes in with whatever of the blow got through, and as much of it as this body
	# takes poison at all: the undead take none.
	var dose: float = packet.poison * outcome.damage_multiplier * maxf(0.0, poison_taken)
	if resistances != null:
		dose *= resistances.multiplier_for(DamageType.Kind.POISON)
	if not _health.is_dead():
		_poison.add(dose)
		if not outcome.is_defended():
			curse.lay(packet.curse_seconds)
		var burn: float = packet.burn * outcome.damage_multiplier
		if resistances != null:
			burn *= resistances.multiplier_for(DamageType.Kind.FIRE)
		_burning.add(burn)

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
	_poison.cure()
	_burning.cure()
	curse.lift()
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
