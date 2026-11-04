class_name Inventory
extends RefCounted
## What an actor is carrying, and what it costs them.
##
## Wraps an [InventoryGrid] with a carrying capacity, and turns the two into the
## load ratio the movement curve already understands. The design bible makes
## weight a real decision: "Valuable heavy objects create escort decisions."
##
## The ratio feeds [method MovementSolver.load_multiplier] unchanged, so the
## encumbrance curve tested back in Phase 1 needed no edit to become real. Above
## one is overloaded, where that curve punishes beyond its normal slope.

## Emitted whenever the contents or the capacity change.
signal changed
## Emitted when the actor crosses into or out of being overloaded.
signal overloaded(is_overloaded: bool)

var _grid: InventoryGrid
var _capacity: float
var _was_overloaded: bool = false


func _init(width: int, height: int, capacity: float) -> void:
	_grid = InventoryGrid.new(width, height)
	_capacity = maxf(0.01, capacity)


func get_grid() -> InventoryGrid:
	return _grid


## Takes over an existing grid instead of the one made on construction.
##
## Used when a floor begins: the run already owns its bag as data, and the scene
## borrows it rather than copying it. Copying would mean every floor transition
## had a write-back step to forget, and forgetting it loses a bag of loot with no
## error to show for it.
func adopt_grid(grid: InventoryGrid) -> void:
	if grid == null or grid == _grid:
		return
	_grid = grid
	_notify()


func get_capacity() -> float:
	return _capacity


## Sets how much can be carried before encumbrance bites. Driven by equipment,
## which is the accessory's entire purpose.
func set_capacity(value: float) -> void:
	var updated: float = maxf(0.01, value)
	if is_equal_approx(updated, _capacity):
		return
	_capacity = updated
	_notify()


func get_carried_weight() -> float:
	return _grid.total_weight()


## Carried weight over capacity. Zero is empty, one is full, above one is
## overloaded.
func get_load_ratio() -> float:
	return get_carried_weight() / _capacity


func is_overloaded() -> bool:
	return get_load_ratio() > 1.0


## Puts [param item] wherever it fits. Returns false when there is no room.
##
## Refusing on space alone is deliberate: being over capacity slows you down, it
## does not stop you picking something up. Whether to carry it out is the
## player's decision, not the inventory's.
func try_add(item: ItemInstance) -> bool:
	if _grid.place_auto(item) == InventoryGrid.NONE:
		return false
	_notify()
	return true


## Puts [param item] at a specific place.
func try_place(item: ItemInstance, origin: Vector2i, rotated: bool = false) -> bool:
	if _grid.place(item, origin, rotated) == InventoryGrid.NONE:
		return false
	_notify()
	return true


## Lifts an item out.
func take(index: int) -> ItemInstance:
	var item: ItemInstance = _grid.take(index)
	if item != null:
		_notify()
	return item


## Turns a carried item where it stands.
func rotate(index: int) -> bool:
	if not _grid.rotate_at(index):
		return false
	_notify()
	return true


## Drops everything. Phase 6 decides what dying costs.
func clear() -> void:
	_grid.clear()
	_notify()


## Everything carried, for the interface and for saving.
func get_items() -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	for placement in _grid.get_placements():
		if placement.item != null:
			items.append(placement.item)
	return items


## Says the contents changed when they were changed through the grid itself: an arrow spent from
## a bundle, which is no placement made or taken, or a bundle spent to nothing ([Quiver]).
func notify_changed() -> void:
	_notify()


func _notify() -> void:
	changed.emit()
	var now_overloaded: bool = is_overloaded()
	if now_overloaded != _was_overloaded:
		_was_overloaded = now_overloaded
		overloaded.emit(now_overloaded)
