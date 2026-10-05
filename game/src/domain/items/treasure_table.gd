class_name TreasureTable
extends Resource
## What a floor hides, decided once for the whole floor rather than container by container.
##
## A floor holds a hundred or more sources. Rolled one at a time, every one of them would be a
## small chance of something rare, and so many small chances made the rare certain: a
## Legendary on most runs, every capped book found within weeks. Instead each kind of treasure
## has a rate a floor, and the floor draws how many it holds from that rate, then hides each in
## one of its own sources, by the source's treasure weight. A floor of two hundred urns holds no
## more than a floor of twenty, and most runs hold no Legendary at all. Decision 0042.
##
## The server rolls the same rules over the sources a floor declared, from the run's secret seed;
## this copy is for offline play and the tests.

const DEFAULT_PATH: String = "res://src/resources/items/treasure.tres"

## The most of any one kind a floor holds, whatever its rate says: a guard against a typo.
const MOST_OF_A_KIND: int = 12

@export var kinds: Array[TreasureKind] = []


## What a floor at [param depth] hides, given the loot table of each of its sources in order (null
## for one that holds only gold): every find, by the index of the source it lies in.
func roll(
	tables: Array[LootTable], depth: int, library: RecipeLibrary, rng: DeterministicRng
) -> Dictionary:
	var found: Dictionary = {}
	for index in kinds.size():
		var kind: TreasureKind = kinds[index]
		if kind == null:
			continue
		var stream: DeterministicRng = rng.derive("kind:%d" % index)
		var count: int = mini(
			MOST_OF_A_KIND, TreasureTable.poisson(kind.rate_at(depth), stream.derive("count"))
		)
		for find in count:
			var one: DeterministicRng = stream.derive("find:%d" % find)
			var host: int = _host(kind, tables, depth, one.derive("host"))
			if host < 0:
				continue
			var item: ItemInstance = _item(kind, tables[host], depth, library, one)
			if item == null:
				continue
			if not found.has(host):
				found[host] = []
			(found[host] as Array).append(item)
	return found


## How many turned up, when [param mean] is expected: Poisson, by inversion. A floor's treasure
## counts are small, so the loop is short.
static func poisson(mean: float, rng: DeterministicRng) -> int:
	if mean <= 0.0:
		return 0
	var roll: float = rng.next_float(0.0, 1.0)
	var term: float = exp(-mean)
	var total: float = term
	var count: int = 0
	while roll > total and count < 100:
		count += 1
		term *= mean / float(count)
		total += term
	return count


## Which source a find of [param kind] lies in, or -1 when none on the floor could hold it.
func _host(kind: TreasureKind, tables: Array[LootTable], depth: int, rng: DeterministicRng) -> int:
	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for table in tables:
		var weight: float = _host_weight(kind, table, depth)
		weights.append(weight)
		total += weight
	if total <= 0.0:
		return -1
	return rng.pick_weighted_index(weights)


static func _host_weight(kind: TreasureKind, table: LootTable, depth: int) -> float:
	if table == null:
		return 0.0
	if kind.kind == TreasureKind.Kind.BOOK:
		return maxf(0.0, table.library_chance)
	if table.treasure_entries(kind.kind, depth).is_empty():
		return 0.0
	return maxf(0.0, table.treasure_weight)


## The item a find of [param kind] in a source drawing on [param table] is.
func _item(
	kind: TreasureKind, table: LootTable, depth: int, library: RecipeLibrary, rng: DeterministicRng
) -> ItemInstance:
	if kind.kind == TreasureKind.Kind.BOOK:
		if library == null:
			return null
		var page: ItemDefinition = library.roll_of_tier(kind.tier, depth, rng.derive("recipe"))
		return (
			null if page == null else ItemFactory.roll(page, 0, depth, [], null, rng.derive("item"))
		)
	var entries: Array[LootEntry] = table.treasure_entries(kind.kind, depth)
	if entries.is_empty():
		return null
	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for entry in entries:
		weights.append(maxf(0.0, entry.weight))
		total += maxf(0.0, entry.weight)
	var chosen: LootEntry = (
		entries[rng.derive("entry").pick_weighted_index(weights)]
		if total > 0.0
		else entries[rng.derive("entry").next_int(0, entries.size() - 1)]
	)
	return ItemFactory.roll(
		chosen.definition,
		int(kind.rarity),
		depth,
		table.affix_pool,
		table.rarity_table,
		rng.derive("item")
	)


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	for kind in kinds:
		if kind == null:
			problems.append("null treasure kind")
			continue
		problems.append_array(kind.describe_problems())
	return problems
