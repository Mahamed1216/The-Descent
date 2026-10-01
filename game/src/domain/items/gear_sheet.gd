class_name GearSheet
extends RefCounted
## What everything worn adds up to, as lines a screen can print: the weapon's blows, the
## guard, the armour, what it all costs, the light, and the set bonuses earned.
##
## Gear, and only gear. The pack is laid out like Diablo's, but there are no attributes to
## put points into: in this game a delver is what they are wearing. Every number is one
## the game plays by, read from the same composed [EquipmentSummary] and the same held
## instances the actor is driven from, so the sheet and the game cannot disagree.
##
## Pure, like [ItemDescription], and written in its lines and tones, so a screen colours
## an item and the whole of the gear the same way.

## How a light's reach is said, in the tiles the floor is built from.
const TILE: float = 32.0


## Everything worn in [param loadout], added up. [param own_guard] is how the wearer
## guards without a shield; [param carried] and [param capacity] are the weight in the
## pack and what it can hold, in kilograms; [param sets] names the sets pieces belong to.
static func describe(
	loadout: Loadout,
	own_guard: BlockProfile,
	carried: float,
	capacity: float,
	sets: Array[ArmourSet] = []
) -> Array[ItemDescription.Line]:
	var lines: Array[ItemDescription.Line] = []
	if loadout == null:
		return lines
	var summary: EquipmentSummary = loadout.summarise()
	_describe_weapon(loadout, lines)
	_describe_guard(loadout, own_guard, lines)
	_describe_armour(summary.stats, lines)
	_describe_costs(summary, carried, capacity, lines)
	_describe_light(loadout, lines)
	_describe_sets(summary, sets, lines)
	return lines


## The weapon in hand and what each of its swings lands for, after its own roll.
static func _describe_weapon(loadout: Loadout, lines: Array[ItemDescription.Line]) -> void:
	var held: ItemInstance = loadout.get_item(ItemSlot.Slot.WEAPON)
	var weapon: WeaponItem = null if held == null else held.definition as WeaponItem
	if weapon == null:
		lines.append(_line("No weapon: you cannot strike", ItemDescription.Tone.BAD))
		return
	var stats: ItemStats = held.get_stats()
	lines.append(_line(held.get_display_name(), ItemDescription.Tone.KIND))
	var swings: PackedStringArray = PackedStringArray()
	for pair: Array in [["Quick", weapon.light], ["heavy", weapon.heavy]]:
		var attack: AttackDefinition = pair[1]
		if attack == null:
			continue
		var damage: int = roundi(attack.damage * maxf(0.0, stats.damage_scale))
		swings.append("%s %d %s" % [pair[0], damage, DamageType.to_name(attack.kind)])
	if not swings.is_empty():
		lines.append(_line(", ".join(swings)))


## How the wearer guards: behind the shield in the off hand, or with their own guard.
static func _describe_guard(
	loadout: Loadout, own_guard: BlockProfile, lines: Array[ItemDescription.Line]
) -> void:
	var held: ItemInstance = loadout.get_item(ItemSlot.Slot.OFFHAND)
	var shield: ShieldItem = null if held == null else held.definition as ShieldItem
	var guard: BlockProfile = own_guard if shield == null else shield.guard
	if guard == null:
		lines.append(_line("You cannot guard", ItemDescription.Tone.BAD))
		return
	var behind: String = "your weapon" if shield == null else held.get_display_name()
	lines.append(_line("Guard: %s" % behind, ItemDescription.Tone.KIND))
	lines.append(_line("Stops %d%% of a blocked blow" % roundi(guard.damage_reduction * 100.0)))
	lines.append(
		_line("Covers %d degrees, parry %.2fs" % [roundi(guard.arc_degrees), guard.parry_window])
	)


## Armour, as the reduction points worn against each kind of blow, set rungs included:
## points rather than percentages, as [ItemDescription] explains, because points add up
## the way the game adds them.
##
## Two kinds to a line, so the four fit in two.
static func _describe_armour(stats: ItemStats, lines: Array[ItemDescription.Line]) -> void:
	var kinds: Array[String] = ["slash", "pierce", "blunt", "stagger"]
	var amounts: Array[float] = [
		stats.reduction_slash,
		stats.reduction_pierce,
		stats.reduction_blunt,
		stats.reduction_stagger
	]
	var parts: PackedStringArray = PackedStringArray()
	for index in kinds.size():
		var points: int = roundi(amounts[index] * 100.0)
		if points > 0:
			parts.append("%s %d" % [kinds[index], points])
	if parts.is_empty():
		lines.append(_line("No armour worn", ItemDescription.Tone.BAD))
		return
	for first in range(0, parts.size(), 2):
		var pair: String = ", ".join(parts.slice(first, first + 2))
		lines.append(_line(("Armour: %s" % pair) if first == 0 else pair))


## What the gear costs to wear and how full the pack is.
static func _describe_costs(
	summary: EquipmentSummary, carried: float, capacity: float, lines: Array[ItemDescription.Line]
) -> void:
	_describe_change("Speed", summary.get_move_multiplier(), lines, true)
	_describe_change("Noise", summary.get_noise_multiplier(), lines)
	_describe_change("Stamina cost", summary.get_stamina_multiplier(), lines)
	var over: bool = capacity > 0.0 and carried > capacity
	lines.append(
		_line(
			"Carrying %.1f of %.1f kg" % [carried, capacity],
			ItemDescription.Tone.BAD if over else ItemDescription.Tone.STAT
		)
	)


## A multiplier as the change it makes, good one way and bad the other, and left out when
## it changes nothing. [param more_is_better] is true for speed.
static func _describe_change(
	label: String,
	multiplier: float,
	lines: Array[ItemDescription.Line],
	more_is_better: bool = false
) -> void:
	if is_equal_approx(multiplier, 1.0):
		return
	var helps: bool = (multiplier > 1.0) == more_is_better
	lines.append(
		_line(
			"%s %s" % [label, ItemDescription.percent_change(multiplier)],
			ItemDescription.Tone.GOOD if helps else ItemDescription.Tone.BAD
		)
	)


## The light carried, and what carrying it costs; or none.
static func _describe_light(loadout: Loadout, lines: Array[ItemDescription.Line]) -> void:
	var light: LightItem = loadout.get_light()
	if light == null:
		var held: ItemInstance = loadout.get_item(ItemSlot.Slot.OFFHAND)
		var why: String = "no light" if held == null else "no light in hand"
		lines.append(_line("You carry %s" % why, ItemDescription.Tone.BAD))
		return
	lines.append(_line("Light reaches %d tiles" % roundi(light.light_radius / TILE)))
	if light.occupies_a_hand():
		lines.append(_line("It takes your off hand", ItemDescription.Tone.BAD))


## Every set with pieces worn: how many of how many, and each rung those pieces earn.
static func _describe_sets(
	summary: EquipmentSummary, sets: Array[ArmourSet], lines: Array[ItemDescription.Line]
) -> void:
	for armour_set in sets:
		if armour_set == null:
			continue
		var worn: int = int(summary.set_counts.get(armour_set.id, 0))
		if worn <= 0:
			continue
		lines.append(
			_line(
				"%s set, %d of %d" % [armour_set.display_name, worn, ItemSlot.ARMOUR.size()],
				ItemDescription.Tone.KIND
			)
		)
		for tier in armour_set.tiers_for(worn):
			lines.append(
				_line(
					"%d: %s" % [tier.pieces_required, tier.description], ItemDescription.Tone.GOOD
				)
			)


static func _line(
	text: String, tone: ItemDescription.Tone = ItemDescription.Tone.STAT
) -> ItemDescription.Line:
	return ItemDescription.Line.new(text, tone)
