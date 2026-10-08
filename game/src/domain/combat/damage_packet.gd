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

## A dose of poison the blow lays in whatever it lands on, scaled by how much of it got
## through the guard; see [PoisonMeter].
var poison: float = 0.0

## How long a blow that lands holds its victim in a web, and how much of its speed the victim
## keeps meanwhile: a web weaver's bite. Nought seconds for a blow that webs nothing.
var snare_seconds: float = 0.0
var snare_keeps: float = 1.0

## How much burning a blow that lands leaves behind, scaled by what got through and by the
## body's fire resistance: a drake's breath. Nought for a blow that sets nothing alight.
var burn: float = 0.0

## How long the fire it leaves on the floor burns, in seconds, nought for none.
var leaves_fire: float = 0.0

## How long a curse it lays on what it lands on lasts, in seconds, nought for none; see
## [Curse].
var curse_seconds: float = 0.0

## How much harder it lands from behind, struck at a back turned to it: one for a blow that
## cares nothing where it lands. A void assassin's knife.
var backstab: float = 1.0

## Who or what struck it, for an instance to say who killed whom (decision 0055): "player:" and
## an account, "creature:" and what it was, "trap", or nothing.
var source: String = ""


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
	copy.poison = poison
	copy.snare_seconds = snare_seconds
	copy.snare_keeps = snare_keeps
	copy.burn = burn
	copy.leaves_fire = leaves_fire
	copy.curse_seconds = curse_seconds
	copy.backstab = backstab
	copy.source = source
	return copy
