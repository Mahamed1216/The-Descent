class_name Loadout
extends RefCounted
## What an actor is wearing and holding.
##
## Owns the slots, counts set pieces, and composes everything into an
## [EquipmentSummary]. The composition is cached and recomputed only when
## something is equipped or removed, never on a tick.
##
## Set bonuses are counted here rather than on the pieces, because a piece has
## no idea what else is being worn. Two Knight, two Assassin and two Ranger
## pieces earn three separate two-piece rungs, which is what the design bible
## means by a hybrid having a legitimate purpose.

## Emitted whenever the equipment changes.
signal changed

## Capacity before any equipment adds to it, in kilograms.
var base_carry_capacity: float = 20.0

var _slots: Dictionary = {}
var _sets: Array[ArmourSet] = []
var _summary: EquipmentSummary = null


func _init(sets: Array[ArmourSet] = [], carry_capacity: float = 20.0) -> void:
	_sets = sets
	base_carry_capacity = carry_capacity


## Points this loadout at a set of armour sets and a base capacity.
##
## A loadout that travels between floors as data has no opinion about which sets
## exist; the actor wearing it does. This lets a carried loadout be adopted by an
## [Equipment] node and pick up that node's authored configuration, rather than
## every save file having to remember which armour sets the build shipped with.
func configure(sets: Array[ArmourSet], capacity: float) -> void:
	_sets = sets
	base_carry_capacity = capacity
	mark_dirty()


## What is in [param slot], or [code]null[/code].
func get_item(slot: int) -> ItemInstance:
	return _slots.get(slot)


## Puts [param item] in [param slot] and returns whatever it displaced.
##
## Refuses an item whose own definition says it belongs somewhere else, so a
## helmet can never end up in a weapon hand, and anything that is never worn at
## all, so a skull cannot be held as a sword.
func equip(slot: int, item: ItemInstance) -> ItemInstance:
	if item != null and (item.get_slot() != slot or not is_wearable(item)):
		return item

	var displaced: ItemInstance = _slots.get(slot)
	if item == null:
		_slots.erase(slot)
	else:
		_slots[slot] = item

	mark_dirty()
	return displaced


## Empties [param slot] and returns what was in it.
func unequip(slot: int) -> ItemInstance:
	return equip(slot, null)


## Whether [param item] can go on a body at all.
static func is_wearable(item: ItemInstance) -> bool:
	return item != null and item.definition != null and item.definition.is_wearable()


## Everything worn and held.
func get_equipped() -> Array[ItemInstance]:
	var items: Array[ItemInstance] = []
	for slot: int in _slots.keys():
		if _slots[slot] != null:
			items.append(_slots[slot])
	return items


## Only the six armour pieces, which are what count towards a set.
func get_armour_pieces() -> Array[ItemInstance]:
	var pieces: Array[ItemInstance] = []
	for slot: int in _slots.keys():
		if ItemSlot.is_armour(slot) and _slots[slot] != null:
			pieces.append(_slots[slot])
	return pieces


## How many pieces of [param set_id] are worn.
func pieces_of(set_id: StringName) -> int:
	var count: int = 0
	for piece in get_armour_pieces():
		if piece.definition != null and piece.definition.set_id == set_id:
			count += 1
	return count


## The composed totals. Computed once and cached until something changes.
func summarise() -> EquipmentSummary:
	if _summary == null:
		_summary = _compose()
	return _summary


## Throws away the cached totals.
func mark_dirty() -> void:
	_summary = null
	changed.emit()


## The weapon in the main hand, or [code]null[/code].
func get_weapon() -> WeaponItem:
	var held: ItemInstance = get_item(ItemSlot.Slot.WEAPON)
	return null if held == null else held.definition as WeaponItem


## The light being carried, or [code]null[/code] if the actor is in the dark.
##
## The body is checked before the hand, so a player who has both a lantern and a
## torch burns the lantern and keeps the hand free. That is the whole point of
## having bought it, and asking them to unequip the torch first would make the
## upgrade feel like a downgrade.
func get_light() -> LightItem:
	for slot in [ItemSlot.Slot.LIGHT, ItemSlot.Slot.OFFHAND]:
		var held: ItemInstance = get_item(slot)
		var light: LightItem = null if held == null else held.definition as LightItem
		if light != null:
			return light
	return null


## Whether the offhand is free for a shield or a second weapon.
##
## False while a torch is in it. This is the design bible's "a carried torch
## occupies a hand unless attached equipment permits otherwise", asked as a
## question the interface can put on screen.
func has_free_hand() -> bool:
	return get_item(ItemSlot.Slot.OFFHAND) == null


func clear() -> void:
	_slots.clear()
	mark_dirty()


## What is worn and held, as plain data.
##
## Slots are written as their integer [enum ItemSlot.Slot] values, which is why
## that enum may only ever be appended to. Reordering it would silently move
## every saved helmet onto somebody's feet.
func to_dictionary() -> Dictionary:
	var worn: Dictionary = {}
	for slot: int in _slots.keys():
		var item: ItemInstance = _slots[slot]
		if item != null:
			worn[str(slot)] = item.to_dictionary()
	return worn


## Refills this loadout from [method to_dictionary], replacing what it held.
##
## Each piece goes back through [method equip], so an item saved into a slot it
## is no longer allowed to occupy is refused now rather than worn forever.
func from_dictionary(data: Dictionary, catalogue: ItemCatalogue) -> void:
	_slots.clear()
	for key: Variant in data:
		var item: ItemInstance = ItemInstance.from_dictionary(data[key], catalogue)
		if item != null:
			equip(item.get_slot(), item)
	mark_dirty()


func _compose() -> EquipmentSummary:
	var summary: EquipmentSummary = EquipmentSummary.new()

	for item in get_equipped():
		summary.stats.absorb(item.get_stats())
		summary.equipped_weight += item.get_weight()
		if item.definition == null:
			continue
		for ability in item.definition.abilities:
			if ability != null:
				summary.abilities.append(ability)
		for tag in item.definition.tags:
			summary.tag_counts[tag] = int(summary.tag_counts.get(tag, 0)) + 1

	var book: ResonanceBook = ResonanceBook.load_default()
	if book != null:
		summary.resonances = book.woken(summary.tag_counts)
		for resonance in summary.resonances:
			summary.abilities.append(resonance.ability)

	summary.set_counts = _count_sets()
	for tier in _earned_tiers(summary.set_counts):
		summary.stats.absorb(tier.to_stats())
		summary.active_tiers.append(tier)
		# The strongest counts rather than a product: a hybrid wearing two sets'
		# darkness rungs sees as far as the better of them, not their product.
		summary.moving_darkness_sight = maxf(
			summary.moving_darkness_sight, tier.moving_darkness_sight
		)
		summary.still_darkness_sight = maxf(summary.still_darkness_sight, tier.still_darkness_sight)

	summary.carry_capacity = maxf(0.01, base_carry_capacity + summary.stats.carry_capacity_bonus)
	return summary


func _count_sets() -> Dictionary:
	var counts: Dictionary = {}
	for piece in get_armour_pieces():
		if piece.definition == null or piece.definition.set_id == &"":
			continue
		var id: StringName = piece.definition.set_id
		counts[id] = int(counts.get(id, 0)) + 1
	return counts


## Every rung earned across every set being worn.
func _earned_tiers(counts: Dictionary) -> Array[SetBonusTier]:
	var earned: Array[SetBonusTier] = []
	for armour_set in _sets:
		if armour_set == null:
			continue
		var worn: int = int(counts.get(armour_set.id, 0))
		if worn > 0:
			earned.append_array(armour_set.tiers_for(worn))
	return earned
