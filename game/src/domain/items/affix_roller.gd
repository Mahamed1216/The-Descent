class_name AffixRoller
extends RefCounted
## Draws a legal set of affixes from a pool.
##
## The acceptance criterion is that invalid combinations *cannot* roll, not that
## they are filtered afterwards, so this never offers an invalid candidate in the
## first place. The pool is re-filtered before every draw against everything
## already chosen, and there is no rejection loop.
##
## That matters for more than tidiness. The number of random draws is a function
## of the pool state alone, so adding an affix to a pool cannot desynchronise an
## old seed halfway through an item. And an over-constrained pool terminates by
## returning fewer affixes rather than spinning or emitting something illegal.
##
## [AffixRules] states the same rules as a whole-set predicate, so the tests can
## check this class's output without asking this class whether it approves.


## Rolls affixes for an item of [param rarity].
##
## Returns fewer than the band asks for when the pool runs out of legal
## candidates, which is always preferable to returning an illegal one.
static func roll(
	definition: ItemDefinition,
	rarity: int,
	pool: Array[AffixDefinition],
	band: RarityBand,
	rng: DeterministicRng
) -> Array[AffixDefinition]:
	var chosen: Array[AffixDefinition] = []
	if definition == null or band == null or pool.is_empty():
		return chosen

	var target: int = band.roll_affix_count(rng)
	if target <= 0:
		return chosen

	# The guaranteed trait is drawn first. Drawn last it could be crowded out by
	# the band's affix count, and "Legendary items guarantee an identity
	# defining trait" would quietly become "usually".
	if band.requires_trait:
		_draw_into(chosen, _traits_in(pool), definition, rarity, band, rng)

	while chosen.size() < target:
		if not _draw_into(chosen, pool, definition, rarity, band, rng):
			break

	return chosen


## Affixes from [param pool] that may still join [param chosen].
##
## This is the whole guarantee: anything this returns is legal to add right now,
## so picking from it cannot produce an invalid set.
static func eligible(
	pool: Array[AffixDefinition],
	definition: ItemDefinition,
	rarity: int,
	chosen: Array[AffixDefinition],
	band: RarityBand
) -> Array[AffixDefinition]:
	var stats_used: int = AffixRules.count_of_kind(chosen, AffixDefinition.Kind.STAT)
	var stats_full: bool = band != null and stats_used >= band.stat_affix_cap

	var candidates: Array[AffixDefinition] = []
	for affix in pool:
		if affix == null or not AffixRules.may_appear_on(affix, definition, rarity):
			continue
		# The stat cap is what stops a rare item being a stack of damage rolls.
		if stats_full and affix.is_stat():
			continue
		if _conflicts_with_any(affix, chosen):
			continue
		candidates.append(affix)
	return candidates


## Trait affixes only, for the guaranteed draw.
static func _traits_in(pool: Array[AffixDefinition]) -> Array[AffixDefinition]:
	var traits: Array[AffixDefinition] = []
	for affix in pool:
		if affix != null and affix.is_trait():
			traits.append(affix)
	return traits


## Draws one legal affix into [param chosen]. Returns false when none is legal.
static func _draw_into(
	chosen: Array[AffixDefinition],
	pool: Array[AffixDefinition],
	definition: ItemDefinition,
	rarity: int,
	band: RarityBand,
	rng: DeterministicRng
) -> bool:
	var candidates: Array[AffixDefinition] = eligible(pool, definition, rarity, chosen, band)
	if candidates.is_empty():
		return false

	var weights: PackedFloat32Array = PackedFloat32Array()
	for affix in candidates:
		weights.append(maxf(affix.weight, 0.0001))

	chosen.append(candidates[rng.pick_weighted_index(weights)])
	return true


static func _conflicts_with_any(affix: AffixDefinition, chosen: Array[AffixDefinition]) -> bool:
	for existing in chosen:
		if AffixRules.conflicts(affix, existing):
			return true
	return false
