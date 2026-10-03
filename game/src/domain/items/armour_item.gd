class_name ArmourItem
extends ItemDefinition
## An armour base, carrying what it protects against and what it costs.
##
## The design bible pairs protection with noise and weight: "Heavy armour
## protects well but is loud and expensive to move in. Light armour improves
## mobility and stealth but provides little forgiveness." Those are the three
## multipliers below, and Phase 4 already built every system they feed.

## How much damage this piece takes off, per kind. These are REDUCTIONS, not
## multipliers, and they add across the six worn pieces before being converted
## once by [method Resistances.from_reductions].
##
## Multiplying six multipliers together would trend towards zero and hand out
## accidental immunity. Adding reductions and converting at the end gives
## natural diminishing returns that can never reach zero.
@export_range(0.0, 8.0, 0.01) var reduction_slash: float = 0.0

@export_range(0.0, 8.0, 0.01) var reduction_pierce: float = 0.0

@export_range(0.0, 8.0, 0.01) var reduction_blunt: float = 0.0

## Reduces incoming stagger impact rather than damage.
@export_range(0.0, 8.0, 0.01) var reduction_stagger: float = 0.0

## Reduces how much of a dose of poison is taken: a plague mask, breathed through.
@export_range(0.0, 8.0, 0.01) var reduction_poison: float = 0.0

## Reduces a burning blow and the burning it leaves: dragonscale.
@export_range(0.0, 8.0, 0.01) var reduction_fire: float = 0.0

## Protection multiplier at the worst and best roll quality. Scales how far this
## piece's resistances move away from neutral.
@export var protection_scale_range: Vector2 = Vector2(0.8, 1.2)

## How loud this piece makes its wearer. Above one for plate, below one for
## leather and cloth. Feeds the noise the Phase 4 [NoiseBus] carries.
@export_range(0.0, 4.0, 0.01) var noise_multiplier: float = 1.0

## Movement speed multiplier, on top of the weight it already adds.
@export_range(0.1, 2.0, 0.01) var move_multiplier: float = 1.0

## Stamina cost multiplier for sprinting, dodging and swinging.
@export_range(0.1, 4.0, 0.01) var stamina_multiplier: float = 1.0

## Extra carrying capacity, in kilograms. The accessory's whole purpose: the
## design bible makes valuable heavy objects an escort decision, so the thing
## that answers weight has to exist and has to cost something else.
@export_range(0.0, 100.0, 0.5) var carry_capacity_bonus: float = 0.0


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if not ItemSlot.is_armour(slot) and slot != ItemSlot.Slot.ACCESSORY:
		problems.append("%s: armour must occupy an armour or accessory slot" % id)
	if set_id != &"" and not ItemSlot.is_armour(slot):
		problems.append("%s: only armour slots count towards a set" % id)
	return problems
