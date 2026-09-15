class_name AffixDefinition
extends Resource
## One modifier an item can carry.
##
## The design bible wants rare items to change how you play rather than how hard
## you hit, so an affix declares what *kind* of thing it is:
##
## - [b]STAT[/b] raises a number. Capped per rarity, so an item cannot be a
##   stack of damage rolls.
## - [b]PROPERTY[/b] changes a behaviour: quieter, lighter, faster to swing.
## - [b]TRAIT[/b] is identity defining. Guaranteed from Legendary upward.
##
## Compatibility is declared rather than discovered. [AffixRoller] prunes its
## candidate pool as it picks, so an invalid pair is never reachable instead of
## being rejected after the fact.

## What sort of modifier this is.
enum Kind { STAT, PROPERTY, TRAIT }

@export var id: StringName = &""
@export var display_name: String = ""

@export var kind: Kind = Kind.STAT

## At most one affix per group may appear on an item, so a blade cannot roll
## three different sharpness affixes.
@export var group: StringName = &""

## What this affix is, for exclusion rules to refer to.
@export var tags: Array[StringName] = []

## An affix carrying any of these tags cannot appear alongside this one. Checked
## in both directions, so only one side has to declare the incompatibility.
@export var excludes_tags: Array[StringName] = []

## Slots this may appear on. Empty means any slot.
@export var allowed_slots: Array[int] = []

## Families this may appear on. Empty means any family.
@export var allowed_families: Array[StringName] = []

## Lowest rarity that may carry this affix.
@export var min_rarity: ItemRarity.Tier = ItemRarity.Tier.WORN

## Selection weight among valid candidates.
@export_range(0.0, 100.0, 0.1) var weight: float = 1.0

## Multiplier on weapon damage.
@export_range(0.0, 4.0, 0.01) var damage_scale: float = 1.0

## Multiplier on how far armour resistances move from neutral.
@export_range(0.0, 4.0, 0.01) var protection_scale: float = 1.0

## Multiplier on the item's weight. Below one is the design bible's answer to
## heavy valuables: a lighter version of the same thing is genuinely better.
@export_range(0.05, 4.0, 0.01) var weight_scale: float = 1.0

## Multiplier on the noise the wearer makes. Zero is silent.
@export_range(0.0, 4.0, 0.01) var noise_scale: float = 1.0

## Multiplier on movement speed.
@export_range(0.1, 3.0, 0.01) var move_scale: float = 1.0

## Multiplier on stamina costs.
@export_range(0.1, 4.0, 0.01) var stamina_scale: float = 1.0


## Whether this affix merely raises a number.
func is_stat() -> bool:
	return kind == Kind.STAT


## Whether this affix is identity defining.
func is_trait() -> bool:
	return kind == Kind.TRAIT


## Problems that would make this affix unusable.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("affix has no id")
	if weight <= 0.0:
		problems.append("%s: zero weight would never be chosen" % id)
	for tag in tags:
		if excludes_tags.has(tag):
			problems.append("%s: excludes its own tag '%s'" % [id, tag])
	return problems
