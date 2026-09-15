class_name ArmourItem
extends ItemDefinition
## An armour base, carrying what it protects against and what it costs.
##
## The design bible pairs protection with noise and weight: "Heavy armour
## protects well but is loud and expensive to move in. Light armour improves
## mobility and stealth but provides little forgiveness." Those are the three
## multipliers below, and Phase 4 already built every system they feed.

## Damage multipliers this piece contributes. Composed with every other worn
## piece into the single [Resistances] that [Combatant] consumes.
@export var resistances: Resistances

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


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if not ItemSlot.is_armour(slot) and slot != ItemSlot.Slot.ACCESSORY:
		problems.append("%s: armour must occupy an armour or accessory slot" % id)
	if set_id != &"" and not ItemSlot.is_armour(slot):
		problems.append("%s: only armour slots count towards a set" % id)
	return problems
