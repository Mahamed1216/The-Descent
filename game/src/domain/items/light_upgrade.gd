class_name LightUpgrade
extends RefCounted
## Turning a torch into the lantern that frees your hand.
##
## The owner's second route to a lantern: "you can either find this loot or
## upgrade current torch by burning the currency". Finding one is a loot table
## entry and needs no code; this is the other half.
##
## A currency sink, which the token requirements list among the approved economy
## actions. Everything it spends goes through [EconomyProvider], so the day the
## authoritative server owns balances this needs no change beyond which provider
## it is handed.
##
## The torch is consumed. Upgrading is not buying a second light: the hand it
## frees is the hand the torch was in.


## What a completed upgrade produced, or why it did not happen.
class Result:
	extends RefCounted

	var upgraded: ItemInstance = null
	var spent: int = 0
	var reason: int = EconomyResult.Reason.OK

	func is_ok() -> bool:
		return upgraded != null

	func describe() -> String:
		if is_ok():
			return "upgraded to %s for %d" % [upgraded.get_display_name(), spent]
		return EconomyResult.REASONS[reason] if reason < EconomyResult.REASONS.size() else "refused"


## Whether [param item] is something that can be upgraded at all.
static func can_upgrade(item: ItemInstance) -> bool:
	# Not a character's first kit, which crumbles with it and would take the upgrade too.
	var light: LightItem = _light_of(item)
	return light != null and light.upgrades_to != &"" and not item.is_kit()


## What upgrading [param item] costs, or zero if it cannot be.
static func cost_of(item: ItemInstance) -> int:
	var light: LightItem = _light_of(item)
	return 0 if light == null else light.upgrade_cost


## Spends the currency and returns the item [param item] becomes.
##
## The old light is not returned and is not meant to be: the caller holds it and
## should let it go. Nothing is spent unless the upgrade actually happens, so a
## refusal for want of funds leaves the player with exactly what they had.
static func upgrade(
	item: ItemInstance, catalogue: ItemCatalogue, economy: EconomyProvider, key: String
) -> Result:
	var result: Result = Result.new()

	if not can_upgrade(item) or catalogue == null or economy == null:
		result.reason = EconomyResult.Reason.NO_PROVIDER
		return result

	var light: LightItem = _light_of(item)
	var into: ItemDefinition = catalogue.find_definition(light.upgrades_to)
	if into == null:
		# The torch names something the catalogue does not have. Refused rather
		# than charged for nothing.
		result.reason = EconomyResult.Reason.NO_PROVIDER
		return result

	# Awaited, because from Phase 9d the answer may come from a server. Nothing
	# is built until the charge has actually settled.
	var payment: EconomyResult = await (
		economy.spend(light.upgrade_cost, &"light_upgrade", key).settled()
	)
	if not payment.is_ok():
		result.reason = payment.reason
		return result

	# The new light inherits how well kept the old one was. A player who upgrades
	# a battered torch should not be handed a pristine lantern for the trouble.
	var made: ItemInstance = ItemInstance.new(into)
	made.set_condition(item.condition)
	made.quality = item.quality

	result.upgraded = made
	result.spent = light.upgrade_cost
	return result


static func _light_of(item: ItemInstance) -> LightItem:
	return null if item == null else item.definition as LightItem
