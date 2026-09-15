class_name RarityTable
extends Resource
## The whole rarity ladder as authored data.
##
## One table per biome, so the Forgotten Catacombs can be iron and leather while
## the Dragon Crypt is not, without either needing its own code path.

## The bands, in any order. Looked up by rarity rather than by index.
@export var bands: Array[RarityBand] = []


## The band describing [param rarity], or [code]null[/code].
func band_for(rarity: int) -> RarityBand:
	for band in bands:
		if band != null and int(band.rarity) == rarity:
			return band
	return null


## Rarities this table can actually produce, in ladder order.
func available_rarities() -> Array[int]:
	var found: Array[int] = []
	for rarity in ItemRarity.all():
		if band_for(rarity) != null:
			found.append(rarity)
	return found


## Rolls a rarity at [param depth], weighted by the bands.
##
## Returns [constant ItemRarity.Tier.COMMON] when the table is empty, so a
## misconfigured table produces a dull item rather than crashing a run.
func roll_rarity(depth: int, rng: DeterministicRng) -> int:
	var rarities: Array[int] = available_rarities()
	if rarities.is_empty():
		return ItemRarity.Tier.COMMON

	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for rarity in rarities:
		var weight: float = band_for(rarity).weight_at_depth(depth)
		weights.append(weight)
		total += weight

	if total <= 0.0:
		return rarities[0]
	return rarities[rng.pick_weighted_index(weights)]


## Problems that would make this table unusable, reported up front.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if bands.is_empty():
		problems.append("rarity table has no bands")

	var seen: Dictionary = {}
	for band in bands:
		if band == null:
			problems.append("null entry in bands")
			continue
		if seen.has(int(band.rarity)):
			problems.append("%s is defined twice" % ItemRarity.to_name(int(band.rarity)))
		seen[int(band.rarity)] = true
		problems.append_array(band.describe_problems())

	return problems
