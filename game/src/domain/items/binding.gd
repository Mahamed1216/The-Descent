class_name Binding
extends RefCounted
## Binding a piece of gear to its owner, for coin. Decision 0040.
##
## The design bible lets a death take everything carried "unless a specific protection,
## binding, or insurance rule applies". This is the binding. A bound item is never forfeit: a
## death sends it home, but broken, so getting it back into the fight costs a repair. It never
## leaves its owner either: it cannot be dropped for someone else to take, and the marketplace
## will refuse it. Permanent, because a binding that could be undone would be insurance with no
## premium.
##
## Paid in coin, through [EconomyProvider], like the other premium acts.

## Half of what the item is worth whole, and never less than this.
const VALUE_FRACTION: float = 0.5
const MINIMUM_COST: int = 25


## What a completed binding produced, or why it did not happen.
class Result:
	extends RefCounted

	var bound: ItemInstance = null
	var spent: int = 0
	var reason: int = EconomyResult.Reason.OK

	func is_ok() -> bool:
		return bound != null


## Whether [param item] can be bound: gear that is worn or held, not an organ, not issued for a
## run, not a character's first kit (which crumbles with it), and not bound already.
static func can_bind(item: ItemInstance) -> bool:
	if item == null or item.definition == null or item.bound or item.issued or item.is_kit():
		return false
	return item.definition.is_wearable() and not item.definition is OrganItem


## What binding [param item] costs, in coin: half of what it is worth whole.
static func cost_of(item: ItemInstance) -> int:
	if not can_bind(item):
		return 0
	var wear: float = Condition.performance_multiplier(item.condition)
	var whole: float = float(ItemValue.market_value(item)) / maxf(wear, 0.01)
	return maxi(MINIMUM_COST, roundi(whole * VALUE_FRACTION))


## Binds [param item], paying through [param economy].
static func bind(item: ItemInstance, economy: EconomyProvider, key: String) -> Result:
	var result: Result = Result.new()
	if economy == null:
		result.reason = EconomyResult.Reason.NO_PROVIDER
		return result
	if not can_bind(item):
		result.reason = EconomyResult.Reason.INVALID_AMOUNT
		return result
	var price: int = cost_of(item)
	var payment: EconomyResult = await economy.spend(price, &"bind", key).settled()
	if not payment.is_ok():
		result.reason = payment.reason
		return result
	item.bound = true
	result.bound = item
	result.spent = price
	return result
