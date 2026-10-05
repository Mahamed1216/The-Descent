class_name Satchel
extends RefCounted
## Reagents, counted rather than carried in cells: a pinch of grave dust takes no room in the
## pack. Decision 0039.
##
## One on the run, at risk like gold (banked through the gate, lost with a death), and one at
## home beside the stash, which is what the crucible draws on. Counts only; a reagent has no
## roll, no condition and no rarity of its own beyond what its definition says.

## Emitted whenever a count changes.
signal changed

var _counts: Dictionary = {}


## How many of [param id] there are.
func count(id: StringName) -> int:
	return int(_counts.get(id, 0))


## Every reagent held, by id, in a stable order.
func ids() -> Array[StringName]:
	var held: Array[StringName] = []
	for id: Variant in _counts.keys():
		held.append(id as StringName)
	held.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return held


## Every reagent held, all counted together.
func total() -> int:
	var sum: int = 0
	for value: Variant in _counts.values():
		sum += int(value)
	return sum


func is_empty() -> bool:
	return _counts.is_empty()


## Adds [param amount] of [param id]. Nothing for an empty id or a count below one.
func add(id: StringName, amount: int = 1) -> void:
	if id == &"" or amount < 1:
		return
	_counts[id] = count(id) + amount
	changed.emit()


## Takes [param amount] of [param id] if there are that many. Returns false, taking nothing,
## if there are not.
func take(id: StringName, amount: int = 1) -> bool:
	if amount < 1 or count(id) < amount:
		return false
	var left: int = count(id) - amount
	if left == 0:
		_counts.erase(id)
	else:
		_counts[id] = left
	changed.emit()
	return true


## Moves everything in [param other] into this one, leaving [param other] empty.
func absorb(other: Satchel) -> void:
	if other == null or other == self:
		return
	for id in other.ids():
		_counts[id] = count(id) + other.count(id)
	other.clear()
	changed.emit()


func clear() -> void:
	if _counts.is_empty():
		return
	_counts.clear()
	changed.emit()


## Replaces every count with [param counts], as the server reports them.
func replace(counts: Dictionary) -> void:
	_counts.clear()
	for id: Variant in counts.keys():
		var amount: int = int(counts[id])
		if amount > 0:
			_counts[StringName(str(id))] = amount
	changed.emit()


func to_dictionary() -> Dictionary:
	var saved: Dictionary = {}
	for id in ids():
		saved[String(id)] = count(id)
	return saved


## Rebuilt from saved data. Counts below one, and anything that is not a number, are dropped:
## a save file is data from outside the program.
static func from_dictionary(data: Variant) -> Satchel:
	var satchel: Satchel = Satchel.new()
	if data is Dictionary:
		satchel.replace(data as Dictionary)
	return satchel
