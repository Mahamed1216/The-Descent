class_name ManaDraughtItem
extends ItemDefinition
## A draught that puts mana back. Decision 0071.
##
## Like a healing draught, a little more limited, as the owner asked: half the pool rather than
## three quarters of health, sold dearer, found half as often, and never issued for a run. It
## takes bag and belt room a healing draught would, which is the choice Elden Ring's shared flask
## count makes. Kept apart from [DraughtItem] so the drink key, which takes the first healing
## draught there is, never drinks one by mistake.

## How much of the drinker's whole mana one draught restores, from 0 to 1.
@export_range(0.0, 1.0, 0.01) var mana_ratio: float = 0.5


## Carried in the pack, never worn.
func is_wearable() -> bool:
	return false


## How much a draught restores to a pool of [param capacity], missing [param missing] of it.
func mana_for(capacity: float, missing: float) -> float:
	return minf(maxf(0.0, capacity) * mana_ratio, maxf(0.0, missing))


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if mana_ratio <= 0.0:
		problems.append("%s: a mana draught that restores nothing" % id)
	return problems
