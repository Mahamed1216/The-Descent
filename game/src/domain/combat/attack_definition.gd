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
@export_range(4.0, 900.0, 1.0) var reach: float = 104.0

## Width of the swing, in degrees, centred on the attacker facing.
@export_range(10.0, 360.0, 1.0) var arc_degrees: float = 110.0

## Stamina taken when the swing starts. Charged up front, so a swing that
## misses still costs.
@export_range(0.0, 200.0, 0.5) var stamina_cost: float = 14.0

## Whether a parry can deflect this. Elite slams set this false.
@export var parryable: bool = true

## Whether a raised guard can absorb this at all.
@export var blockable: bool = true

## A dose of poison laid by a blow that lands: a plague rat's bite. Nought for a clean one.
@export_range(0.0, 200.0, 0.5) var poison: float = 0.0

## How long a blow that lands holds its victim in a web, and how much of its speed the victim
## keeps: a web weaver's bite. Nought seconds for a blow that webs nothing; see [Snare].
@export_range(0.0, 10.0, 0.1) var snare_seconds: float = 0.0
@export_range(0.0, 1.0, 0.05) var snare_keeps: float = 1.0

## How fast what it looses flies, in pixels a second: a crossbow bolt. Nought for a blow
## struck by hand. A loosed attack lands where its [Bolt] does, as far as its reach, rather
## than on what is in front of the attacker in the moment it can land.
@export_range(0.0, 4000.0, 10.0) var projectile_speed: float = 0.0

## What a loosed attack looses: a crossbow bolt, or an ember; see [member Bolt.look].
@export var projectile_look: StringName = &"bolt"

## How much harder than its damage it is on a guard: how much stamina blocking it costs, as
## a share of what blocking its damage would. A maul breaks guards.
@export_range(0.0, 4.0, 0.05) var guard_break: float = 1.0

## How much burning a blow that lands leaves behind; see [member DamagePacket.burn].
@export_range(0.0, 200.0, 0.5) var burn: float = 0.0

## How long the fire it leaves on the floor burns, in seconds, where a breath washed over the
## stone or an ember burst; nought for a blow that leaves none. See [FirePatch].
@export_range(0.0, 30.0, 0.5) var leaves_fire: float = 0.0

## How long a curse a blow that lands lays on its victim, in seconds; see [Curse].
@export_range(0.0, 60.0, 0.5) var curse_seconds: float = 0.0

## How much harder it lands at a back turned to it; see [member DamagePacket.backstab].
@export_range(1.0, 5.0, 0.05) var backstab: float = 1.0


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
	packet.poison = poison
	packet.snare_seconds = snare_seconds
	packet.snare_keeps = snare_keeps
	packet.guard_break = guard_break
	packet.burn = burn
	packet.leaves_fire = leaves_fire
	packet.curse_seconds = curse_seconds
	packet.backstab = backstab
	return packet


## Whether this is loosed rather than struck by hand.
func is_loosed() -> bool:
	return projectile_speed > 0.0
