class_name AttackDefinition
extends Resource
## One swing: what it costs, when it lands, and how far it reaches.
##
## A resource so weapons differ by data rather than by branches. The design
## bible gives each weapon family a physical identity, and these fields are how
## that is expressed: a dagger has a short windup and a narrow arc, a hammer has
## a long windup and heavy stagger, a spear has reach and a narrow arc that
## catches walls in cramped rooms.
##
## The swing runs windup, active, recovery. Only the active window can hit, and
## the windup is what the art direction calls an anticipation frame: the moment
## the player is given to read the blow and decide whether to parry it.

## Which part of a swing is running.
enum Phase { WINDUP, ACTIVE, RECOVERY, DONE }

@export var id: StringName = &""
@export var display_name: String = ""

## Damage before the target resistances.
@export_range(0.0, 500.0, 0.5) var damage: float = 12.0

## Which [enum DamageType.Kind] this deals.
@export var kind: DamageType.Kind = DamageType.Kind.SLASH

## How hard this rocks the target, independent of damage.
@export_range(0.0, 500.0, 0.5) var stagger: float = 10.0

## Impulse on a clean hit, in pixels per second.
@export_range(0.0, 1200.0, 1.0) var knockback: float = 160.0

## Time before the blow can land. The tell.
@export_range(0.0, 3.0, 0.01) var windup: float = 0.18

## How long the blow can connect.
@export_range(0.02, 2.0, 0.01) var active: float = 0.10

## Time after the active window during which the attacker cannot act.
@export_range(0.0, 3.0, 0.01) var recovery: float = 0.26

## How far the blow reaches from the attacker, in pixels.
@export_range(4.0, 400.0, 1.0) var reach: float = 104.0

## Width of the swing, in degrees, centred on the attacker facing.
@export_range(10.0, 360.0, 1.0) var arc_degrees: float = 110.0

## Stamina taken when the swing starts. Charged up front, so a swing that
## misses still costs.
@export_range(0.0, 200.0, 0.5) var stamina_cost: float = 14.0

## Whether a parry can deflect this. Elite slams set this false.
@export var parryable: bool = true

## Whether a raised guard can absorb this at all.
@export var blockable: bool = true


## Total length of the swing, in seconds.
func total_duration() -> float:
	return windup + active + recovery


## Which phase the swing is in [param elapsed] seconds after it began.
func phase_at(elapsed: float) -> Phase:
	if elapsed < windup:
		return Phase.WINDUP
	if elapsed < windup + active:
		return Phase.ACTIVE
	if elapsed < total_duration():
		return Phase.RECOVERY
	return Phase.DONE


## Whether the blow can land at [param elapsed].
func is_active_at(elapsed: float) -> bool:
	return phase_at(elapsed) == Phase.ACTIVE


## A fresh [DamagePacket] for this attack, thrown from [param origin].
func make_packet(origin: Vector2) -> DamagePacket:
	var packet: DamagePacket = DamagePacket.new(damage, kind, stagger)
	packet.knockback = knockback
	packet.origin = origin
	packet.parryable = parryable
	packet.blockable = blockable
	return packet
