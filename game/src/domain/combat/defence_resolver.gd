class_name DefenceResolver
extends RefCounted
## Decides what a guard does with an incoming blow.
##
## Pure: it is handed the guard phase, the geometry and how much stamina is
## available, and returns what should happen. Nothing is spent or applied here,
## so every rule below can be asserted without an actor, a frame or a clock.
##
## The rules, in order:
##
## 1. A blow from outside the guard arc is never defended. Guarding covers a
##    direction, not a bubble.
## 2. Recovery, the gap after a missed parry, is not protected at all. That is
##    the price of reaching for a parry instead of simply holding guard.
## 3. A parry deflects and staggers the attacker hard, costing nothing.
## 4. An ordinary block absorbs most of the damage for stamina. If there is not
##    enough stamina, the guard breaks and the blow lands in full.


## Resolves [param packet] against a defender.
##
## [param guard_phase] is a [enum GuardState.Phase] value, and
## [param available_stamina] is what the defender can currently spend.
static func resolve(
	guard_phase: int,
	defender_facing: Vector2,
	defender_position: Vector2,
	packet: DamagePacket,
	profile: BlockProfile,
	available_stamina: float
) -> DefenceOutcome:
	var outcome: DefenceOutcome = DefenceOutcome.new()

	if guard_phase == GuardState.Phase.DOWN or guard_phase == GuardState.Phase.RECOVERY:
		return outcome
	if not faces_attack(defender_facing, defender_position, packet.origin, profile):
		return outcome

	if guard_phase == GuardState.Phase.PARRY and packet.parryable:
		outcome.kind = DefenceOutcome.Kind.PARRIED
		outcome.damage_multiplier = 0.0
		outcome.attacker_stagger = profile.parry_stagger
		return outcome

	if not packet.blockable:
		return outcome

	return _resolve_block(packet, profile, available_stamina)


## Whether the guard covers the direction the blow came from.
##
## An attack from behind is never blocked, which is what makes flanking and
## breaking line of sight worth doing.
static func faces_attack(
	defender_facing: Vector2,
	defender_position: Vector2,
	attack_origin: Vector2,
	profile: BlockProfile
) -> bool:
	var offset: Vector2 = attack_origin - defender_position
	if offset.length_squared() < 0.000001 or defender_facing == Vector2.ZERO:
		return true
	return absf(defender_facing.angle_to(offset)) <= deg_to_rad(profile.arc_degrees) * 0.5


static func _resolve_block(
	packet: DamagePacket, profile: BlockProfile, available_stamina: float
) -> DefenceOutcome:
	var outcome: DefenceOutcome = DefenceOutcome.new()
	var absorbed: float = packet.amount * clampf(profile.damage_reduction, 0.0, 1.0)
	# A guard-breaking weapon is expensive to hold against rather than impossible
	# to block, so it wears a shield down instead of ignoring it.
	var cost: float = absorbed * profile.stamina_per_damage * maxf(0.0, packet.guard_break)

	if cost > available_stamina:
		# Not enough left to hold it. The blow lands in full and rocks the
		# defender, which is how a guard is worn down rather than relied on.
		outcome.kind = DefenceOutcome.Kind.GUARD_BROKEN
		outcome.damage_multiplier = 1.0
		outcome.stamina_cost = available_stamina
		outcome.defender_stagger = profile.guard_break_stagger
		return outcome

	outcome.kind = DefenceOutcome.Kind.BLOCKED
	outcome.damage_multiplier = 1.0 - clampf(profile.damage_reduction, 0.0, 1.0)
	outcome.stamina_cost = cost
	return outcome
