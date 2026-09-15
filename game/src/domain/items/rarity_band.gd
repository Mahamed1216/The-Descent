class_name RarityBand
extends Resource
## What one rung of the rarity ladder is allowed to produce.
##
## This is where "the rarest items must not simply multiply damage" stops being
## an intention and becomes a rule. A band caps how many of its affixes may be
## plain stat increases, and from Legendary upward it requires a trait. A
## Legendary therefore cannot be six damage rolls, whatever the affix pool
## offers.
##
## Quality windows overlap between neighbouring bands on purpose, so a high roll
## Rare really can beat a poor Legendary in raw numbers, exactly as the design
## bible says it should.

## Which [enum ItemRarity.Tier] this band describes.
@export var rarity: ItemRarity.Tier = ItemRarity.Tier.COMMON

## Fewest affixes an item of this rarity carries.
@export_range(0, 12, 1) var affix_min: int = 0

## Most affixes an item of this rarity carries.
@export_range(0, 12, 1) var affix_max: int = 0

## How many of those affixes may be plain stat increases. The rest must be
## properties or traits, which is what stops a rare item being a damage stack.
@export_range(0, 12, 1) var stat_affix_cap: int = 1

## Whether an item of this rarity must carry a trait affix.
@export var requires_trait: bool = false

## Lowest roll quality this band can produce, from 0 to 1.
@export_range(0.0, 1.0, 0.01) var quality_min: float = 0.0

## Highest roll quality this band can produce.
@export_range(0.0, 1.0, 0.01) var quality_max: float = 1.0

## How often this rarity appears in loot, before depth scaling.
@export_range(0.0, 1000.0, 0.01) var loot_weight: float = 1.0

## Extra loot weight per floor of depth. Lets deep floors offer better items
## without a separate table per biome.
@export_range(0.0, 100.0, 0.01) var loot_weight_per_depth: float = 0.0


## Rolls a quality value inside this band.
func roll_quality(rng: DeterministicRng) -> float:
	if quality_max <= quality_min:
		return clampf(quality_min, 0.0, 1.0)
	return rng.next_float(quality_min, quality_max)


## How many affixes an item of this rarity carries.
func roll_affix_count(rng: DeterministicRng) -> int:
	var low: int = mini(affix_min, affix_max)
	var high: int = maxi(affix_min, affix_max)
	return rng.next_int(low, high)


## Loot weight for this band at [param depth].
func weight_at_depth(depth: int) -> float:
	return maxf(0.0, loot_weight + loot_weight_per_depth * float(maxi(0, depth - 1)))


## Problems that would make this band unusable.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var name: String = ItemRarity.to_name(rarity)

	if affix_min > affix_max:
		problems.append("%s: affix_min %d exceeds affix_max %d" % [name, affix_min, affix_max])
	if quality_min > quality_max:
		problems.append("%s: quality_min exceeds quality_max" % name)
	if requires_trait and affix_max < 1:
		problems.append("%s: requires a trait but rolls no affixes" % name)
	if stat_affix_cap > affix_max:
		problems.append("%s: stat cap %d exceeds affix_max" % [name, stat_affix_cap])
	if ItemRarity.requires_trait(rarity) and not requires_trait:
		problems.append("%s: the bible guarantees a trait at this rarity" % name)
	return problems
