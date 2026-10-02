class_name ShieldItem
extends ItemDefinition
## A shield, carried in the off hand, and the guard it gives.
##
## The design bible: "Shields create cover, block sightlines, and protect teams."
## What a shield does in this slice is the first of those: held up, it turns a
## blow better than a blade can. A wider arc, more of the blow stopped, and less
## wind spent stopping it.
##
## It takes the off hand, which is where a torch is carried. That is the choice the
## bible sets up in saying a carried torch occupies a hand: a shield and a burning
## torch cannot be held together, and a lantern that hangs from the belt is what
## lets a delver have both.

## How the carrier guards while this is held, in place of their own guard.
@export var guard: BlockProfile

## How fast the carrier moves with this raised, as a share of their pace, in place of the
## weapon's own: it is the shield being held up, not the blade. A buckler is light on the
## arm; a grave shield is a door to carry.
@export_range(0.0, 1.0, 0.05) var block_move_multiplier: float = 0.6

## How much of a blow lands when it is struck from behind this shield, as a share of the
## weapon's light swing: attacking with the guard still up. Always less than a swing made
## with the guard down, and less behind a big shield, which leaves the blade little room.
@export_range(0.0, 1.0, 0.05) var guarded_strike_share: float = 0.5


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if slot != ItemSlot.Slot.OFFHAND:
		problems.append("%s: a shield is carried in the off hand" % id)
	if guard == null:
		problems.append("%s: a shield needs a guard" % id)
	return problems
