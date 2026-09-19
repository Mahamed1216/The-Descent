class_name InventoryCursor
extends RefCounted
## What the hand is carrying while the bag is open.
##
## Picking something up, turning it, putting it somewhere and changing your mind
## are rules rather than drawing, so they live here and the screen only shows
## them. The one thing that must never happen is an item vanishing between two
## places, so every operation is all or nothing: a refused drop leaves the held
## item exactly where it was, still held, and [method cancel] can always put it
## back where it came from.
##
## Nothing here knows about a mouse, a cell size or a font. The interface turns a
## pixel into a cell and calls these.

## Emitted whenever what is held, or how it is turned, changes.
signal changed

## Used by [member from_slot] for something lifted out of the grid rather than
## off the body.
const FROM_GRID: int = -1

var _item: ItemInstance = null
var _rotated: bool = false
var _origin: Vector2i = Vector2i.ZERO

## How the item was turned when it was picked up, kept separately from the live
## rotation. Cancelling has to undo a rotation the player was only trying out,
## and putting the item back with its current footprint might not even fit.
var _origin_rotated: bool = false
var _from_slot: int = FROM_GRID


## What is being carried, or [code]null[/code].
func get_item() -> ItemInstance:
	return _item


## Whether the held item is turned from its natural orientation.
func is_rotated() -> bool:
	return _rotated


func is_holding() -> bool:
	return _item != null


## Footprint of the held item in cells, with rotation applied.
func footprint() -> Vector2i:
	return InventoryGrid.footprint_of(_item, _rotated)


## Empties the hand without putting the item anywhere.
##
## For the one operation that consumes an item outright: surgery takes the organ
## out of the world and into the body. Every other caller should be using
## [method drop_on_grid] or [method cancel], which always put it somewhere.
func take_out_of_hand() -> ItemInstance:
	var taken: ItemInstance = _item
	if taken != null:
		_clear()
	return taken


## Swaps what is in hand for [param item], keeping where it came from.
##
## For an upgrade, which consumes one item and produces another in the same
## gesture. Origin and rotation are deliberately preserved: cancelling after an
## upgrade should put the new thing where the old one was, not drop it somewhere
## else, and the player should never be briefly holding neither.
func replace_held(item: ItemInstance) -> bool:
	if _item == null or item == null:
		return false
	_item = item
	changed.emit()
	return true


## Turns the held item. Refused when nothing is held.
func rotate_held() -> bool:
	if _item == null:
		return false
	_rotated = not _rotated
	changed.emit()
	return true


## Lifts whatever is under [param cell] out of [param grid].
##
## Remembers where it came from and how it was turned, so cancelling restores
## the layout rather than approximating it.
func take_from_grid(grid: InventoryGrid, cell: Vector2i) -> bool:
	if _item != null or grid == null:
		return false

	var index: int = grid.index_at(cell)
	if index == InventoryGrid.NONE:
		return false

	var placement: InventoryGrid.Placement = grid.placement_at(cell)
	_origin = placement.origin
	_rotated = placement.rotated
	_origin_rotated = placement.rotated
	_from_slot = FROM_GRID
	_item = grid.take(index)

	changed.emit()
	return true


## Takes whatever is in [param slot] off the body.
func take_from_slot(loadout: Loadout, slot: int) -> bool:
	if _item != null or loadout == null or loadout.get_item(slot) == null:
		return false

	_item = loadout.unequip(slot)
	_rotated = false
	_from_slot = slot

	changed.emit()
	return true


## Puts the held item down with its top left corner at [param cell].
##
## Refused rather than swapped when something is in the way. Swapping would mean
## two items changing places in one click, which is the operation that loses one
## of them when it goes wrong.
func drop_on_grid(grid: InventoryGrid, cell: Vector2i) -> bool:
	if _item == null or grid == null:
		return false
	if grid.place(_item, cell, _rotated) == InventoryGrid.NONE:
		return false

	_clear()
	return true


## Puts the held item on the body in [param slot].
##
## Anything displaced comes back to the hand, so a swap is two deliberate
## actions and nothing is ever dropped on the floor by accident.
func drop_on_slot(loadout: Loadout, slot: int) -> bool:
	if _item == null or loadout == null:
		return false
	if _item.get_slot() != slot:
		return false

	var displaced: ItemInstance = loadout.equip(slot, _item)
	if displaced == _item:
		return false

	if displaced == null:
		_clear()
		return true

	# The hand is never empty between the two, so the displaced piece cannot be
	# lost even if the next click is refused.
	_item = displaced
	_rotated = false
	_from_slot = slot
	changed.emit()
	return true


## Puts the held item back exactly where it came from.
##
## Always succeeds when it came from the grid, because its own cells were freed
## when it was lifted and nothing else can have reached them while it was held.
func cancel(grid: InventoryGrid, loadout: Loadout) -> bool:
	if _item == null:
		return false

	var restored: bool = (
		_back_to_grid(grid) if _from_slot == FROM_GRID else _back_to_slot(grid, loadout)
	)
	if restored:
		_clear()
	return restored


func _back_to_slot(grid: InventoryGrid, loadout: Loadout) -> bool:
	if loadout != null and loadout.get_item(_from_slot) == null:
		loadout.equip(_from_slot, _item)
		return true
	# Something else is wearing that slot now. The bag is the fallback.
	return grid != null and grid.place_auto(_item) != InventoryGrid.NONE


func _back_to_grid(grid: InventoryGrid) -> bool:
	if grid == null:
		return false
	if grid.place(_item, _origin, _origin_rotated) != InventoryGrid.NONE:
		return true
	# Should be unreachable, since the item's own cells were freed when it was
	# lifted. Losing it is not an acceptable way to find out: anywhere in the bag
	# beats nowhere.
	return grid.place_auto(_item) != InventoryGrid.NONE


func _clear() -> void:
	_item = null
	_rotated = false
	_origin_rotated = false
	_from_slot = FROM_GRID
	changed.emit()
