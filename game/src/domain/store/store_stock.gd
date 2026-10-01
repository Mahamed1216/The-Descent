class_name StoreStock
extends Resource
## What the quartermaster keeps on the shelf.
##
## Data rather than code, so what is for sale and at what price is a change to a
## resource, and a new supply is added by authoring it and listing it here.

@export var offers: Array[StoreOffer] = []


## The shelf price of [param definition], or zero when it is not sold here.
func price_of(definition: ItemDefinition) -> int:
	for offer in offers:
		if offer != null and offer.definition == definition:
			return offer.price
	return 0


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if offers.is_empty():
		problems.append("the quartermaster has nothing to sell")
	for offer in offers:
		if offer == null or offer.definition == null:
			problems.append("an offer sells nothing")
		elif offer.price <= 0:
			problems.append("%s is given away" % offer.definition.id)
	return problems
