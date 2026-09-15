class_name LootTable
extends Resource
## What something drops when it is searched.
##
## A real chance of nothing is declared rather than implied. The design bible
## has rival parties reading a floor by the corpses and missing loot left
## behind, which only means anything if a body might genuinely have been empty.

## The rows.
@export var entries: Array[LootEntry] = []

## Weight given to dropping nothing at all, against the sum of the rows.
@export_range(0.0, 1000.0, 0.1) var nothing_weight: float = 1.0

## Fewest weighted picks made, on top of any guaranteed rows.
@export_range(0, 10, 1) var rolls_min: int = 1

## Most weighted picks made.
@export_range(0, 10, 1) var rolls_max: int = 1

## Extra picks per floor of depth, so deeper floors are worth the risk.
@export_range(0.0, 2.0, 0.05) var rolls_per_depth: float = 0.0

## Affixes anything from this table may roll.
@export var affix_pool: Array[AffixDefinition] = []

## Which rarities this table can produce.
@export var rarity_table: RarityTable


## Rows that always drop.
func guaranteed_entries() -> Array[LootEntry]:
	var rows: Array[LootEntry] = []
	for entry in entries:
		if entry != null and entry.guaranteed:
			rows.append(entry)
	return rows


## Rows that are picked by weight.
func weighted_entries() -> Array[LootEntry]:
	var rows: Array[LootEntry] = []
	for entry in entries:
		if entry != null and not entry.guaranteed and entry.weight > 0.0:
			rows.append(entry)
	return rows


## How many weighted picks to make at [param depth].
func roll_count(depth: int, rng: DeterministicRng) -> int:
	var extra: int = int(rolls_per_depth * float(maxi(0, depth - 1)))
	var low: int = mini(rolls_min, rolls_max)
	var high: int = maxi(rolls_min, rolls_max)
	return rng.next_int(low, high) + extra


## Picks one row by weight, or [code]null[/code] for the chance of nothing.
func pick_entry(rng: DeterministicRng) -> LootEntry:
	var rows: Array[LootEntry] = weighted_entries()
	if rows.is_empty():
		return null

	var weights: PackedFloat32Array = PackedFloat32Array()
	for entry in rows:
		weights.append(entry.weight)
	weights.append(maxf(nothing_weight, 0.0))

	var index: int = rng.pick_weighted_index(weights)
	return null if index >= rows.size() else rows[index]


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if entries.is_empty():
		problems.append("loot table has no entries")
	if rolls_min > rolls_max:
		problems.append("rolls_min exceeds rolls_max")
	if rarity_table == null:
		problems.append("loot table has no rarity table")

	for entry in entries:
		if entry == null:
			problems.append("null entry in loot table")
			continue
		problems.append_array(entry.describe_problems())
	return problems
