class_name InventoryGrid
extends RefCounted
## A limited grid that large objects occupy several cells of.
##
## The design bible: "Inventory uses a limited grid. Large objects occupy
## multiple cells. Weight affects movement and stamina. Valuable heavy objects
## create escort decisions." Packing is meant to be a skill, and deciding what
## to leave behind under pressure is meant to hurt.
##
## Items can be rotated, so a 1x3 spear lies flat or stands upright and a full
## grid will often still take one more thing if you turn it. Auto-fit tries both
## orientations, preferring the item's natural one at any given position.
##
## Entirely pure: no node, no signal, no rng, no time. The interface turns a
## mouse position into a cell and everything after that is this class.
##
## Occupancy is a flat array holding placement id plus one, so zero means empty.
## Flat rather than a dictionary of cells: constant time lookup, deterministic
## iteration, no per-cell allocation, and it serialises to a plain array.

## Returned by [method place] and [method place_auto] when nothing was placed.
const NONE: int = -1


## One item sitting in the grid.
class Placement:
	extends RefCounted

	var item: ItemInstance = null
	var origin: Vector2i = Vector2i.ZERO
	var rotated: bool = false

	func _init(
		placed: ItemInstance = null, at: Vector2i = Vector2i.ZERO, is_rotated: bool = false
	) -> void:
		item = placed
		origin = at
		rotated = is_rotated

	## Footprint in cells, with rotation applied.
	func footprint() -> Vector2i:
		return InventoryGrid.footprint_of(item, rotated)


## Where an item would fit, if anywhere.
class Fit:
	extends RefCounted

	var found: bool = false
	var origin: Vector2i = Vector2i.ZERO
	var rotated: bool = false


var _width: int
var _height: int
var _cells: PackedInt32Array = PackedInt32Array()
var _placements: Dictionary = {}
var _next_index: int = 0


func _init(width: int, height: int) -> void:
	_width = maxi(1, width)
	_height = maxi(1, height)
	_cells.resize(_width * _height)
	_cells.fill(0)


## Footprint of [param item], with rotation swapping its axes.
static func footprint_of(item: ItemInstance, rotated: bool) -> Vector2i:
	if item == null:
		return Vector2i.ONE
	var size: Vector2i = item.get_grid_size()
	return Vector2i(size.y, size.x) if rotated else size


func get_size() -> Vector2i:
	return Vector2i(_width, _height)


## Every placement, in insertion order.
func get_placements() -> Array[Placement]:
	var placements: Array[Placement] = []
	for index: int in _placements.keys():
		placements.append(_placements[index])
	return placements


func get_count() -> int:
	return _placements.size()


## Placement id occupying [param cell], or [constant NONE].
func index_at(cell: Vector2i) -> int:
	if not _in_bounds(cell):
		return NONE
	var stored: int = _cells[cell.y * _width + cell.x]
	return NONE if stored == 0 else stored - 1


## Placement occupying [param cell], or [code]null[/code].
func placement_at(cell: Vector2i) -> Placement:
	var index: int = index_at(cell)
	return null if index == NONE else _placements.get(index)


## The item occupying [param cell], or [code]null[/code].
func item_at(cell: Vector2i) -> ItemInstance:
	var placement: Placement = placement_at(cell)
	return null if placement == null else placement.item


## Whether [param item] fits at [param origin].
##
## [param ignore_index] exists for rotating in place, where an item must not be
## judged to collide with itself.
func can_place(
	item: ItemInstance, origin: Vector2i, rotated: bool, ignore_index: int = NONE
) -> bool:
	if item == null:
		return false
	var size: Vector2i = footprint_of(item, rotated)
	if origin.x < 0 or origin.y < 0:
		return false
	if origin.x + size.x > _width or origin.y + size.y > _height:
		return false

	for y in size.y:
		for x in size.x:
			var occupant: int = index_at(origin + Vector2i(x, y))
			if occupant != NONE and occupant != ignore_index:
				return false
	return true


## Places [param item]. Returns its placement id, or [constant NONE].
func place(item: ItemInstance, origin: Vector2i, rotated: bool = false) -> int:
	if not can_place(item, origin, rotated):
		return NONE

	var index: int = _next_index
	_next_index += 1
	_placements[index] = Placement.new(item, origin, rotated)
	_fill(origin, footprint_of(item, rotated), index + 1)
	return index


## Places [param item] wherever it fits. Returns its id, or [constant NONE].
func place_auto(item: ItemInstance) -> int:
	var fit: Fit = find_fit(item)
	return NONE if not fit.found else place(item, fit.origin, fit.rotated)


## Where [param item] would go.
##
## Scans top left first, and at each position prefers the item's natural
## orientation, so a spear only lies flat when standing will not do.
func find_fit(item: ItemInstance) -> Fit:
	var fit: Fit = Fit.new()
	if item == null:
		return fit

	var size: Vector2i = item.get_grid_size()
	var square: bool = size.x == size.y

	for y in _height:
		for x in _width:
			for rotated in [false] if square else [false, true]:
				if can_place(item, Vector2i(x, y), rotated):
					fit.found = true
					fit.origin = Vector2i(x, y)
					fit.rotated = rotated
					return fit
	return fit


## Turns a placed item where it stands. Returns false when it would not fit.
func rotate_at(index: int) -> bool:
	var placement: Placement = _placements.get(index)
	if placement == null:
		return false
	if not can_place(placement.item, placement.origin, not placement.rotated, index):
		return false

	_fill(placement.origin, placement.footprint(), 0)
	placement.rotated = not placement.rotated
	_fill(placement.origin, placement.footprint(), index + 1)
	return true


## Lifts an item out, freeing exactly its own cells.
func take(index: int) -> ItemInstance:
	var placement: Placement = _placements.get(index)
	if placement == null:
		return null

	_fill(placement.origin, placement.footprint(), 0)
	_placements.erase(index)
	return placement.item


## Empties the grid.
func clear() -> void:
	_cells.fill(0)
	_placements.clear()


## Combined weight of everything carried.
func total_weight() -> float:
	var total: float = 0.0
	for index: int in _placements.keys():
		var item: ItemInstance = _placements[index].item
		if item != null:
			total += item.get_weight()
	return total


## Whether [param item] has nowhere to go.
func is_full_for(item: ItemInstance) -> bool:
	return not find_fit(item).found


## Everything in this grid, as plain data.
##
## Placement ids are deliberately not written out. They are an internal handle
## whose values depend on how many items have passed through the grid, so
## persisting them would make a save file depend on a run's history rather than
## on its contents.
func to_dictionary() -> Dictionary:
	var items: Array = []
	for placement in get_placements():
		if placement.item == null:
			continue
		(
			items
			. append(
				{
					"item": placement.item.to_dictionary(),
					"x": placement.origin.x,
					"y": placement.origin.y,
					"rotated": placement.rotated,
				}
			)
		)
	return {"width": _width, "height": _height, "items": items}


## Rebuilds a grid from [method to_dictionary].
##
## An item whose base is no longer in the catalogue is dropped rather than
## faked, and one that no longer fits where it was saved is placed wherever it
## does fit. A smaller grid in a later build must not silently delete what a
## player put in it.
static func from_dictionary(data: Dictionary, catalogue: ItemCatalogue) -> InventoryGrid:
	var grid: InventoryGrid = InventoryGrid.new(
		maxi(1, int(data.get("width", 1))), maxi(1, int(data.get("height", 1)))
	)

	for entry: Variant in data.get("items", []):
		var row: Dictionary = entry as Dictionary
		if row == null:
			continue
		var item: ItemInstance = ItemInstance.from_dictionary(row.get("item", {}), catalogue)
		if item == null:
			continue

		var origin: Vector2i = Vector2i(int(row.get("x", 0)), int(row.get("y", 0)))
		var rotated: bool = bool(row.get("rotated", false))
		if grid.place(item, origin, rotated) == NONE:
			grid.place_auto(item)
	return grid


func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _width and cell.y < _height


func _fill(origin: Vector2i, size: Vector2i, value: int) -> void:
	for y in size.y:
		for x in size.x:
			var cell: Vector2i = origin + Vector2i(x, y)
			if _in_bounds(cell):
				_cells[cell.y * _width + cell.x] = value
