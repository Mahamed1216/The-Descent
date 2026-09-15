class_name LootEntry
extends Resource
## One weighted row of a loot table.

## What may drop. Null rows are reported rather than silently skipped.
@export var definition: ItemDefinition

## Selection weight among the table's rows.
@export_range(0.0, 1000.0, 0.1) var weight: float = 1.0

## Fewest of this item to drop when the row is chosen.
@export_range(1, 20, 1) var count_min: int = 1

## Most of this item to drop when the row is chosen.
@export_range(1, 20, 1) var count_max: int = 1

## Always drops, regardless of weight or how many rolls the table makes. Used
## for the thing a creature is defined by carrying.
@export var guaranteed: bool = false


## How many of this row to drop.
func roll_count(rng: DeterministicRng) -> int:
	return rng.next_int(mini(count_min, count_max), maxi(count_min, count_max))


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if definition == null:
		problems.append("loot entry has no item")
	if count_min > count_max:
		problems.append("count_min exceeds count_max")
	if weight <= 0.0 and not guaranteed:
		problems.append("a zero weight row that is not guaranteed can never drop")
	return problems
