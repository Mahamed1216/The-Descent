class_name DelverPack
extends RefCounted
## What one player carries in an instance, as its instance server keeps it (decision 0055).
##
## The server's copy is the one that counts: the bag, what is worn and the safe box, in the game's
## own [CarriedLoadout], with the purse of gold and the keys picked up on the run. A player's
## machine keeps a copy to show and to arrange, and asks for its arrangement to be taken, as the
## stash is (decision 0036): the server takes it only if it holds exactly what the player carries
## and every piece of it fits, by the same grids and the same slots as offline. Nothing comes into
## a pack but by being picked up, and nothing leaves it but by being put down, used, or settled.
##
## What the run hands out rather than the player carries in (the draught every run is issued, and
## the sword and torch a player who packed nothing at all goes down with, as offline) is issued: it
## exists only here, and never comes home.

## Why an arrangement was refused.
const NOT_HELD: String = "not_held"
const MISSING: String = "missing"
const DOES_NOT_FIT: String = "does_not_fit"
const WRONG_SLOT: String = "wrong_slot"

## What a run that packed nothing goes down with, issued, as offline.
const STARTING_WEAPON: String = "res://src/resources/items/weapons/iron_sword.tres"
const STARTING_LIGHT: String = "res://src/resources/items/lights/pitch_torch.tres"

## The armour sets whose bonuses a delver earns, and what one carries before gear adds to it: the
## offline delver's own, as `player.tscn` gives its equipment.
const ARMOUR_SETS: Array[String] = [
	"res://src/resources/items/sets/knight_set.tres",
	"res://src/resources/items/sets/assassin_set.tres",
	"res://src/resources/items/sets/archer_set.tres",
	"res://src/resources/items/sets/dragonscale_set.tres",
]
const BASE_CARRY_CAPACITY: float = 22.0

## Everything carried.
var carried: CarriedLoadout = CarriedLoadout.new()
## The run this is, as the service knows it; empty for a pack nobody's service knows of.
var run_id: String = ""
## Gold picked up on the run.
var purse: int = 0
## The keys picked up on this floor, by id.
var keys: Dictionary = {}
## The organ fitted to the player's body.
var organ: ItemInstance = null
## The class of the player's character, as the service says, or empty for a pack nobody's service
## knows of: the delver keeps the authored body. Decision 0069.
var class_id: StringName = &""
## And how it looks, as the server keeps it (decision 0072).
var look: CharacterLook = CharacterLook.new()


func _init() -> void:
	var sets: Array[ArmourSet] = []
	for path in ARMOUR_SETS:
		sets.append(load(path) as ArmourSet)
	carried.worn.configure(sets, BASE_CARRY_CAPACITY)


## A pack as the service describes a player's run ([code]GET /v1/instances/:id/players/:id[/code]),
## with whatever of a first kit was packed put on (decision 0076), and the run's issued supplies
## added.
static func from_service(body: Dictionary, catalogue: ItemCatalogue) -> DelverPack:
	var pack: DelverPack = DelverPack.new()
	var run: Dictionary = body.get("run", {}) as Dictionary
	pack.run_id = str(run.get("id", ""))
	pack.purse = maxi(0, int(run.get("gold", 0)))
	var chosen: int = 0
	for row: Variant in body.get("items", []):
		if not row is Dictionary:
			continue
		var item: ItemInstance = Online.item_from_server(row as Dictionary, catalogue)
		if item == null:
			continue
		chosen += 1
		if bool((row as Dictionary).get("safe_box", false)):
			if pack.carried.safe_box.place_auto(item) != InventoryGrid.NONE:
				continue
		if pack.carried.bag.place_auto(item) == InventoryGrid.NONE:
			# Packed in the camp, so it fitted there: never dropped for want of a cell here.
			pack.carried.safe_box.place_auto(item)
	var organ: Variant = body.get("organ", null)
	if organ is Dictionary:
		pack.organ = Online.item_from_server(organ as Dictionary, catalogue)
	var character: Variant = body.get("character", null)
	if character is Dictionary:
		pack.class_id = StringName(str((character as Dictionary).get("classId", "")))
		pack.look = CharacterLook.from_dictionary((character as Dictionary).get("look", {}))
	var definition: ClassDefinition = pack.class_definition()
	if definition != null:
		pack.carried.worn.base_carry_capacity = definition.carry_capacity
	ClassKit.put_on(pack.carried)
	pack.issue(chosen == 0)
	return pack


## The class of the player's character, or null when there is none.
func class_definition() -> ClassDefinition:
	if class_id == &"":
		return null
	return ClassRoster.shipped().find(class_id)


## Issues the run's supplies: the draught, and for a run that packed nothing, a sword in hand and a
## torch, as offline.
func issue(empty_handed: bool) -> void:
	RunProvisions.issue(carried, load(RunProvisions.DRAUGHT) as ItemDefinition)
	if not empty_handed:
		return
	for path in [STARTING_WEAPON, STARTING_LIGHT]:
		var given: ItemInstance = ItemInstance.new(load(path) as ItemDefinition)
		given.issued = true
		given.set_condition(1.0)
		carried.worn.equip(given.get_slot(), given)


## What the gear carried does to whoever carries it.
func effects() -> LoadoutEffects:
	return LoadoutEffects.of(carried.worn, carried.carried_weight())


## Every item carried, wherever it is.
func items() -> Array[ItemInstance]:
	return carried.all_items()


## The item called [param item_id] carried anywhere, or null.
func find(item_id: String) -> ItemInstance:
	for item in carried.all_items():
		if item.item_id == item_id:
			return item
	return null


## Puts [param item] in the bag wherever it fits, as picking something up offline does. Whether
## there was room.
func take(item: ItemInstance) -> bool:
	return item != null and carried.bag.place_auto(item) != InventoryGrid.NONE


## Takes [param item_id] out of wherever it is carried. What was taken, or null.
func remove(item_id: String) -> ItemInstance:
	for grid: InventoryGrid in [carried.bag, carried.safe_box]:
		for placement in grid.get_placements():
			if placement.item != null and placement.item.item_id == item_id:
				return grid.take(grid.index_at(placement.origin))
	for slot: int in ItemSlot.Slot.values():
		var worn: ItemInstance = carried.worn.get_item(slot)
		if worn != null and worn.item_id == item_id:
			return carried.worn.unequip(slot)
	return null


## The service's ids of what is in the safe box, which comes home whatever happens.
func safe_box_ids() -> Array[String]:
	var ids: Array[String] = []
	for placement in carried.safe_box.get_placements():
		if placement.item != null and not placement.item.issued:
			ids.append(placement.item.item_id)
	return ids


## The first draught in the bag, the issued one first, as offline; or null.
func draught() -> ItemInstance:
	var chosen: ItemInstance = null
	for placement in carried.bag.get_placements():
		var item: ItemInstance = placement.item
		if item == null or not item.definition is DraughtItem:
			continue
		if chosen == null or (item.issued and not chosen.issued):
			chosen = item
	return chosen


## Everything carried, for the player's own machine: each item in full and where it lies.
func snapshot() -> Dictionary:
	var listed: Array = []
	for item in carried.all_items():
		listed.append(item.to_dictionary())
	var laid: Dictionary = layout_of(carried)
	laid["items"] = listed
	laid["gold"] = purse
	return laid


## Where everything in [param carrying] lies, by id: what a player's machine proposes when its pack
## shuts, and what [method arrange] takes.
static func layout_of(carrying: CarriedLoadout) -> Dictionary:
	return {
		"bag": _cells_of(carrying.bag),
		"box": _cells_of(carrying.safe_box),
		"worn": _worn_of(carrying.worn),
	}


## Takes the arrangement [param proposal] ({"bag", "box", "worn"}, as [method snapshot] lays
## them out) if it holds exactly what is carried and every piece of it fits. Why not, or nothing.
func arrange(proposal: Dictionary) -> String:
	var held: Dictionary = {}
	for item in carried.all_items():
		held[item.item_id] = item
	var bag: InventoryGrid = InventoryGrid.new(carried.bag.get_size().x, carried.bag.get_size().y)
	var box: InventoryGrid = InventoryGrid.new(
		carried.safe_box.get_size().x, carried.safe_box.get_size().y
	)
	var worn: Loadout = Loadout.new()
	var placed: Dictionary = {}
	for pair: Array in [[proposal.get("bag", []), bag], [proposal.get("box", []), box]]:
		var refusal: String = _place_all(pair[0], pair[1] as InventoryGrid, held, placed)
		if not refusal.is_empty():
			return refusal
	for entry: Variant in proposal.get("worn", []):
		var row: Dictionary = entry if entry is Dictionary else {}
		var item: ItemInstance = held.get(str(row.get("id", "")), null)
		if item == null or placed.has(item.item_id):
			return NOT_HELD
		var slot: int = int(row.get("slot", -1))
		if worn.get_item(slot) != null or worn.equip(slot, item) == item:
			return WRONG_SLOT
		placed[item.item_id] = true
	if placed.size() != held.size():
		return MISSING
	_adopt(bag, box, worn)
	return ""


func _place_all(rows: Variant, grid: InventoryGrid, held: Dictionary, placed: Dictionary) -> String:
	if not rows is Array:
		return DOES_NOT_FIT
	for entry: Variant in rows:
		var row: Dictionary = entry if entry is Dictionary else {}
		var item: ItemInstance = held.get(str(row.get("id", "")), null)
		if item == null or placed.has(item.item_id):
			return NOT_HELD
		var origin: Vector2i = Vector2i(int(row.get("x", -1)), int(row.get("y", -1)))
		if grid.place(item, origin, bool(row.get("r", false))) == InventoryGrid.NONE:
			return DOES_NOT_FIT
		placed[item.item_id] = true
	return ""


## Makes the arrangement checked into the one carried, keeping the loadout itself, which the
## armour sets and the carrying capacity are configured on.
func _adopt(bag: InventoryGrid, box: InventoryGrid, worn: Loadout) -> void:
	carried.bag.clear()
	for placement in bag.get_placements():
		carried.bag.place(placement.item, placement.origin, placement.rotated)
	carried.safe_box.clear()
	for placement in box.get_placements():
		carried.safe_box.place(placement.item, placement.origin, placement.rotated)
	carried.worn.clear()
	for item in worn.get_equipped():
		carried.worn.equip(item.get_slot(), item)


static func _cells_of(grid: InventoryGrid) -> Array:
	var cells: Array = []
	for placement in grid.get_placements():
		if placement.item != null:
			(
				cells
				. append(
					{
						"id": placement.item.item_id,
						"x": placement.origin.x,
						"y": placement.origin.y,
						"r": placement.rotated,
					}
				)
			)
	return cells


static func _worn_of(worn: Loadout) -> Array:
	var slots: Array = []
	for slot: int in ItemSlot.Slot.values():
		var item: ItemInstance = worn.get_item(slot)
		if item != null:
			slots.append({"id": item.item_id, "slot": slot})
	return slots
