class_name EquipmentSummary
extends RefCounted
## Everything an actor's equipment adds up to.
##
## The second and final aggregation in the pipeline. The first composes one
## item; this composes everything worn plus the set rungs it earns, and hands
## out the few numbers the rest of the game actually consumes.
##
## Most importantly it produces one [Resistances], which is exactly what
## [Combatant] already takes. Armour needed no change to the damage code at all.

## The composed block: reductions added, multipliers multiplied.
var stats: ItemStats = ItemStats.new()

## Combined weight of everything worn.
##
## Deliberately NOT added to the carried load. Worn armour slows its wearer
## through [member ItemStats.move_multiplier] and costs them through
## [member ItemStats.stamina_multiplier], which is a separate and already
## punishing axis; charging it twice would make wearing a full set worse than
## carrying it. This is reported for the interface rather than consumed by the
## movement curve, and that is a decision, not an oversight.
var equipped_weight: float = 0.0

## How much can be carried before encumbrance bites.
var carry_capacity: float = 0.0

## Set rungs currently earned, for the interface to list.
var active_tiers: Array[SetBonusTier] = []

## How many pieces of each set are worn, keyed by set id.
var set_counts: Dictionary = {}

## The strongest darkness sight any earned rung grants while moving. One when
## nothing grants any.
var moving_darkness_sight: float = 1.0

## The strongest darkness sight any earned rung grants once still and adjusted.
var still_darkness_sight: float = 1.0

## How many worn pieces carry each tag, keyed by tag; see [Resonance].
var tag_counts: Dictionary = {}

## The resonances the worn pieces have woken.
var resonances: Array[Resonance] = []

## Every ability in force: each worn item's own, and each woken resonance's.
var abilities: Array[ItemAbility] = []


## The resistance profile armour produces. Feeds [Combatant] directly.
func to_resistances() -> Resistances:
	return stats.to_resistances()


## How loud this equipment makes its wearer. Zero is silent.
func get_noise_multiplier() -> float:
	return stats.noise_multiplier


## Movement speed multiplier from equipment, before weight is considered.
func get_move_multiplier() -> float:
	return stats.move_multiplier


## Stamina cost multiplier from equipment.
func get_stamina_multiplier() -> float:
	return stats.stamina_multiplier


## Weapon damage multiplier from the held weapon.
func get_damage_scale() -> float:
	return stats.damage_scale


## How many pieces of [param set_id] are worn.
func pieces_of(set_id: StringName) -> int:
	return int(set_counts.get(set_id, 0))


## Readable summary, for the interface and for debugging.
func describe() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%.1f kg worn, %.1f kg capacity" % [equipped_weight, carry_capacity])
	for tier in active_tiers:
		lines.append("(%d) %s" % [tier.pieces_required, tier.description])
	return "\n".join(lines)
