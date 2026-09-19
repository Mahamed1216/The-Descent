class_name InsurancePolicy
extends RefCounted
## A promise to return one item if the run goes badly.
##
## The owner's rule: you pay a premium before a run, and if you die and nobody
## else takes the item out of the dungeon, the insurer sends it back.
##
## [member looted_by_another] is the whole reason this is a policy rather than a
## refund. In single player nothing can set it, so an insured item always comes
## home; once Phase 11 puts rival parties in the dungeon, a player who actually
## carries your sword out sets this flag and the insurer pays nothing. The
## single player behaviour is then a consequence of the rule rather than a
## placeholder standing in for one.
##
## Policies are matched to items by instance, not by definition id, so insuring
## one sword does not quietly insure every sword you own.

## The item this covers, while the run is live.
var item: ItemInstance = null

## Definition id of the covered item, which is what survives a save file.
var item_id: StringName = &""

## What the player paid. Kept for the interface and for a later refund rule.
var premium: int = 0

## Set when a rival actually carried this item out of the dungeon. Always false
## until Phase 11 gives somebody the chance.
var looted_by_another: bool = false


func _init(covered: ItemInstance = null, paid: int = 0) -> void:
	item = covered
	premium = paid
	if covered != null and covered.definition != null:
		item_id = covered.definition.id


## Whether this policy would pay out on a death right now.
func pays_out() -> bool:
	return not looted_by_another


func to_dictionary() -> Dictionary:
	return {
		"item_id": String(item_id),
		"premium": premium,
		"looted_by_another": looted_by_another,
	}


static func from_dictionary(data: Dictionary) -> InsurancePolicy:
	var policy: InsurancePolicy = InsurancePolicy.new()
	policy.item_id = StringName(str(data.get("item_id", "")))
	policy.premium = int(data.get("premium", 0))
	policy.looted_by_another = bool(data.get("looted_by_another", false))
	return policy
