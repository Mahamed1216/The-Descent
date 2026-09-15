class_name AffixRules
extends RefCounted
## What makes a set of affixes legal.
##
## Deliberately separate from [AffixRoller]. The roller guarantees validity by
## construction; these functions re-derive it from scratch, so the property test
## can check the roller's output without asking the roller whether it approves.
## The same split as [FloorValidator] against [FloorGenerator] in Phase 3.


## Whether two affixes may share an item.
##
## Exclusions are symmetric: only one side has to declare the incompatibility.
static func conflicts(a: AffixDefinition, b: AffixDefinition) -> bool:
	if a == null or b == null:
		return false
	if a == b or a.id == b.id:
		return true
	if a.group != &"" and a.group == b.group:
		return true
	return _tags_clash(a, b) or _tags_clash(b, a)


## Whether [param affix] may appear on this item at all.
static func may_appear_on(affix: AffixDefinition, definition: ItemDefinition, rarity: int) -> bool:
	if affix == null or definition == null:
		return false
	if rarity < int(affix.min_rarity):
		return false
	if not affix.allowed_slots.is_empty() and not affix.allowed_slots.has(int(definition.slot)):
		return false
	if not affix.allowed_families.is_empty():
		return affix.allowed_families.has(definition.family)
	return true


## Whether no two affixes in [param chosen] conflict.
static func is_valid_combination(chosen: Array[AffixDefinition]) -> bool:
	for index in chosen.size():
		for other in range(index + 1, chosen.size()):
			if conflicts(chosen[index], chosen[other]):
				return false
	return true


## How many affixes in [param chosen] are of [param kind].
static func count_of_kind(chosen: Array[AffixDefinition], kind: int) -> int:
	var total: int = 0
	for affix in chosen:
		if affix != null and int(affix.kind) == kind:
			total += 1
	return total


## Every way [param chosen] breaks the rules for this item and rarity.
##
## Empty means the set is legal. Used by the tests rather than by the roller.
static func describe_problems(
	chosen: Array[AffixDefinition], definition: ItemDefinition, rarity: int, band: RarityBand
) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	if not is_valid_combination(chosen):
		problems.append("incompatible affixes rolled together")
	for affix in chosen:
		if not may_appear_on(affix, definition, rarity):
			problems.append("'%s' cannot appear on %s" % [affix.id, definition.id])

	if band == null:
		return problems

	if chosen.size() > band.affix_max:
		problems.append("%d affixes exceeds the band maximum %d" % [chosen.size(), band.affix_max])
	var stats: int = count_of_kind(chosen, AffixDefinition.Kind.STAT)
	if stats > band.stat_affix_cap:
		problems.append("%d stat affixes exceeds the cap %d" % [stats, band.stat_affix_cap])
	if band.requires_trait and count_of_kind(chosen, AffixDefinition.Kind.TRAIT) < 1:
		problems.append("%s must carry a trait" % ItemRarity.to_name(rarity))

	return problems


static func _tags_clash(a: AffixDefinition, b: AffixDefinition) -> bool:
	for tag in a.excludes_tags:
		if b.tags.has(tag):
			return true
	return false
