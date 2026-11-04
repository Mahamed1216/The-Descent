class_name ItemInstance
extends RefCounted
## One actual item, rolled from a base.
##
## The design bible: "Each item combines a base item, equipment tier, rarity,
## stat rolls, affixes, condition, and possibly a special trait." All of those
## live here, and [method get_stats] composes them into the flat [ItemStats]
## everything downstream reads.
##
## The composition is one-way and happens in exactly one function:
##
## [codeblock]
## base item and tier
##   -> quality roll        one value scaling every range at once
##   -> affixes             multiply performance, add reductions
##   -> condition           applied LAST, and only to performance
## = ItemStats
## [/codeblock]
##
## Condition touching only performance is deliberate. A rusted sword swings
## worse, but it is not lighter and it is not worth less to carry out through
## extraction, so weight and capacity are exempt.
##
## Quality is a single number rather than a roll per stat. One value scaling
## everything is what makes "a high roll Rare can outperform a poor Legendary"
## hold across every stat at once instead of only sometimes.
##
## Saves store ids and the normalised rolls, never resolved values, so a balance
## change re-derives old items correctly.

## The source of item identity, made once and kept.
static var _crypto: Crypto = null

## Identity, and the one thing about an item that is not a roll.
##
## Two items can have the same base, rarity, quality, condition and affixes and
## still be different items. Nothing here could tell them apart before this, and
## the two bugs that caused are worth recording:
##
## 1. An insurance policy bound to an item by object reference, so cover was
##    lost the moment the game restarted and [member definition] was all that
##    survived. Insuring two identical swords insured neither of them twice.
## 2. Idempotency keys were built from [method Object.get_instance_id], which
##    Godot recycles. A new item inheriting a freed item's handle was refused a
##    legitimate purchase as one already made.
##
## Random rather than derived from the roll's seed, deliberately: two runs of
## the same seed produce the same sword twice, and they are still two swords.
## Phase 9 hands minting to the server, and this becomes the id it issued.
var item_id: String = ""

var definition: ItemDefinition = null

## Which rung of the ladder this rolled on.
var rarity: int = ItemRarity.Tier.COMMON

## Where this item sits inside its base's ranges, from 0 to 1.
var quality: float = 0.5

## The affixes it rolled. Guaranteed legal by [AffixRoller].
var affixes: Array[AffixDefinition] = []

## How worn it is, from 0 to 1.
var condition: float = 1.0

var provenance: ItemProvenance = ItemProvenance.new()

## Uses left on a [RelicItem]. Negative means "not a relic, does not apply", so a
## sword is never mistaken for a spent relic.
var charges_remaining: int = -1

## How many times this item has been re-rolled. See [Reroll].
##
## Counted per item and capped, because an uncapped re-roll is the shortest path
## from "buying tokens" to "buying the best sword in the game", and the token
## requirements forbid exactly that.
var reroll_count: int = 0

## Handed to the delver for one run rather than found or bought, like the draught
## every run starts with. Settlement hands an issued item back instead of banking
## it, so a supply given out every run cannot be piled up in a stash by not using
## it; see [RunProvisions].
var issued: bool = false

## Which copy it is, for a thing that exists in a fixed number: the seventh of twenty five
## copies of a recipe book. 0 for everything else, and for anything minted offline, where
## nothing counts copies. Decision 0039.
var serial: int = 0

## Bound to its owner: it comes home from a death, broken, and can never be traded or dropped
## for someone else to take. Permanent. Decision 0040.
var bound: bool = false

## The dye it is coloured with, by id, or empty for its own colours. Cosmetic only.
var dye: StringName = &""

## The character this was given to as its first kit, by [member Character.character_id], or
## empty for anything found, bought or made. A kit piece is used and repaired like anything else
## and nothing more, and crumbles when its character dies; see [ClassKit]. Decision 0069.
var kit_of: String = ""

var _stats: ItemStats = null


func _init(base: ItemDefinition = null) -> void:
	definition = base
	item_id = mint_id()
	var relic: RelicItem = base as RelicItem
	if relic != null:
		charges_remaining = relic.charges
	# A bundle of arrows counts its arrows the way a relic counts its uses: whole when made.
	var ammo: AmmoItem = base as AmmoItem
	if ammo != null:
		charges_remaining = ammo.stack


## A fresh identity.
##
## From [Crypto] rather than [method @GlobalScope.randi], because the global
## random number generator is off limits here by decision 0003 and because 128
## bits of real entropy means two items never collide, across machines or across
## a restart.
static func mint_id() -> String:
	if _crypto == null:
		_crypto = Crypto.new()
	return "itm-%s" % _crypto.generate_random_bytes(16).hex_encode()


## Whether this is a relic with uses left.
func has_charges() -> bool:
	return charges_remaining > 0


## Spends one use. Returns false when there was none to spend.
func spend_charge() -> bool:
	if not has_charges():
		return false
	charges_remaining -= 1
	return true


## The composed numbers. Computed once and cached until something changes.
func get_stats() -> ItemStats:
	if _stats == null:
		_stats = _resolve()
	return _stats


## Throws away the cached numbers. Called by anything that changes the item.
func mark_dirty() -> void:
	_stats = null


func set_condition(value: float) -> void:
	condition = clampf(value, 0.0, 1.0)
	mark_dirty()


## Wears the item down by [param amount].
func apply_wear(amount: float) -> void:
	set_condition(Condition.degraded(condition, amount))


## Whether it is too damaged to use.
func is_broken() -> bool:
	return Condition.is_broken(condition)


## What to call it: an earned name if it has one, otherwise the base name.
func get_display_name() -> String:
	var name: String = ""
	if provenance != null and provenance.earned_name != "":
		name = provenance.earned_name
	elif definition != null:
		name = definition.display_name

	# A relic's remaining uses are the only thing about it worth knowing at a
	# glance. Carrying a spent seal and a full one looks identical otherwise, and
	# the difference is whether the next death costs you everything.
	if charges_remaining >= 0:
		name += " (%d)" % charges_remaining
	return name


## Footprint in inventory cells, before rotation.
func get_grid_size() -> Vector2i:
	return Vector2i.ONE if definition == null else definition.grid_size


## Weight in kilograms, after any affix that lightens it.
func get_weight() -> float:
	return get_stats().weight


## Which slot it goes in.
func get_slot() -> int:
	return ItemSlot.Slot.WEAPON if definition == null else int(definition.slot)


## Whether it is a character's first kit, which cannot be sold, listed, insured, bound,
## re-rolled, dyed or have its light raised.
func is_kit() -> bool:
	return not kit_of.is_empty()


## Whether it carries an identity defining trait.
func has_trait() -> bool:
	return AffixRules.count_of_kind(affixes, AffixDefinition.Kind.TRAIT) > 0


func to_dictionary() -> Dictionary:
	var affix_ids: Array = []
	for affix in affixes:
		affix_ids.append(String(affix.id))

	return {
		"item_id": item_id,
		"definition": "" if definition == null else String(definition.id),
		"rarity": rarity,
		"quality": quality,
		"condition": condition,
		"affixes": affix_ids,
		"provenance": provenance.to_dictionary(),
		"charges_remaining": charges_remaining,
		"reroll_count": reroll_count,
		"issued": issued,
		"serial": serial,
		"bound": bound,
		"dye": String(dye),
		"kit_of": kit_of,
	}


## Rebuilds an item from saved data. Returns [code]null[/code] when its base is
## no longer in the catalogue, rather than producing a half item.
static func from_dictionary(data: Dictionary, catalogue: ItemCatalogue) -> ItemInstance:
	if catalogue == null:
		return null
	var base: ItemDefinition = catalogue.find_definition(
		StringName(str(data.get("definition", "")))
	)
	if base == null:
		return null

	var instance: ItemInstance = ItemInstance.new(base)
	# A save written before items had identity has none to restore, and an id
	# cannot be recovered from a file that never held one, so the item keeps the
	# fresh one it was just minted. That is the whole of the v3 to v4 migration.
	var saved_id: String = str(data.get("item_id", ""))
	if not saved_id.is_empty():
		instance.item_id = saved_id

	# Clamped, because a save file is data from outside the program. An
	# out-of-range rarity indexes nothing here, but it would carry an item past
	# the rules its band is supposed to enforce.
	instance.rarity = clampi(
		int(data.get("rarity", ItemRarity.Tier.COMMON)),
		ItemRarity.Tier.WORN,
		ItemRarity.Tier.NAMED_UNIQUE
	)
	instance.quality = clampf(float(data.get("quality", 0.5)), 0.0, 1.0)
	# Clamped up as well as down. A file claiming fewer re-rolls than were spent
	# is a file asking for more of them, which is the whole thing the cap is for.
	instance.reroll_count = clampi(int(data.get("reroll_count", 0)), 0, Reroll.MAX_REROLLS)
	# Absent from every save written before issued supplies existed, and those
	# items were all found or bought, so absent is not issued.
	instance.issued = bool(data.get("issued", false))
	# Absent from every save before numbered copies existed.
	instance.serial = maxi(0, int(data.get("serial", 0)))
	# Absent from every save written before binding and dyes, when nothing was bound or dyed.
	instance.bound = bool(data.get("bound", false))
	instance.dye = StringName(str(data.get("dye", "")))
	# Absent from every save written before characters, when nothing was anyone's kit.
	instance.kit_of = str(data.get("kit_of", ""))
	instance.condition = clampf(float(data.get("condition", 1.0)), 0.0, 1.0)
	instance.provenance = ItemProvenance.from_dictionary(data.get("provenance", {}))

	# Clamped to what the relic was authored with, so an edited file cannot hand
	# itself more uses of a limited relic than the relic ever had.
	var relic: RelicItem = base as RelicItem
	if relic != null:
		instance.charges_remaining = clampi(
			int(data.get("charges_remaining", relic.charges)), 0, relic.charges
		)
	# And a bundle of arrows to its stack: a file cannot carry thirty in a cell of twenty. One at
	# least, since a bundle with none in it is gone rather than kept.
	var ammo: AmmoItem = base as AmmoItem
	if ammo != null:
		instance.charges_remaining = clampi(
			int(data.get("charges_remaining", ammo.stack)), 1, ammo.stack
		)

	# Affixes are re-admitted one at a time against the same rules that govern a
	# roll, so a hand-edited file cannot load a combination the roller could
	# never produce. Unknown ids are dropped rather than invented.
	for id: Variant in data.get("affixes", []):
		var affix: AffixDefinition = catalogue.find_affix(StringName(str(id)))
		if affix == null:
			continue
		if not AffixRules.may_appear_on(affix, base, instance.rarity):
			continue
		var proposed: Array[AffixDefinition] = instance.affixes.duplicate()
		proposed.append(affix)
		if AffixRules.is_valid_combination(proposed):
			instance.affixes.append(affix)
	return instance


## Composes everything into the flat block. The one place it happens.
func _resolve() -> ItemStats:
	var stats: ItemStats = ItemStats.new()
	if definition == null:
		return stats

	stats.weight = definition.weight
	_apply_base(stats)
	_apply_affixes(stats)
	_apply_condition(stats)
	return stats


## The base item and its quality roll.
func _apply_base(stats: ItemStats) -> void:
	var weapon: WeaponItem = definition as WeaponItem
	if weapon != null:
		stats.damage_scale = lerpf(
			weapon.damage_scale_range.x, weapon.damage_scale_range.y, quality
		)
		stats.guard_break_scale = lerpf(
			weapon.guard_break_range.x, weapon.guard_break_range.y, quality
		)
		return

	var armour: ArmourItem = definition as ArmourItem
	if armour == null:
		return

	var protection: float = lerpf(
		armour.protection_scale_range.x, armour.protection_scale_range.y, quality
	)
	stats.reduction_slash = armour.reduction_slash * protection
	stats.reduction_pierce = armour.reduction_pierce * protection
	stats.reduction_blunt = armour.reduction_blunt * protection
	stats.reduction_stagger = armour.reduction_stagger * protection
	stats.reduction_poison = armour.reduction_poison * protection
	stats.reduction_fire = armour.reduction_fire * protection
	stats.noise_multiplier = armour.noise_multiplier
	stats.move_multiplier = armour.move_multiplier
	stats.stamina_multiplier = armour.stamina_multiplier
	stats.carry_capacity_bonus = armour.carry_capacity_bonus


func _apply_affixes(stats: ItemStats) -> void:
	for affix in affixes:
		if affix == null:
			continue
		stats.damage_scale *= affix.damage_scale
		stats.noise_multiplier *= affix.noise_scale
		stats.move_multiplier *= affix.move_scale
		stats.stamina_multiplier *= affix.stamina_scale
		stats.weight *= affix.weight_scale

		stats.reduction_slash *= affix.protection_scale
		stats.reduction_pierce *= affix.protection_scale
		stats.reduction_blunt *= affix.protection_scale
		stats.reduction_stagger *= affix.protection_scale
		stats.reduction_poison *= affix.protection_scale
		stats.reduction_fire *= affix.protection_scale


## Condition, applied last, and only to what an item does rather than what it is.
func _apply_condition(stats: ItemStats) -> void:
	var wear: float = Condition.performance_multiplier(condition)
	stats.damage_scale *= wear
	stats.guard_break_scale *= wear
	stats.reduction_slash *= wear
	stats.reduction_pierce *= wear
	stats.reduction_blunt *= wear
	stats.reduction_stagger *= wear
	stats.reduction_poison *= wear
	stats.reduction_fire *= wear
	# A frayed rope holds less. Capacity is something the item does rather than
	# something it is, so wear takes its share of it too.
	stats.carry_capacity_bonus *= wear
