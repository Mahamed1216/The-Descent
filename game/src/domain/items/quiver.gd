class_name Quiver
extends RefCounted
## The arrows in a bag: how many there are, one spent a shot, and fallen ones gathered back.
## Decision 0070.
##
## Arrows are carried in bundles ([AmmoItem]): one item in one cell, holding as many arrows as its
## [member ItemInstance.charges_remaining] says, up to its stack. The same rules run offline, on a
## delver's [Equipment], and on the instance server, on a [DelverPack]: both are a bag
## ([InventoryGrid]) of items.
##
## - **Spending** takes from the bundle holding fewest, so a bag empties bundles rather than
##   leaving many part full. A bundle spent to nothing is gone.
## - **Gathering** a bundle picked up puts all of it into one carried bundle of the same arrows
##   with room for every one, if there is such a bundle; otherwise it takes a cell of its own.
##   Never split: a bundle is never left half in one place and half in another.
## - **Falling**: each arrow loosed may be left lying where it stopped, by its share; see
##   [method falls_whole].


## Whether [param item] is a bundle of arrows.
static func is_ammo(item: ItemInstance) -> bool:
	return item != null and item.definition is AmmoItem


## How many arrows [param item] holds: nought for anything that is not a bundle.
static func count_of(item: ItemInstance) -> int:
	return maxi(0, item.charges_remaining) if is_ammo(item) else 0


## Every bundle of [param kind] in [param bag], in the order they lie.
static func bundles_in(bag: InventoryGrid, kind: StringName) -> Array[ItemInstance]:
	var found: Array[ItemInstance] = []
	if bag == null:
		return found
	for placement in bag.get_placements():
		var ammo: AmmoItem = (
			null if placement.item == null else placement.item.definition as AmmoItem
		)
		if ammo != null and ammo.ammo == kind:
			found.append(placement.item)
	return found


## How many arrows of [param kind] are in [param bag].
static func arrows_in(bag: InventoryGrid, kind: StringName) -> int:
	var total: int = 0
	for bundle in bundles_in(bag, kind):
		total += count_of(bundle)
	return total


## How many arrows [param bag] holds for [param weapon] to loose, or below nought when it is no
## bow: what the hud shows beside the belt.
static func shown_for(weapon: WeaponItem, bag: InventoryGrid) -> int:
	if weapon == null or not weapon.spends_ammo():
		return -1
	return arrows_in(bag, weapon.ammo)


## Spends one arrow of [param kind] from [param bag]: from the bundle holding fewest, taken out of
## the bag if that was its last. The bundle it came from, or null when there was none to spend.
static func spend(bag: InventoryGrid, kind: StringName) -> ItemInstance:
	var chosen: ItemInstance = null
	for bundle in bundles_in(bag, kind):
		if count_of(bundle) > 0 and (chosen == null or count_of(bundle) < count_of(chosen)):
			chosen = bundle
	if chosen == null:
		return null
	chosen.charges_remaining -= 1
	if chosen.charges_remaining <= 0:
		_take_out(bag, chosen)
	return chosen


## The carried bundle [param gathered] would go into whole: one of the same arrows with room for
## every one of it. Null when there is none, and it would take a cell of its own.
static func room_for(bag: InventoryGrid, gathered: ItemInstance) -> ItemInstance:
	if not is_ammo(gathered) or bag == null:
		return null
	var ammo: AmmoItem = gathered.definition as AmmoItem
	for placement in bag.get_placements():
		var held: ItemInstance = placement.item
		if held == null or held == gathered or held.definition != gathered.definition:
			continue
		# A character's kit keeps to itself: found arrows never become unsellable kit, and kit
		# arrows never spread into a bundle that outlives the character.
		if held.kit_of != gathered.kit_of:
			continue
		if count_of(held) + count_of(gathered) <= ammo.stack:
			return held
	return null


## Puts [param gathered] into [param into], whole: [param into] holds both afterwards, and
## [param gathered] holds none and is gone. Whether it did.
static func merge(into: ItemInstance, gathered: ItemInstance) -> bool:
	if not is_ammo(into) or not is_ammo(gathered) or into == gathered:
		return false
	if into.definition != gathered.definition or into.kit_of != gathered.kit_of:
		return false
	var ammo: AmmoItem = into.definition as AmmoItem
	if count_of(into) + count_of(gathered) > ammo.stack:
		return false
	into.charges_remaining = count_of(into) + count_of(gathered)
	gathered.charges_remaining = 0
	return true


## A bundle of [param count] arrows of [param definition], lying where they fell: whole, common,
## nobody's kit.
static func fallen(definition: AmmoItem, count: int) -> ItemInstance:
	var bundle: ItemInstance = ItemInstance.new(definition)
	bundle.rarity = ItemRarity.Tier.COMMON
	bundle.set_condition(1.0)
	bundle.charges_remaining = clampi(count, 1, definition.stack)
	return bundle


## Whether an arrow of [param definition] that has stopped is left lying whole, to be picked up,
## rather than broken or lost: by its share, from [param rng], so a seed decides it the same way
## every time.
static func falls_whole(rng: DeterministicRng, definition: AmmoItem) -> bool:
	if rng == null or definition == null:
		return false
	return rng.chance(definition.recover_share)


static func _take_out(bag: InventoryGrid, item: ItemInstance) -> void:
	for placement in bag.get_placements():
		if placement.item == item:
			bag.take(bag.index_at(placement.origin))
			return
