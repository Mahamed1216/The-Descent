class_name ItemValue
extends RefCounted
## What an item is worth, in local currency.
##
## One place, because a value that is computed differently by the insurer and the
## shop is an arbitrage the player will find long before anyone else does.
##
## Rarity sets the band and the roll moves within it, which is the same shape as
## the stat pipeline: the design bible's "a high roll Rare can outperform a poor
## Legendary" has to be true of price as well, or rarity becomes the only thing
## worth reading on an item.
##
## Condition counts, because a ruined sword is worth what it can still do. That
## also gives Phase 8's repair sink something to be worth paying for.

## What an item of each rarity is worth at an average roll and full condition.
## Indexed by [enum ItemRarity.Tier].
const BASE_VALUE: Array[int] = [8, 18, 40, 90, 200, 450, 1000, 2200, 5000, 12000]

## Fraction of an item's value charged to insure it.
##
## Deliberately steep. Insurance has to be a real decision about a specific item
## rather than something a careful player buys on everything they own, and the
## owner's framing was "a small amount" per item, not a policy on a whole bag.
const PREMIUM_FRACTION: float = 0.22

## Smallest premium worth charging. Below this the bookkeeping costs more than
## the cover.
const MINIMUM_PREMIUM: int = 4


## What [param item] is worth.
static func market_value(item: ItemInstance) -> int:
	if item == null or item.definition == null:
		return 0

	var base: int = _base_for(item.rarity)
	# The roll spans a band around the base rather than only adding to it, so a
	# poor Legendary really can be worth less than a superb Rare.
	var roll: float = 0.7 + 0.6 * clampf(item.quality, 0.0, 1.0)
	var wear: float = Condition.performance_multiplier(item.condition)

	return maxi(1, roundi(float(base) * roll * wear))


## What it costs to insure [param item].
static func insurance_premium(item: ItemInstance) -> int:
	if item == null:
		return 0
	return maxi(MINIMUM_PREMIUM, roundi(float(market_value(item)) * PREMIUM_FRACTION))


static func _base_for(rarity: int) -> int:
	if rarity < 0 or rarity >= BASE_VALUE.size():
		return BASE_VALUE[0]
	return BASE_VALUE[rarity]
