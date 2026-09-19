class_name DamagePacket
extends RefCounted
## One instance of incoming harm.
##
## Passed by value from attacker to defender so the defender decides what it
## means. Blocking, resistances and stagger are all applied by the receiving
## side, which keeps an attack from needing to know what it is hitting.

## How much harm before resistances and blocking.
var amount: float = 0.0

## Which [enum DamageType.Kind] this is.
var kind: int = DamageType.Kind.SLASH

## How hard this rocks the target, independent of damage. A hammer staggers far
## harder than it wounds, which is the whole point of a hammer.
var stagger: float = 0.0

## Impulse applied on a clean hit, in pixels per second.
var knockback: float = 0.0

## Where the blow came from. Used to decide whether a guard faces it, so an
## attack from behind is never blocked.
var origin: Vector2 = Vector2.ZERO

## Whether a parry can deflect this. An elite slam is unparryable by design.
var parryable: bool = true

## Whether a raised guard can absorb this at all. An unblockable blow is how an
## elite forces a player to move rather than stand behind a shield.
var blockable: bool = true

## How much harder than usual this is to hold a guard against. Above one drains
## the defender faster and breaks their guard sooner, which is what gives the
## axe family its identity: the design bible has axes break armour and shields.
var guard_break: float = 1.0


func _init(
	damage_amount: float = 0.0,
	damage_kind: int = DamageType.Kind.SLASH,
	stagger_amount: float = 0.0
) -> void:
	amount = damage_amount
	kind = damage_kind
	stagger = stagger_amount


## A copy, so an attack definition can be reused without callers mutating it.
func duplicate_packet() -> DamagePacket:
	var copy: DamagePacket = DamagePacket.new(amount, kind, stagger)
	copy.knockback = knockback
	copy.origin = origin
	copy.parryable = parryable
	copy.blockable = blockable
	copy.guard_break = guard_break
	return copy
