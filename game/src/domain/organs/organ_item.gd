class_name OrganItem
extends ItemDefinition
## A monster organ that can be surgically installed.
##
## The design bible: "Rare monster organs can be surgically installed. Surgery is
## expensive and risky. Organs create powerful tradeoffs and are major economic
## sinks." The tradeoff is the point. An organ that only helped would be a stat
## increase wearing a more interesting name.
##
## An [ItemDefinition] because an organ is found, carried and stashed like
## anything else before it is installed. It occupies bag space on the way out of
## the dungeon, which is its own decision when the bag is full.
##
## Every effect below is data. Nothing in the vision code asks which organ this
## is, so the next one needs a resource rather than a branch.

## How this organ changes the view distance, before any light penalty.
@export_range(0.1, 4.0, 0.01) var view_distance_multiplier: float = 1.0

## How far it can see with no light at all, in pixels.
##
## The Eye of Cthulhu's advantage. Ordinary eyes are zero, and a room with no
## torch in it is simply black.
@export_range(0.0, 1024.0, 1.0) var dark_vision_radius: float = 0.0

## Brightness above which this organ is overwhelmed. Zero means it never is.
@export_range(0.0, 8.0, 0.05) var light_sensitivity_threshold: float = 0.0

## What being overwhelmed does to the view distance. One is no penalty.
@export_range(0.0, 1.0, 0.01) var dazzled_view_multiplier: float = 1.0

## How much a web holds a body with this installed: one as for anyone, nought for a body
## webs cannot hold at all; see [Snare].
@export_range(0.0, 4.0, 0.05) var web_hold: float = 1.0

## How much of any dose of poison is taken: below one passes some of it by.
@export_range(0.0, 4.0, 0.05) var poison_taken: float = 1.0

## How much of what a draught heals is healed: below one is a body that mends badly.
@export_range(0.0, 4.0, 0.05) var healing_taken: float = 1.0

## How far the eyes of creatures are sensed through walls, in pixels; nought for none.
@export_range(0.0, 1024.0, 1.0) var senses_creatures: float = 0.0

## How much harder every blow lands on a body with this installed: above one is a body made
## open to harm.
@export_range(0.25, 4.0, 0.05) var damage_taken: float = 1.0

## What installing this costs in local currency.
@export_range(0, 100000, 1) var surgery_cost: int = 0

## What taking it out again costs.
##
## Removal is deliberately not free. Surgery should be a commitment rather than a
## loadout swapped between runs, and a rare organ should not be wasted by a
## change of mind either, so it comes out intact and it costs to do.
@export_range(0, 100000, 1) var removal_cost: int = 0

## One line on what it does and what it costs, for the interface.
@export_multiline var tradeoff: String = ""


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()

	# An organ with no drawback is a stat increase, and the bible is explicit
	# that these are tradeoffs. Caught here rather than in review.
	var helps: bool = (
		dark_vision_radius > 0.0
		or view_distance_multiplier > 1.0
		or web_hold < 1.0
		or poison_taken < 1.0
		or healing_taken > 1.0
		or senses_creatures > 0.0
		or damage_taken < 1.0
	)
	var hurts: bool = (
		(light_sensitivity_threshold > 0.0 and dazzled_view_multiplier < 1.0)
		or view_distance_multiplier < 1.0
		or web_hold > 1.0
		or poison_taken > 1.0
		or healing_taken < 1.0
		or damage_taken > 1.0
	)
	if helps and not hurts:
		problems.append("%s: an organ with no drawback is not a tradeoff" % id)
	if surgery_cost <= 0:
		problems.append("%s: surgery is meant to be expensive" % id)

	return problems
