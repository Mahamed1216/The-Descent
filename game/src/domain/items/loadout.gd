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


## What is in [param slot], or [code]null[/code].
func get_item(slot: int) -> ItemInstance:
	return _slots.get(slot)


## Puts [param item] in [param slot] and returns whatever it displaced.
##
## Refuses an item whose own definition says it belongs somewhere else, so a
## helmet can never end up in a weapon hand.
func equip(slot: int, item: ItemInstance) -> ItemInstance:
	if item != null and item.get_slot() != slot:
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


func clear() -> void:
	_slots.clear()
	mark_dirty()


func _compose() -> EquipmentSummary:
	var summary: EquipmentSummary = EquipmentSummary.new()

	for item in get_equipped():
		summary.stats.absorb(item.get_stats())
		summary.equipped_weight += item.get_weight()

	summary.set_counts = _count_sets()
	for tier in _earned_tiers(summary.set_counts):
		summary.stats.absorb(tier.to_stats())
		summary.active_tiers.append(tier)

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
