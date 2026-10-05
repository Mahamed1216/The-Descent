class_name ItemFactory
extends RefCounted
## Rolls a complete item from a base, deterministically.
##
## Every stage draws from its own named stream derived from the one passed in,
## the same defence [FloorGenerator] uses. Adding a stage later then cannot
## shift what an old seed rolled for the earlier ones, and changing how
## conditions are rolled cannot move which affixes an item got.
##
## This is the single entry point for creating an item. Nothing else constructs
## an [ItemInstance] with rolled values, so there is one place where the
## determinism guarantee has to hold.


## Rolls an item of a specified rarity.
static func roll(
	definition: ItemDefinition,
	rarity: int,
	depth: int,
	pool: Array[AffixDefinition],
	table: RarityTable,
	rng: DeterministicRng
) -> ItemInstance:
	var instance: ItemInstance = ItemInstance.new(definition)
	if definition == null:
		return instance

	# One of a kind: whole, at its best and as it was made, whatever the roll.
	if definition.unique:
		instance.rarity = ItemRarity.Tier.NAMED_UNIQUE
		instance.quality = 1.0
		instance.condition = 1.0
		instance.provenance.found_on_depth = depth
		instance.provenance.found_in_seed = rng.get_seed()
		return instance

	# Something that is never worn has no affix to carry: a Keen draught would be a
	# stat line on a thing that has no stats. Its rarity is how hard it is to come
	# by, fixed by its definition (a Mythic reagent, a Legendary recipe book), or
	# Common for a thing that does not say.
	if not definition.is_wearable():
		instance.rarity = (
			definition.fixed_rarity if definition.fixed_rarity >= 0 else ItemRarity.Tier.COMMON
		)
		instance.condition = definition.roll_condition(rng.derive("condition"))
		instance.provenance.found_on_depth = depth
		instance.provenance.found_in_seed = rng.get_seed()
		return instance

	instance.rarity = rarity
	var band: RarityBand = null if table == null else table.band_for(rarity)

	instance.quality = (0.5 if band == null else band.roll_quality(rng.derive("quality")))
	instance.condition = definition.roll_condition(rng.derive("condition"))

	if band != null and not pool.is_empty():
		instance.affixes = AffixRoller.roll(definition, rarity, pool, band, rng.derive("affixes"))

	instance.provenance.found_on_depth = depth
	instance.provenance.found_in_seed = rng.get_seed()
	return instance


## Rolls an item, choosing its rarity from the table first.
static func roll_any(
	definition: ItemDefinition,
	depth: int,
	pool: Array[AffixDefinition],
	table: RarityTable,
	rng: DeterministicRng
) -> ItemInstance:
	var rarity: int = ItemRarity.Tier.COMMON
	if table != null:
		rarity = table.roll_rarity(depth, rng.derive("rarity"))
	return roll(definition, rarity, depth, pool, table, rng)


## Everything wrong with [param instance], re-derived from scratch.
##
## Used by the tests rather than by the factory, so a sweep over many seeds is
## checking the result against the rules instead of asking the factory whether
## it approves of its own work.
static func describe_problems(instance: ItemInstance, table: RarityTable) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if instance == null or instance.definition == null:
		problems.append("item has no base definition")
		return problems

	if instance.quality < 0.0 or instance.quality > 1.0:
		problems.append("quality %f is outside 0..1" % instance.quality)
	if instance.condition < 0.0 or instance.condition > 1.0:
		problems.append("condition %f is outside 0..1" % instance.condition)

	var band: RarityBand = null if table == null else table.band_for(instance.rarity)
	if band == null:
		return problems

	if instance.quality < band.quality_min - 0.0001:
		problems.append("quality is below the band window")
	if instance.quality > band.quality_max + 0.0001:
		problems.append("quality is above the band window")

	problems.append_array(
		AffixRules.describe_problems(instance.affixes, instance.definition, instance.rarity, band)
	)
	return problems
