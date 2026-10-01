class_name LootRoller
extends RefCounted
## Turns a loot table into actual items.
##
## Every drop derives its own stream from the one passed in, so what a corpse
## holds depends on which corpse it is rather than on the order bodies happened
## to be searched in. Without that, killing the same two skeletons in a
## different order would produce different loot from the same seed: the sort of
## bug that passes every test and fails in play.


## Rolls everything [param table] drops at [param depth].
static func roll(table: LootTable, depth: int, rng: DeterministicRng) -> Array[ItemInstance]:
	var dropped: Array[ItemInstance] = []
	if table == null:
		return dropped

	for entry in table.guaranteed_entries(depth):
		_add_from(dropped, entry, table, depth, rng.derive("guaranteed:%s" % entry.definition.id))

	var picks: int = table.roll_count(depth, rng.derive("count"))
	for index in picks:
		var chosen: LootEntry = table.pick_entry(rng.derive("pick:%d" % index), depth)
		if chosen == null:
			continue
		_add_from(dropped, chosen, table, depth, rng.derive("roll:%d" % index))

	return dropped


## Rolls the loot for one identified source.
##
## [param source_id] is a stable index assigned when the floor was built, never
## a kill order or a node path, so searching bodies in any order gives the same
## results from the same seed.
static func roll_for_source(
	table: LootTable, depth: int, source_id: int, floor_rng: DeterministicRng
) -> Array[ItemInstance]:
	return roll(table, depth, floor_rng.derive("source:%d" % source_id))


## How much gold the identified source gives up, from a stream of its own, so the
## coins in a body never change what items it held or the other way round.
static func gold_for_source(
	table: LootTable, depth: int, source_id: int, floor_rng: DeterministicRng
) -> int:
	if table == null:
		return 0
	return table.roll_gold(depth, floor_rng.derive("source:%d" % source_id).derive("gold"))


static func _add_from(
	dropped: Array[ItemInstance],
	entry: LootEntry,
	table: LootTable,
	depth: int,
	rng: DeterministicRng
) -> void:
	if entry.definition == null:
		return
	var count: int = entry.roll_count(rng.derive("count"))
	for index in count:
		dropped.append(
			ItemFactory.roll_any(
				entry.definition,
				depth,
				table.affix_pool,
				table.rarity_table,
				rng.derive("item:%d" % index)
			)
		)
