class_name ClassKit
extends RefCounted
## The kit a new character is given, once. Decision 0069.
##
## Each piece is made worn, as a first kit should be, and marked with the character it was given
## to ([member ItemInstance.kit_of]). A kit piece can be worn, packed, carried and repaired like
## anything else, and nothing more: it cannot be sold, listed, insured, bound, re-rolled, dyed or
## have its light raised. When its character dies, whatever of the kit is still in the stash
## crumbles. So a kit is given once (a better sword found on the second run simply replaces it),
## a new character is never sent down with nothing, and no kit can be farmed by making and losing
## characters.

## How worn a kit piece is made: used, not broken.
const CONDITION: float = 0.8
## Where in its base's ranges a kit piece sits: below the middle.
const QUALITY: float = 0.35


## The kit of [param definition], made for [param character].
static func make(definition: ClassDefinition, character: Character) -> Array[ItemInstance]:
	var kit: Array[ItemInstance] = []
	if definition == null or character == null:
		return kit
	for base in definition.kit:
		if base == null:
			continue
		var item: ItemInstance = ItemInstance.new(base)
		item.rarity = ItemRarity.Tier.WORN
		item.quality = QUALITY
		item.set_condition(CONDITION)
		item.kit_of = character.character_id
		kit.append(item)
	kit.append_array(_arrows(definition, character))
	return kit


## The kit's arrows, as few bundles as hold them, each whole but the last. Common and whole like
## any arrow, and marked with the character like the rest of the kit.
static func _arrows(definition: ClassDefinition, character: Character) -> Array[ItemInstance]:
	var bundles: Array[ItemInstance] = []
	if definition.ammo == null:
		return bundles
	var left: int = definition.ammo_count
	while left > 0:
		var bundle: ItemInstance = Quiver.fallen(definition.ammo, mini(left, definition.ammo.stack))
		bundle.kit_of = character.character_id
		left -= Quiver.count_of(bundle)
		bundles.append(bundle)
	return bundles


## Puts all of [param kit] in [param stash], or none of it. Returns whether it all fitted: a kit
## half given would leave a character without the sword its class is chosen for.
static func place_all(kit: Array[ItemInstance], stash: InventoryGrid) -> bool:
	var placed: Array[int] = []
	for item in kit:
		var index: int = stash.place_auto(item)
		if index == InventoryGrid.NONE:
			for taken in placed:
				stash.take(taken)
			return false
		placed.append(index)
	return true


## Puts on whatever of a first kit is packed in [param carried]'s bag, each piece in its slot while
## the slot is free, as a run begins: a new character walks in armed and dressed rather than with
## their gear on their back. Decision 0076. What was put on.
##
## Lights go first, so where a kit's torch and its shield want the same hand the torch has it:
## behind the shield a delver alone sees nothing. The shield waits in the bag. Nothing else packed
## is touched, nor the safe box, whose contents were put there to be kept.
static func put_on(carried: CarriedLoadout) -> Array[ItemInstance]:
	var worn: Array[ItemInstance] = []
	if carried == null:
		return worn
	var lights: Array[ItemInstance] = []
	var others: Array[ItemInstance] = []
	for placement in carried.bag.get_placements():
		var item: ItemInstance = placement.item
		if item == null or not item.is_kit() or not Loadout.is_wearable(item):
			continue
		if item.definition is LightItem:
			lights.append(item)
		else:
			others.append(item)
	for item in lights + others:
		var slot: int = item.get_slot()
		if carried.worn.get_item(slot) != null:
			continue
		_take_out(carried.bag, item)
		carried.worn.equip(slot, item)
		worn.append(item)
	return worn


static func _take_out(bag: InventoryGrid, item: ItemInstance) -> void:
	for placement in bag.get_placements():
		if placement.item == item:
			bag.take(bag.index_at(placement.origin))
			return


## Takes every piece of the kit given to [param character_id] out of [param stash]. Returns how
## many crumbled.
static func crumble(character_id: String, stash: InventoryGrid) -> int:
	if character_id.is_empty() or stash == null:
		return 0
	var doomed: Array[int] = []
	for placement in stash.get_placements():
		if placement.item != null and placement.item.kit_of == character_id:
			doomed.append(stash.index_at(placement.origin))
	for index in doomed:
		stash.take(index)
	return doomed.size()
