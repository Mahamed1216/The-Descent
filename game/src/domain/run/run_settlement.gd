class_name RunSettlement
extends RefCounted
## What a finished run is worth, and what it cost.
##
## The only place that decides where a run's items go. Extraction, death and an
## abandoned run are the same question asked three ways — what leaves the floor
## — so they get one answer in one pure function that can be tested without a
## dungeon, a stash or a scene.
##
## Nothing here mutates a stash or a balance. It returns a [Result] describing
## what should happen, and [PlayerProfile] applies it. That separation is what
## makes "dead players do not retain unsecured carried loot" a unit test.
##
## The rules resolve in a fixed order so the outcome can never depend on which
## container happened to be read first:
##
## [codeblock]
## 1. the safe box comes home, whatever happened
## 2. a relic with charges left protects the rest, and spends exactly one
## 3. otherwise a loss forfeits everything carried and worn
## 4. insurance returns forfeited items nobody else looted
## 5. extraction returns everything and pays a reward
## [/codeblock]


## What should happen to a finished run.
class Result:
	extends RefCounted

	## Everything that reaches the stash, in one list.
	var to_stash: Array[ItemInstance] = []

	## Everything gone for good.
	var lost: Array[ItemInstance] = []

	## The subset of [member to_stash] that only came back because it was
	## insured. Reported so the interface can say so.
	var returned_by_insurance: Array[ItemInstance] = []

	## Policies that were used up, whether or not they paid out.
	var policies_used: Array[InsurancePolicy] = []

	## Currency earned. Only extraction pays.
	var currency_reward: int = 0

	## Relic charges spent protecting the run.
	var charges_spent: int = 0

	## Whether a relic stopped this run costing its gear.
	var protected_by_relic: bool = false

	func describe() -> String:
		return (
			"%d to stash, %d lost, %d insured, %d currency"
			% [to_stash.size(), lost.size(), returned_by_insurance.size(), currency_reward]
		)


## Works out what a finished run is worth.
##
## [param policies] are the policies in force. [param reward] is what extracting
## pays; a loss pays nothing regardless.
static func settle(
	carried: CarriedLoadout, outcome: int, policies: Array[InsurancePolicy] = [], reward: int = 0
) -> Result:
	var result: Result = Result.new()
	if carried == null:
		return result

	# 1. The safe box is the one promise that does not depend on anything.
	result.to_stash.append_array(carried.banked_items())

	var at_risk: Array[ItemInstance] = carried.items_at_risk()

	if not RunOutcome.is_loss(outcome):
		# 5. Extraction. Everything comes home and the run pays out.
		result.to_stash.append_array(at_risk)
		result.currency_reward = maxi(0, reward)
		return result

	# 2. A relic spends one charge to save the lot.
	var relic: ItemInstance = _find_protecting_relic(carried)
	if relic != null:
		relic.spend_charge()
		result.charges_spent = 1
		result.protected_by_relic = true
		result.to_stash.append_array(at_risk)
		return result

	# 3 and 4. Everything at risk is forfeit, then insurance buys some of it back.
	for item in at_risk:
		var policy: InsurancePolicy = _policy_for(policies, item)
		if policy == null:
			result.lost.append(item)
			continue

		result.policies_used.append(policy)
		if policy.pays_out():
			result.to_stash.append(item)
			result.returned_by_insurance.append(item)
		else:
			result.lost.append(item)

	return result


## The first carried relic that can still protect this run.
##
## Searched across everything carried, including the safe box: a relic banked for
## safekeeping is still on the body and still works. Order is the order
## [method CarriedLoadout.all_items] returns, which is stable.
static func _find_protecting_relic(carried: CarriedLoadout) -> ItemInstance:
	for item in carried.all_items():
		var relic: RelicItem = item.definition as RelicItem
		if relic != null and relic.protects_gear_on_death and item.has_charges():
			return item
	return null


static func _policy_for(policies: Array[InsurancePolicy], item: ItemInstance) -> InsurancePolicy:
	for policy in policies:
		if policy != null and policy.item == item:
			return policy
	return null
