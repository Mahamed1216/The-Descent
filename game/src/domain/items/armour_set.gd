class_name ArmourSet
extends Resource
## An armour set and the rungs it offers.
##
## The design bible gives each set a behaviour to encourage: Knight rewards
## blocking doorways and protecting allies, Assassin rewards concealment and
## broken line of sight, Ranger rewards stationary observation, Thief rewards
## interaction and escape. In this phase those identities are expressed through
## the stats each rung grants; the behaviour triggers themselves are Phase 12.

@export var id: StringName = &""
@export var display_name: String = ""

## Flavour, and a statement of what the set is for.
@export_multiline var description: String = ""

## The rungs, in any order. Sorted by requirement when they are earned.
@export var tiers: Array[SetBonusTier] = []


## Every rung earned by wearing [param pieces] of this set, in ascending order.
##
## Cumulative: four pieces earns the two piece rung as well as the four, which
## is what makes each extra piece feel like a step rather than a swap.
func tiers_for(pieces: int) -> Array[SetBonusTier]:
	var earned: Array[SetBonusTier] = []
	for tier in tiers:
		if tier != null and pieces >= tier.pieces_required:
			earned.append(tier)
	earned.sort_custom(
		func(a: SetBonusTier, b: SetBonusTier) -> bool: return a.pieces_required < b.pieces_required
	)
	return earned


## Problems that would make this set unusable.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("armour set has no id")

	var seen: Dictionary = {}
	for tier in tiers:
		if tier == null:
			problems.append("%s: null tier" % id)
			continue
		if seen.has(tier.pieces_required):
			problems.append("%s: two rungs at %d pieces" % [id, tier.pieces_required])
		seen[tier.pieces_required] = true
	return problems
