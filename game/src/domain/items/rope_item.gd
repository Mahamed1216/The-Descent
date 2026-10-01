class_name RopeItem
extends ItemDefinition
## A climbing rope: a way out of a floor from wherever the delver is standing.
##
## Extraction is a place, and the walk to it is where runs are lost. A rope is the
## faster way out the owner asked for: thrown up to whatever is above, it is climbed
## in [member climb_seconds] of standing still, heard by anything nearby, and a blow
## or a step pulls the climber back down. Gone once climbed.

## How long the climb takes, standing still, in seconds.
@export_range(1.0, 30.0, 0.5) var climb_seconds: float = 6.0

## How far the creak of the rope carries each second of the climb.
@export_range(0.0, 1200.0, 1.0) var climb_loudness: float = 300.0


func is_wearable() -> bool:
	return false


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if climb_seconds <= 0.0:
		problems.append("%s: a rope that takes no time to climb" % id)
	return problems
