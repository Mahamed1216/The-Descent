class_name TrophyItem
extends ItemDefinition
## Something taken off the dead that is worth carrying home: a skull, a jawbone,
## a handful of knucklebones.
##
## Carried, never worn. Its worth is what somebody above ground will give for it,
## which is what makes a trophy a question of weight and room rather than of
## stats: a bag full of bones is a bag with no room for a sword.

## What it fetches when sold, in gold.
@export_range(0, 100000, 1) var value: int = 0


func is_wearable() -> bool:
	return false


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if value < 0:
		problems.append("%s: a trophy cannot be worth less than nothing" % id)
	return problems
