class_name RelicItem
extends ItemDefinition
## An item that changes a rule rather than a number.
##
## The design bible reserves this shape for the things that make a run famous:
## effects that "introduce unusual tactics" instead of adding damage. The first
## one protects what you were carrying when you died.
##
## Charges are the price of that. A relic that always worked would remove the
## extraction decision entirely, so it works exactly [member charges] times and
## is then an ordinary lump of metal you are still carrying.

## How many times this can be used before it is spent.
@export_range(1, 20, 1) var charges: int = 5

## Whether this protects the items at risk when the carrier dies.
##
## The one behaviour authored so far. Later relics declare their own, which is
## why this is a flag on the definition rather than a subclass per relic.
@export var protects_gear_on_death: bool = true


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if charges < 1:
		problems.append("%s: a relic with no charges can never do anything" % id)
	return problems
