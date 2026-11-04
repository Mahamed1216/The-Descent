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
## 0. whatever was issued for the run goes back, whatever happened
## 1. the safe box comes home, whatever happened
## 2. a relic with charges left protects the rest, and spends exactly one
## 3. otherwise a loss forfeits everything carried and worn
## 4. insurance returns forfeited items nobody else looted
## 5. extraction returns everything
## [/codeblock]


## What should happen to a finished run.
class Result:
	extends RefCounted

	## Whether the delver died (or abandoned the run, which counts as dying), however much a relic
	## or insurance brought home: the character dies with them. Decision 0069.
	var died: bool = false

	## Everything that reaches the stash, in one list.
	var to_stash: Array[ItemInstance] = []

	## Everything gone for good.
	var lost: Array[ItemInstance] = []

	## The subset of [member to_stash] that only came back because it was
	## insured. Reported so the interface can say so.
	var returned_by_insurance: Array[ItemInstance] = []

	## Policies that were used up, whether or not they paid out.
	var policies_used: Array[InsurancePolicy] = []

	## Relic charges spent protecting the run.
	var charges_spent: int = 0

	## What was issued for this run and is handed back rather than banked or lost:
	## the draught every run starts with, drunk or not.
	var handed_back: Array[ItemInstance] = []

	## Gold the run carried that reaches the stash, and gold gone with it. Gold is
	## carried like loot, not insured like it: it comes home through the gate or
	## under a relic, and a death takes it.
	var gold_to_stash: int = 0
	var gold_lost: int = 0

	## Reagents the run carried that reach the satchel at home, and those gone with it: carried
	## like gold, banked through the gate or under a relic, gone with a death. Decision 0039.
	var reagents_to_stash: Satchel = Satchel.new()
	var reagents_lost: Satchel = Satchel.new()

	## What the run learned and brought out alive; see [member CarriedLoadout.discoveries].
	var discoveries: Array[StringName] = []

	## Whether a relic stopped this run costing its gear.
	var protected_by_relic: bool = false

	## Bound items a death sent home broken rather than took; see [Binding]. Also on
	## [member to_stash]. Decision 0040.
	var returned_by_binding: Array[ItemInstance] = []

	func describe() -> String:
		return (
			"%d to stash, %d lost, %d insured"
			% [to_stash.size(), lost.size(), returned_by_insurance.size()]
		)


## Works out what a finished run is worth.
##
## [param policies] are the policies in force.
##
## Nothing here pays the token. A run pays out in loot: decision 0013 took the
## faucet out of play entirely, because a hard capped supply cannot fund one.
## Gold is not the token and is carried like loot; see decision 0019.
static func settle(
	carried: CarriedLoadout, outcome: int, policies: Array[InsurancePolicy] = []
) -> Result:
	var result: Result = Result.new()
	result.died = RunOutcome.is_loss(outcome)
	if carried == null:
		return result

	# 0. Issued supplies were lent for the run. Handed back, they cannot be banked
	# into a pile by never drinking them, and lost, they cost nobody anything.
	var banked: Array[ItemInstance] = _keep_back_issued(carried.banked_items(), result)
	var at_risk: Array[ItemInstance] = _keep_back_issued(carried.items_at_risk(), result)

	# 1. The safe box is the one promise that does not depend on anything.
	result.to_stash.append_array(banked)

	if not RunOutcome.is_loss(outcome):
		# 5. Extraction. Everything comes home.
		result.to_stash.append_array(at_risk)
		result.gold_to_stash = carried.gold
		result.reagents_to_stash = _copy(carried.satchel)
		result.discoveries = carried.discoveries.duplicate()
		return result

	# 2. A relic spends one charge to save the lot.
	var relic: ItemInstance = _find_protecting_relic(carried)
	if relic != null:
		relic.spend_charge()
		result.charges_spent = 1
		result.protected_by_relic = true
		result.to_stash.append_array(at_risk)
		result.gold_to_stash = carried.gold
		result.reagents_to_stash = _copy(carried.satchel)
		return result

	# 3. Gold and reagents are forfeit with everything else, and no policy covers them.
	result.gold_lost = carried.gold
	result.reagents_lost = _copy(carried.satchel)

	# 3 and 4. Everything at risk is forfeit, then insurance buys some of it back. A bound
	# item is never forfeit: it comes home, broken, and no policy is spent on it.
	for item in at_risk:
		if item.bound:
			result.to_stash.append(item)
			result.returned_by_binding.append(item)
			continue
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


## [param items] without the ones issued for the run, which are put on
## [param result]'s list of things handed back.
static func _keep_back_issued(items: Array[ItemInstance], result: Result) -> Array[ItemInstance]:
	var kept: Array[ItemInstance] = []
	for item in items:
		if item != null and item.issued:
			result.handed_back.append(item)
		else:
			kept.append(item)
	return kept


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
		if policy != null and policy.covers(item):
			return policy
	return null


## A copy of [param satchel], so settling never empties the run's own.
static func _copy(satchel: Satchel) -> Satchel:
	return Satchel.from_dictionary(null if satchel == null else satchel.to_dictionary())
