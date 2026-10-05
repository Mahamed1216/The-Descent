class_name CarriedLoadout
extends RefCounted
## Everything a run is carrying, as data rather than as scene nodes.
##
## Items used to live only in the [Equipment] node on the player, which dies with
## the scene. That was survivable while a run was one floor long; descending
## destroys the player and everything in their bag with them.
##
## So the run owns its items and the scene borrows them. [Equipment] is hydrated
## from this on entering a floor and written back on leaving it, whichever way
## the player leaves: stairs down, the gate out, or dying.
##
## Three containers, because they are three different promises:
##
## [b]bag[/b] is the grid. Lost on death.
## [b]worn[/b] is what is equipped. Also lost on death: the owner's rule is that
## death takes what you were wearing as well as what you were holding.
## [b]safe box[/b] is small and always comes home. It is the one thing a run can
## bank without reaching the gate, which makes it the decision it is meant to be:
## a very small amount of space for the thing you least want to lose.

## Cells in the safe box. Deliberately tiny. The design bible makes weight and
## space the real currency of a run, and a generous safe box would answer the
## extraction question before it was asked.
const SAFE_BOX_WIDTH: int = 2
const SAFE_BOX_HEIGHT: int = 2

var bag: InventoryGrid
var worn: Loadout
var safe_box: InventoryGrid

## Gold picked up on this run, carried like everything else in the bag: banked at
## the gate and gone with a death. Never the token; see decision 0019.
var gold: int = 0

## Reagents picked up on this run, counted rather than carried in cells, and at risk like
## gold. See [Satchel] and decision 0039.
var satchel: Satchel = Satchel.new()

## What the run has learned: the inscriptions of the Ancient City read on the way, carried home
## in the head like loot in the bag. Brought out through the gate it is kept for good; a death
## takes it with everything else. See [LoreBook].
var discoveries: Array[StringName] = []


func _init(
	bag_width: int = 10,
	bag_height: int = 6,
	sets: Array[ArmourSet] = [],
	carry_capacity: float = 22.0
) -> void:
	bag = InventoryGrid.new(bag_width, bag_height)
	worn = Loadout.new(sets, carry_capacity)
	safe_box = InventoryGrid.new(SAFE_BOX_WIDTH, SAFE_BOX_HEIGHT)


## Every item the run is carrying anywhere.
func all_items() -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	for placement in bag.get_placements():
		if placement.item != null:
			items.append(placement.item)
	items.append_array(worn.get_equipped())
	for placement in safe_box.get_placements():
		if placement.item != null:
			items.append(placement.item)
	return items


## Everything the player brought, leaving out what the run itself handed them.
##
## Whether a run came with a loadout of its own is asked of this rather than of
## [method all_items]: the draught every run is issued is in the bag before anyone
## has chosen anything, and a run carrying nothing but that has still chosen
## nothing.
func chosen_items() -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	for item in all_items():
		if not item.issued:
			items.append(item)
	return items


## Everything that would be lost if the run ended badly, which is the bag and the
## body but never the safe box.
func items_at_risk() -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	for placement in bag.get_placements():
		if placement.item != null:
			items.append(placement.item)
	items.append_array(worn.get_equipped())
	return items


## Everything in the safe box, which survives whatever happened.
func banked_items() -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	for placement in safe_box.get_placements():
		if placement.item != null:
			items.append(placement.item)
	return items


## Combined weight of the bag and the safe box. What is worn is not counted here,
## for the reason given on [member EquipmentSummary.equipped_weight].
func carried_weight() -> float:
	return bag.total_weight() + safe_box.total_weight()


## Empties everything. For a run that ended with nothing coming home.
func clear() -> void:
	bag.clear()
	worn.clear()
	safe_box.clear()
	gold = 0
	satchel.clear()
	discoveries.clear()


func to_dictionary() -> Dictionary:
	return {
		"bag": bag.to_dictionary(),
		"worn": worn.to_dictionary(),
		"safe_box": safe_box.to_dictionary(),
		"gold": gold,
		"satchel": satchel.to_dictionary(),
		"discoveries": discoveries.map(func(id: StringName) -> String: return String(id)),
	}


static func from_dictionary(
	data: Dictionary,
	catalogue: ItemCatalogue,
	sets: Array[ArmourSet] = [],
	carry_capacity: float = 22.0
) -> CarriedLoadout:
	var carried: CarriedLoadout = CarriedLoadout.new(1, 1, sets, carry_capacity)
	carried.bag = InventoryGrid.from_dictionary(data.get("bag", {}), catalogue)
	carried.safe_box = InventoryGrid.from_dictionary(data.get("safe_box", {}), catalogue)
	carried.worn.from_dictionary(data.get("worn", {}), catalogue)
	carried.gold = maxi(0, int(data.get("gold", 0)))
	# Absent from every run saved before the crucible, when there were no reagents.
	carried.satchel = Satchel.from_dictionary(data.get("satchel", {}))
	# Absent from every run saved before the Ancient City, when nothing had been read.
	for discovery: Variant in data.get("discoveries", []):
		var id: StringName = StringName(str(discovery))
		if not carried.discoveries.has(id):
			carried.discoveries.append(id)
	return carried
