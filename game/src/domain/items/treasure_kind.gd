class_name TreasureKind
extends Resource
## One kind of thing a floor may hide: gear of a rarity, a named unique, an organ, a relic, or a
## recipe book or torn page of a tier.
##
## How many a floor holds is decided once, for the whole floor, from [member rate]; where each
## lies is one of the floor's own containers or bodies. So the rare is rare by the run rather
## than by the container: a floor of two hundred urns holds no more Legendaries than a floor of
## twenty, and most runs hold none at all. Decision 0042.

enum Kind { GEAR, UNIQUE, ORGAN, RELIC, BOOK }

@export var kind: Kind = Kind.GEAR

## The rarity gear, an organ or a relic is found at. A named unique is always one of a kind, and
## a book's rarity is its recipe's, so neither reads this.
@export var rarity: ItemRarity.Tier = ItemRarity.Tier.RARE

## The recipe tier a book or page is of.
@export_range(1, 9, 1) var tier: int = 1

## How many a floor holds on average at [member min_depth]. The chance of at least one is
## 1 - e^-rate, so a small rate is near enough the chance itself.
@export_range(0.0, 10.0, 0.0001) var rate: float = 0.0

## How many more a floor holds for each floor below [member min_depth].
@export_range(0.0, 1.0, 0.0001) var rate_per_depth: float = 0.0

## The first floor it can be found on.
@export_range(1, 100, 1) var min_depth: int = 1

## The last floor it can be found on; nought for every floor below as well.
@export_range(0, 100, 1) var max_depth: int = 0


## How many a floor at [param depth] holds on average.
func rate_at(depth: int) -> float:
	if depth < min_depth or (max_depth > 0 and depth > max_depth):
		return 0.0
	return maxf(0.0, rate + rate_per_depth * float(depth - min_depth))


## Its name in the export the server reads.
func kind_name() -> String:
	return ["gear", "unique", "organ", "relic", "book"][kind]


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if max_depth > 0 and max_depth < min_depth:
		problems.append("treasure %s: max_depth is above min_depth" % kind_name())
	if kind == Kind.GEAR and rarity < ItemRarity.Tier.RARE:
		problems.append("treasure gear below Rare is ordinary loot, not treasure")
	return problems
