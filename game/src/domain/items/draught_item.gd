class_name DraughtItem
extends ItemDefinition
## Something to drink that puts a body back together.
##
## Carried in the pack, never worn, and gone once drunk. A draught heals a share
## of what the drinker can take rather than a fixed amount, so it is worth the
## same to a delver in leather and to one in plate.

## How much of the drinker's whole health one draught restores, from 0 to 1.
@export_range(0.0, 1.0, 0.01) var heal_ratio: float = 0.75

## Whether it lifts a curse as well: blessed water does, and no healing draught.
@export var lifts_curse: bool = false


func is_wearable() -> bool:
	return false


## How much a draught restores to a body that can take [param capacity] in all,
## missing [param missing] of it. Never more than is missing.
func heal_for(capacity: float, missing: float) -> float:
	return minf(maxf(0.0, capacity) * heal_ratio, maxf(0.0, missing))


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if heal_ratio <= 0.0:
		problems.append("%s: a draught that heals nothing" % id)
	return problems
