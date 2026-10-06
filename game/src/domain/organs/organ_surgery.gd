class_name OrganSurgery
extends RefCounted
## Installing an organ, and taking it out again.
##
## A currency sink, which the token requirements list among the approved economy
## actions and the design bible calls a major one. Everything spent goes through
## [EconomyProvider], so the day a server owns balances this needs no change
## beyond which provider it is handed.
##
## One organ at a time. Installing over an existing one is refused rather than
## silently replacing it: the old organ would have to go somewhere, and a
## surgery that quietly discards an ultra-rare drop is not a mistake a player
## should be able to make by pressing a key twice.
##
## No failure chance yet. The bible calls surgery risky and the roadmap's
## acceptance criteria do not, so the gamble waits for the phase with a ledger to
## record it. What exists today is the expense.


## What an operation did, or why it did not happen.
class Result:
	extends RefCounted

	## The organ now installed, or null after a removal or a refusal.
	var installed: ItemInstance = null

	## The organ handed back, for a removal.
	var returned: ItemInstance = null

	var spent: int = 0
	var reason: int = EconomyResult.Reason.OK
	var refusal: String = ""

	func is_ok() -> bool:
		return refusal.is_empty() and reason == EconomyResult.Reason.OK


## Whether [param item] is something that can be installed at all.
static func is_organ(item: ItemInstance) -> bool:
	return item != null and item.definition is OrganItem


## Installs [param item], charging its surgery cost.
##
## [param current] is whatever is already installed, and its presence is a
## refusal rather than a replacement.
static func install(
	item: ItemInstance, current: ItemInstance, economy: EconomyProvider, key: String
) -> Result:
	var result: Result = Result.new()

	if not is_organ(item):
		result.refusal = "that is not an organ"
		return result
	if current != null:
		result.refusal = "something is already installed"
		return result
	if economy == null:
		result.reason = EconomyResult.Reason.NO_PROVIDER
		return result

	var organ: OrganItem = item.definition
	var payment: EconomyResult = await economy.spend(organ.surgery_cost, &"surgery", key).settled()
	if not payment.is_ok():
		result.reason = payment.reason
		result.refusal = _refusal_words(
			payment, "cannot afford %d for surgery" % organ.surgery_cost
		)
		return result

	result.installed = item
	result.spent = organ.surgery_cost
	return result


## Takes [param current] out, charging its removal cost.
##
## The organ comes back intact. Ruining it would make a change of mind cost an
## ultra-rare drop, which is more punishing than interesting; the price is the
## operation, not the organ.
static func remove(current: ItemInstance, economy: EconomyProvider, key: String) -> Result:
	var result: Result = Result.new()

	if current == null:
		result.refusal = "nothing is installed"
		return result
	if economy == null:
		result.reason = EconomyResult.Reason.NO_PROVIDER
		return result

	var organ: OrganItem = current.definition
	var cost: int = 0 if organ == null else organ.removal_cost

	# A free removal still has to go through the economy, so the ledger Phase 8
	# adds sees every operation rather than only the ones that cost something.
	if cost > 0:
		var payment: EconomyResult = await economy.spend(cost, &"organ_removal", key).settled()
		if not payment.is_ok():
			result.reason = payment.reason
			result.refusal = _refusal_words(payment, "cannot afford %d to remove it" % cost)
			return result

	result.returned = current
	result.spent = cost
	return result


## What to say about a refused payment: [param too_poor] when the player could not pay, and the
## refusal itself when it was something else, such as the server finding no room, rather than
## telling a player who has the coin that they cannot afford it.
static func _refusal_words(payment: EconomyResult, too_poor: String) -> String:
	if payment.reason == EconomyResult.Reason.INSUFFICIENT_FUNDS:
		return too_poor
	return "the surgeon refused: %s" % EconomyResult.REASONS[payment.reason]
