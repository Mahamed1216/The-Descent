class_name ItemDescription
extends RefCounted
## What an item is, where it goes and what it does, as lines a screen can print.
##
## Every number here was already worked out by [method ItemInstance.get_stats]
## and nothing was showing it: a player deciding between two swords could see two
## names and two colours, and had to equip each and swing it to learn which hit
## harder. This reads the same composed numbers the game plays by, so what the
## screen says and what the item does cannot disagree.
##
## Pure, so the words can be tested without building a screen, and so the pack, the
## stash and the organ bench all describe an item the same way.

## How a line should be shown. The screen picks the colours.
enum Tone {
	## The item's name, in its rarity's colour.
	NAME,
	## Its rarity and kind, and the part of the body it is for.
	KIND,
	## A number the item gives.
	STAT,
	## Something in the wearer's favour.
	GOOD,
	## Something it costs the wearer.
	BAD,
	## What the item says about itself.
	FLAVOUR,
}

## Pixels to a tile, for saying how far a light reaches in the units the floor is
## built in.
const TILE: float = 32.0


## One line of a description.
class Line:
	extends RefCounted

	var text: String
	var tone: Tone

	func _init(line_text: String = "", line_tone: Tone = Tone.STAT) -> void:
		text = line_text
		tone = line_tone


## Every line describing [param item], in the order they should be read. The set a
## piece belongs to is named from [param sets] when it is one of them.
static func describe(item: ItemInstance, sets: Array[ArmourSet] = []) -> Array[Line]:
	var lines: Array[Line] = []
	if item == null or item.definition == null:
		return lines

	var base: ItemDefinition = item.definition
	var stats: ItemStats = item.get_stats()
	lines.append(Line.new(item.get_display_name(), Tone.NAME))
	lines.append(Line.new("%s %s" % [ItemRarity.to_name(item.rarity), kind_of(base)], Tone.KIND))
	lines.append(Line.new(where_it_goes(base), Tone.KIND))

	_describe_weapon(base as WeaponItem, stats, lines)
	_describe_armour(base as ArmourItem, stats, lines)
	_describe_light(base as LightItem, lines)
	_describe_relic(base as RelicItem, item, lines)
	_describe_organ(base as OrganItem, lines)

	for affix in item.affixes:
		if affix != null:
			lines.append(Line.new(affix.display_name, Tone.GOOD))

	lines.append(Line.new("Weight %.1f kg" % stats.weight, Tone.STAT))
	if item.is_broken():
		lines.append(Line.new("Broken", Tone.BAD))
	else:
		lines.append(
			Line.new(
				"Condition %d%%" % roundi(item.condition * 100.0),
				Tone.BAD if item.condition < 0.5 else Tone.STAT
			)
		)

	var set_name: String = _set_name(base.set_id, sets)
	if set_name != "":
		lines.append(Line.new("Part of the %s set" % set_name, Tone.FLAVOUR))
	if base.description != "":
		lines.append(Line.new(base.description, Tone.FLAVOUR))
	return lines


## What sort of thing [param base] is, in a word or two: the weapon's family, the
## armour's place, or what an unusual item is for.
static func kind_of(base: ItemDefinition) -> String:
	if base is OrganItem:
		return "organ"
	if base is RelicItem:
		return "relic"
	if base is LightItem:
		return "light"
	if base is WeaponItem:
		return String(base.family) if base.family != &"" else "weapon"
	if base.slot == ItemSlot.Slot.ACCESSORY:
		return "accessory"
	if ItemSlot.is_armour(base.slot):
		return "%s armour" % ItemSlot.to_name(base.slot)
	return "item"


## Which part of the body [param base] is for, as a player would say it.
static func where_it_goes(base: ItemDefinition) -> String:
	if base is OrganItem:
		return "Installed by surgery"
	match base.slot:
		ItemSlot.Slot.WEAPON:
			return "Held in the main hand"
		ItemSlot.Slot.OFFHAND:
			return "Held in the off hand"
		ItemSlot.Slot.ACCESSORY:
			return "Worn as an accessory"
		ItemSlot.Slot.LIGHT:
			return "Hung from the belt"
	return "Worn on the %s" % ItemSlot.to_name(base.slot)


## A multiplier as the change it makes, signed and in whole percent: 1.2 is
## "+20%", 0.85 is "-15%".
static func percent_change(multiplier: float) -> String:
	var change: int = roundi((multiplier - 1.0) * 100.0)
	return "%+d%%" % change


static func _describe_weapon(weapon: WeaponItem, stats: ItemStats, lines: Array[Line]) -> void:
	if weapon == null:
		return
	if weapon.light != null:
		lines.append(Line.new(_swing("Quick", weapon.light, stats), Tone.STAT))
	if weapon.heavy != null:
		lines.append(Line.new(_swing("Heavy", weapon.heavy, stats), Tone.STAT))
	if not is_equal_approx(stats.guard_break_scale, 1.0):
		lines.append(
			Line.new(
				"Guard break %s" % percent_change(stats.guard_break_scale),
				Tone.GOOD if stats.guard_break_scale > 1.0 else Tone.BAD
			)
		)


## One swing: how hard it lands after the item's own roll, and what kind of blow.
static func _swing(label: String, attack: AttackDefinition, stats: ItemStats) -> String:
	var damage: int = roundi(attack.damage * maxf(0.0, stats.damage_scale))
	return "%s %d %s" % [label, damage, DamageType.to_name(attack.kind)]


## Armour, as the reduction points it adds per kind of blow, then what it costs.
##
## Points rather than percentages, on purpose. Pieces add their points and the
## total is converted once, so a percentage printed per piece would promise two 33%
## pieces made 66% when they make 50%. The points add up the way the game adds them.
static func _describe_armour(armour: ArmourItem, stats: ItemStats, lines: Array[Line]) -> void:
	if armour == null:
		return
	var kinds: Array[String] = ["Slash", "Pierce", "Blunt", "Stagger"]
	var amounts: Array[float] = [
		stats.reduction_slash,
		stats.reduction_pierce,
		stats.reduction_blunt,
		stats.reduction_stagger
	]
	for index in kinds.size():
		var points: int = roundi(amounts[index] * 100.0)
		if points > 0:
			lines.append(Line.new("%s armour %d" % [kinds[index], points], Tone.STAT))

	_describe_cost("Noise", stats.noise_multiplier, lines)
	_describe_cost("Speed", stats.move_multiplier, lines, true)
	_describe_cost("Stamina cost", stats.stamina_multiplier, lines)
	if stats.carry_capacity_bonus > 0.0:
		lines.append(Line.new("Carry +%.1f kg" % stats.carry_capacity_bonus, Tone.GOOD))


## A multiplier that is good in one direction and bad in the other. Left out when
## it changes nothing. [param more_is_better] is true for speed, where a rise helps.
static func _describe_cost(
	label: String, multiplier: float, lines: Array[Line], more_is_better: bool = false
) -> void:
	if is_equal_approx(multiplier, 1.0):
		return
	var helps: bool = (multiplier > 1.0) == more_is_better
	lines.append(
		Line.new("%s %s" % [label, percent_change(multiplier)], Tone.GOOD if helps else Tone.BAD)
	)


static func _describe_light(light: LightItem, lines: Array[Line]) -> void:
	if light == null:
		return
	lines.append(Line.new("Lights %d tiles around you" % roundi(light.light_radius / TILE)))
	if light.occupies_a_hand():
		lines.append(Line.new("Takes a hand to carry", Tone.BAD))
	else:
		lines.append(Line.new("Leaves both hands free", Tone.GOOD))
	if light.can_be_placed:
		lines.append(Line.new("Can be set down and left burning", Tone.GOOD))


static func _describe_relic(relic: RelicItem, item: ItemInstance, lines: Array[Line]) -> void:
	if relic == null:
		return
	lines.append(Line.new("Charges %d of %d" % [maxi(0, item.charges_remaining), relic.charges]))
	if relic.protects_gear_on_death:
		lines.append(Line.new("Keeps your gear if you die", Tone.GOOD))


static func _describe_organ(organ: OrganItem, lines: Array[Line]) -> void:
	if organ == null:
		return
	if organ.dark_vision_radius > 0.0:
		lines.append(
			Line.new(
				"Sees %d tiles in total darkness" % roundi(organ.dark_vision_radius / TILE),
				Tone.GOOD
			)
		)
	if not is_equal_approx(organ.view_distance_multiplier, 1.0):
		lines.append(
			Line.new(
				"Sight %s" % percent_change(organ.view_distance_multiplier),
				Tone.GOOD if organ.view_distance_multiplier > 1.0 else Tone.BAD
			)
		)
	if organ.light_sensitivity_threshold > 0.0:
		lines.append(Line.new("Blinded by bright light", Tone.BAD))


static func _set_name(set_id: StringName, sets: Array[ArmourSet]) -> String:
	if set_id == &"":
		return ""
	for candidate in sets:
		if candidate != null and candidate.id == set_id:
			return candidate.display_name
	return ""
