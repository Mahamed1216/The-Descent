class_name RunProvisions
extends RefCounted
## What every run is handed at the door.
##
## One healing draught, every run, whatever the player brought: the owner's call,
## so that a first run is not lost to the first skeleton and a player learns the
## drink key before they need it. It is issued rather than given. An issued item is
## handed back when the run ends instead of being banked, so a draught handed out
## every run cannot be saved up into a stash full of them by never drinking one;
## see [RunSettlement].

## The draught every run starts with.
const DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"


## Issues the run's supplies into [param carried]'s bag, made from
## [param draught]. Returns what was issued, which is nothing when the bag has no
## room for it: a player who packed their bag to the brim chose to.
static func issue(carried: CarriedLoadout, draught: ItemDefinition) -> Array[ItemInstance]:
	var issued: Array[ItemInstance] = []
	if carried == null or draught == null:
		return issued

	var item: ItemInstance = ItemInstance.new(draught)
	item.rarity = ItemRarity.Tier.COMMON
	item.set_condition(1.0)
	item.issued = true
	if _place_last(carried.bag, item):
		issued.append(item)
	return issued


## Puts [param item] in the last cell of [param bag] it fits, scanning from the
## bottom right: out of the way of whatever the player picks up, which fills from
## the top left.
static func _place_last(bag: InventoryGrid, item: ItemInstance) -> bool:
	var size: Vector2i = bag.get_size()
	for y in range(size.y - 1, -1, -1):
		for x in range(size.x - 1, -1, -1):
			if bag.can_place(item, Vector2i(x, y), false):
				return bag.place(item, Vector2i(x, y)) != InventoryGrid.NONE
	return false
