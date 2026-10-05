class_name Repair
extends RefCounted
## Paying to undo wear.
##
## The currency sink Phase 8 asks for, and the one [Condition] was written
## expecting: "condition is applied last in the resolution pipeline and only to
## performance", so a worn item is a weaker item with a price on getting it back.
##
## Priced off what the repair is worth rather than off a flat fee. Restoring a
## battered Legendary recovers far more than restoring a battered dagger, so it
## costs far more; a flat fee would make repairing cheap items pointless and
## repairing expensive ones free money.
##
## [b]Not a way to make an item better than it was.[/b] Condition is capped at
## one and quality is untouched, so repeated repairs converge on the item the
## player already owns rather than climbing.
##
## Everything it spends goes through [EconomyProvider], so the day the
## authoritative server owns balances this needs no change beyond which provider
## it is handed. No token, no chain, no network.

## From this rarity up a repair is high-tier, paid in coin; below it a repair is basic, paid in
## gold at the quartermaster. The owner's split: gold for upkeep, the token for premium acts
## (decisions 0035 and 0040).
const HIGH_TIER_FROM: int = ItemRarity.Tier.EPIC

## Below this much wear, repairing is refused rather than sold.
##
## A player clicking repair on a nearly pristine sword is not making a decision,
## they are rounding a number, and charging them for it is the kind of sink that
## reads as a tax rather than as a choice.
const MINIMUM_WEAR: float = 0.1

## Smallest repair worth charging for, mirroring the insurance floor.
const MINIMUM_COST: int = 3

## What one point of recovered condition costs, as a fraction of what the item
## would be worth fully repaired.
##
## Under one, so repairing is always worth more than it costs in raw value. The
## sink is paid for in currency the player would otherwise hoard, not in making
## upkeep a losing trade.
const COST_FRACTION: float = 0.55


## What a completed repair produced, or why it did not happen.
class Result:
	extends RefCounted

	var repaired: ItemInstance = null
	var spent: int = 0
	var restored: float = 0.0
	var reason: int = EconomyResult.Reason.OK

	func is_ok() -> bool:
		return repaired != null

	func describe() -> String:
		if is_ok():
			return "repaired %s for %d" % [repaired.get_display_name(), spent]
		return EconomyResult.REASONS[reason] if reason < EconomyResult.REASONS.size() else "refused"


## Whether mending [param item] is a high-tier repair, paid in coin, rather than a basic one
## paid in gold.
static func is_high_tier(item: ItemInstance) -> bool:
	return item != null and item.rarity >= HIGH_TIER_FROM


## Whether [param item] is worn enough to be worth repairing.
static func can_repair(item: ItemInstance) -> bool:
	return item != null and item.definition != null and wear_of(item) >= MINIMUM_WEAR


## How much condition [param item] has lost, from 0 to 1.
static func wear_of(item: ItemInstance) -> float:
	if item == null:
		return 0.0
	return clampf(1.0 - item.condition, 0.0, 1.0)


## What repairing [param item] costs, or zero if it cannot be repaired.
##
## Measured against what the item will be worth once mended, so the price tracks
## the thing being bought rather than the wreck being traded in.
static func cost_of(item: ItemInstance) -> int:
	if not can_repair(item):
		return 0
	return maxi(MINIMUM_COST, roundi(_value_when_whole(item) * wear_of(item) * COST_FRACTION))


## Spends the currency and mends [param item] in place.
##
## In place, unlike [LightUpgrade], because a repaired sword is the same sword:
## its affixes, its quality and anything a player has grown attached to about it
## all survive, which is the difference between mending something and replacing
## it. Nothing is spent unless the repair happens.
## Awaits the payment, because from Phase 9d a spend may be a round trip to the
## server that decides it. The item is mended only once the charge has actually
## settled: mending first and paying after would leave a mended item behind
## whenever the answer was no.
static func repair(item: ItemInstance, economy: EconomyProvider, key: String) -> Result:
	var result: Result = Result.new()

	if economy == null:
		result.reason = EconomyResult.Reason.NO_PROVIDER
		return result
	if not can_repair(item):
		result.reason = EconomyResult.Reason.INVALID_AMOUNT
		return result
	# Coin buys only the high-tier repair; anything below it is mended for gold.
	if not is_high_tier(item):
		result.reason = EconomyResult.Reason.REFUSED
		return result

	var price: int = cost_of(item)
	var payment: EconomyResult = await economy.spend(price, &"repair", key).settled()
	if not payment.is_ok():
		result.reason = payment.reason
		return result

	result.restored = wear_of(item)
	item.set_condition(Condition.repaired(item.condition, result.restored))
	result.repaired = item
	result.spent = price
	return result


## Mends [param item] for gold from [param profile]: the basic repair, for anything below
## [constant HIGH_TIER_FROM], priced as a coin repair is but paid in gold. Decision 0040.
static func repair_for_gold(item: ItemInstance, profile: PlayerProfile) -> Result:
	var result: Result = Result.new()
	if profile == null:
		result.reason = EconomyResult.Reason.NO_PROVIDER
		return result
	if not can_repair(item):
		result.reason = EconomyResult.Reason.INVALID_AMOUNT
		return result
	if is_high_tier(item):
		result.reason = EconomyResult.Reason.REFUSED
		return result
	var price: int = cost_of(item)
	if not profile.try_spend_gold(price):
		result.reason = EconomyResult.Reason.INSUFFICIENT_FUNDS
		return result
	result.restored = wear_of(item)
	item.set_condition(Condition.repaired(item.condition, result.restored))
	result.repaired = item
	result.spent = price
	return result


## What [param item] would be worth at full condition.
##
## Read through [ItemValue] with the wear taken back out, rather than
## recomputed, so the price of a repair and the price of everything else come
## from one table. Two ways of valuing an item is an arbitrage.
static func _value_when_whole(item: ItemInstance) -> float:
	var wear: float = Condition.performance_multiplier(item.condition)
	if wear <= 0.0:
		return float(ItemValue.market_value(item))
	return float(ItemValue.market_value(item)) / wear
