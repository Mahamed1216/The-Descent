class_name AmmoItem
extends ItemDefinition
## What a bow looses: arrows, carried in bundles. Decisions 0069 and 0070.
##
## Phase 12's decision 3 made ammunition an item, so ranged weight competes with loot as the
## design bible's weight rules want. A bundle is one item in one cell, and how many arrows it
## holds is its [member ItemInstance.charges_remaining], up to [member stack]: a bundle of twenty
## is twenty arrows, spent one a shot until it is gone. See [Quiver] for the rules.
##
## A part bundle is worth its share of a whole one, so buying arrows, shooting all but one and
## selling the last back is never a way to make gold; see [ItemValue] and [Store].

## What looses it: a weapon whose [member WeaponItem.ammo] is this spends it.
@export var ammo: StringName = &"arrow"

## How many arrows one bundle holds when it is whole.
@export_range(1, 99, 1) var stack: int = 20

## The share of arrows loosed that can be picked up again where they fell: the rest break, or
## are lost in the dark.
@export_range(0.0, 1.0, 0.01) var recover_share: float = 0.34


## Carried in the pack, never worn.
func is_wearable() -> bool:
	return false


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if ammo == &"":
		problems.append("%s: ammunition that nothing looses" % id)
	if grid_size != Vector2i(1, 1):
		problems.append("%s: a bundle of arrows takes one cell" % id)
	return problems
