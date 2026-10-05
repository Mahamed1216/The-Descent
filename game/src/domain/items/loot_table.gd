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

## The chance this gives up any gold at all, from 0 to 1. Gold is decided apart
## from the rows, so a body can hold a sword and a few coins, or only the coins.
@export_range(0.0, 1.0, 0.01) var gold_chance: float = 0.0

## How much gold, when there is any, on the first floor: fewest and most.
@export var gold_range: Vector2i = Vector2i.ZERO

## How much more gold each floor deeper holds, as a share of the first floor's.
@export_range(0.0, 2.0, 0.05) var gold_per_depth: float = 0.25

## The chance this gives up a reagent, from 0 to 1. Which one is the reagents' own data: each
## names the tables it turns up in and the floors it turns up on. See [ReagentItem].
@export_range(0.0, 1.0, 0.01) var reagent_chance: float = 0.0

## How likely this kind of source is to be where a floor's recipe books and torn pages lie,
## against the floor's other sources; nought for one that never holds them. How many a floor
## holds is the floor's treasure to say. See [TreasureTable] and decision 0042.
@export_range(0.0, 1.0, 0.005) var library_chance: float = 0.0

## How likely this kind of source is to be where a floor's other treasure lies, against the
## floor's other sources: a knight's body before a barrel. See [TreasureTable].
@export_range(0.0, 100.0, 0.1) var treasure_weight: float = 1.0


## Whether [param definition] is placed only by a floor's treasure, never by a source's own roll:
## a named unique, an organ or a relic. Decision 0042.
static func is_treasure_only(definition: ItemDefinition) -> bool:
	return (
		definition != null
		and (definition.unique or definition is OrganItem or definition is RelicItem)
	)


## How much gold this gives up at [param depth], drawn from [param rng]. Zero when
## the chance says none.
func roll_gold(depth: int, rng: DeterministicRng) -> int:
	if gold_chance <= 0.0 or gold_range.y <= 0:
		return 0
	if not rng.derive("chance").chance(gold_chance):
		return 0
	var low: int = maxi(0, mini(gold_range.x, gold_range.y))
	var high: int = maxi(gold_range.x, gold_range.y)
	var base: int = rng.derive("amount").next_int(low, high)
	return maxi(1, roundi(float(base) * (1.0 + gold_per_depth * float(maxi(0, depth - 1)))))


## Rows that always drop at [param depth].
func guaranteed_entries(depth: int = 1) -> Array[LootEntry]:
	var rows: Array[LootEntry] = []
	for entry in entries:
		if _ordinary(entry) and entry.guaranteed and entry.drops_at(depth):
			rows.append(entry)
	return rows


## Rows that are picked by weight at [param depth]. A row for a deeper floor is left out
## altogether rather than weighted to nothing, so the chance of nothing stays what the
## table says it is.
func weighted_entries(depth: int = 1) -> Array[LootEntry]:
	var rows: Array[LootEntry] = []
	for entry in entries:
		if (
			_ordinary(entry)
			and not entry.guaranteed
			and entry.weight > 0.0
			and entry.drops_at(depth)
		):
			rows.append(entry)
	return rows


## The rows a floor's treasure of [param kind] could be at [param depth], when it lies in a
## source drawing on this table: its ordinary gear, its named uniques, its organs or its relics.
func treasure_entries(kind: TreasureKind.Kind, depth: int) -> Array[LootEntry]:
	var rows: Array[LootEntry] = []
	for entry in entries:
		if entry == null or entry.definition == null or not entry.drops_at(depth):
			continue
		var definition: ItemDefinition = entry.definition
		var fits: bool = false
		match kind:
			TreasureKind.Kind.GEAR:
				fits = definition.is_wearable() and not is_treasure_only(definition)
			TreasureKind.Kind.UNIQUE:
				fits = definition.unique
			TreasureKind.Kind.ORGAN:
				fits = definition is OrganItem
			TreasureKind.Kind.RELIC:
				fits = definition is RelicItem
		if fits:
			rows.append(entry)
	return rows


## A row a source's own roll may give up: anything but treasure.
static func _ordinary(entry: LootEntry) -> bool:
	return entry != null and not is_treasure_only(entry.definition)


## How many weighted picks to make at [param depth].
func roll_count(depth: int, rng: DeterministicRng) -> int:
	var extra: int = int(rolls_per_depth * float(maxi(0, depth - 1)))
	var low: int = mini(rolls_min, rolls_max)
	var high: int = maxi(rolls_min, rolls_max)
	return rng.next_int(low, high) + extra


## Picks one row by weight at [param depth], or [code]null[/code] for the chance of
## nothing.
func pick_entry(rng: DeterministicRng, depth: int = 1) -> LootEntry:
	var rows: Array[LootEntry] = weighted_entries(depth)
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
