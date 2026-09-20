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
## Policies are matched to one specific item, not to a definition, so insuring
## one sword does not quietly insure every sword you own.
##
## That was the intent from the start and it did not survive a save file. The
## match used to be on object reference while only the *definition* id was
## written to disk, so after any restart no policy matched anything: cover
## silently failed, `policy_for` returned null so the "already insured" guard
## fell open, and a player could buy the same policy over and over while never
## being able to claim on it. Matching on [member ItemInstance.item_id] is the
## same rule the reference was reaching for, written down in a form that
## survives being saved.

## The item this covers, while it is loaded. Null after a restart, which is why
## it is never what the match is made on.
var item: ItemInstance = null

## Identity of the covered item. This is the binding, and it survives a save.
var covered_item_id: String = ""

## Definition id, kept so the interface can name what is covered without having
## to find the item first.
var definition_id: StringName = &""

## What the player paid. Kept for the interface and for a later refund rule.
var premium: int = 0

## Set when a rival actually carried this item out of the dungeon. Always false
## until Phase 11 gives somebody the chance.
var looted_by_another: bool = false


func _init(covered: ItemInstance = null, paid: int = 0) -> void:
	item = covered
	premium = paid
	if covered != null:
		covered_item_id = covered.item_id
		if covered.definition != null:
			definition_id = covered.definition.id


## Whether this policy covers [param candidate].
##
## The only way a policy and an item should ever be matched. Comparing the
## objects works until the game is restarted and then fails silently, which is
## the worst way for cover to be lost.
func covers(candidate: ItemInstance) -> bool:
	if candidate == null or covered_item_id.is_empty():
		return false
	return candidate.item_id == covered_item_id


## Whether this policy would pay out on a death right now.
func pays_out() -> bool:
	return not looted_by_another


func to_dictionary() -> Dictionary:
	return {
		"covered_item_id": covered_item_id,
		"definition_id": String(definition_id),
		"premium": premium,
		"looted_by_another": looted_by_another,
	}


static func from_dictionary(data: Dictionary) -> InsurancePolicy:
	var policy: InsurancePolicy = InsurancePolicy.new()
	policy.covered_item_id = str(data.get("covered_item_id", ""))
	policy.definition_id = StringName(str(data.get("definition_id", "")))
	policy.premium = int(data.get("premium", 0))
	policy.looted_by_another = bool(data.get("looted_by_another", false))
	return policy
