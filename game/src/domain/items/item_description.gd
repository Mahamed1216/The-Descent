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
	# Rarity only where it means something: on what is worn, and on a thing never worn
	# that says how hard it is to come by (a reagent, a recipe book). Saying a flask is
	# common is noise.
	var kind: String = kind_of(base)
	if base.is_wearable() or base.fixed_rarity >= 0:
		lines.append(Line.new("%s %s" % [ItemRarity.to_name(item.rarity), kind], Tone.KIND))
	else:
		lines.append(Line.new(kind.capitalize(), Tone.KIND))
	lines.append(Line.new(where_it_goes(base), Tone.KIND))
	if base.unique:
		lines.append(Line.new("One of a kind", Tone.GOOD))

	_describe_weapon(base as WeaponItem, stats, lines)
	_describe_armour(base as ArmourItem, stats, lines)
	_describe_shield(base as ShieldItem, lines)
	_describe_light(base as LightItem, lines)
	_describe_relic(base as RelicItem, item, lines)
	_describe_ammo(base as AmmoItem, item, lines)
	_describe_organ(base as OrganItem, lines)
	_describe_trophy(base as TrophyItem, lines)
	_describe_draught(base as DraughtItem, lines)
	_describe_supply(base, lines)
	CraftDescription.describe_into(item, lines)

	for affix in item.affixes:
		if affix != null:
			lines.append(Line.new(affix.display_name, Tone.GOOD))
	_describe_abilities(base, lines)

	lines.append(Line.new("Weight %.1f kg" % stats.weight, Tone.STAT))
	# Wear is a fact about things that are used. A skull and a flask do not wear.
	if base.is_wearable():
		if item.is_broken():
			lines.append(Line.new("Broken", Tone.BAD))
		else:
			lines.append(
				Line.new(
					"Condition %d%%" % roundi(item.condition * 100.0),
					Tone.BAD if item.condition < 0.5 else Tone.STAT
				)
			)
	if item.issued:
		lines.append(Line.new("Issued for this run, and handed back at its end", Tone.FLAVOUR))
	# A character's first kit, decision 0069.
	if item.is_kit():
		lines.append(
			Line.new("Your character's first kit: it crumbles when they die", Tone.FLAVOUR)
		)
		lines.append(Line.new("It can be used and mended, never sold or traded", Tone.BAD))
	# Binding and dyes, decision 0040.
	if item.bound:
		lines.append(Line.new("Bound to you: a death sends it home broken", Tone.GOOD))
		lines.append(Line.new("It can never be dropped or traded", Tone.BAD))
	if item.dye != &"":
		var book: DyeBook = DyeBook.load_default()
		var dye: DyeDefinition = null if book == null else book.find_dye(item.dye)
		if dye != null:
			lines.append(Line.new("Dyed %s" % dye.display_name, Tone.FLAVOUR))

	var set_name: String = _set_name(base.set_id, sets)
	if set_name != "":
		lines.append(Line.new("Part of the %s set" % set_name, Tone.FLAVOUR))
	if base.description != "":
		lines.append(Line.new(base.description, Tone.FLAVOUR))
	return lines


## What sort of thing [param base] is, in a word or two: the weapon's family, the
## armour's place, or what an unusual item is for.
static func kind_of(base: ItemDefinition) -> String:
	var crafted: String = CraftDescription.kind_of(base)
	if crafted != "":
		return crafted
	if base is OrganItem:
		return "organ"
	if base is RelicItem:
		return "relic"
	if base is ShieldItem:
		return "shield"
	if base is TrophyItem:
		return "trophy"
	if base is DraughtItem:
		return "draught"
	if base is SkeletonKeyItem:
		return "key"
	if base is RopeItem:
		return "rope"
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
	if base is DraughtItem:
		return "Carried in the pack, and drunk"
	var crafted: String = CraftDescription.where_it_goes(base)
	if crafted != "":
		return crafted
	if not base.is_wearable():
		return "Carried in the pack, never worn"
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
	if weapon.spends_ammo():
		lines.append(Line.new("Hold to draw, release to loose", Tone.STAT))
		lines.append(Line.new("Each shot spends an arrow from the pack", Tone.BAD))
	if not is_equal_approx(stats.guard_break_scale, 1.0):
		lines.append(
			Line.new(
				"Guard break %s" % percent_change(stats.guard_break_scale),
				Tone.GOOD if stats.guard_break_scale > 1.0 else Tone.BAD
			)
		)
	if weapon.gives_light > 0.0:
		lines.append(
			Line.new(
				"Gives light, %d tiles around you" % roundi(weapon.gives_light / TILE), Tone.GOOD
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
	var kinds: Array[String] = ["Slash", "Pierce", "Blunt", "Stagger", "Poison", "Fire"]
	var amounts: Array[float] = [
		stats.reduction_slash,
		stats.reduction_pierce,
		stats.reduction_blunt,
		stats.reduction_stagger,
		stats.reduction_poison,
		stats.reduction_fire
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


## A shield, as the guard it gives: how much of a blow it stops, how wide it is,
## and how long a parry has.
static func _describe_shield(shield: ShieldItem, lines: Array[Line]) -> void:
	if shield == null or shield.guard == null:
		return
	var guard: BlockProfile = shield.guard
	lines.append(Line.new("Stops %d%% of a blocked blow" % roundi(guard.damage_reduction * 100.0)))
	lines.append(Line.new("Guards %d degrees round you" % roundi(guard.arc_degrees)))
	lines.append(Line.new("Parry window %.2fs" % guard.parry_window))
	lines.append(Line.new("Takes the off hand, where a torch goes", Tone.BAD))


static func _describe_trophy(trophy: TrophyItem, lines: Array[Line]) -> void:
	if trophy == null:
		return
	lines.append(Line.new("Sells for %d gold" % trophy.value, Tone.GOOD))


static func _describe_draught(draught: DraughtItem, lines: Array[Line]) -> void:
	if draught == null:
		return
	lines.append(
		Line.new("Restores %d%% of your health" % roundi(draught.heal_ratio * 100.0), Tone.GOOD)
	)
	lines.append(Line.new("Gone once drunk", Tone.STAT))


## What a key or a rope is for, since neither has a number worth printing.
static func _describe_supply(base: ItemDefinition, lines: Array[Line]) -> void:
	if base is SkeletonKeyItem:
		lines.append(Line.new("Opens any one locked door, then breaks", Tone.GOOD))
	var rope: RopeItem = base as RopeItem
	if rope != null:
		lines.append(
			Line.new(
				"Climb out from anywhere in %d seconds" % roundi(rope.climb_seconds), Tone.GOOD
			)
		)
		lines.append(Line.new("A step or a blow brings you back down", Tone.BAD))
		lines.append(Line.new("Heard while you climb", Tone.BAD))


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


static func _describe_ammo(ammo: AmmoItem, item: ItemInstance, lines: Array[Line]) -> void:
	if ammo == null:
		return
	lines.append(Line.new("%d of %d arrows" % [maxi(0, item.charges_remaining), ammo.stack]))
	lines.append(
		Line.new(
			"About %d in 3 can be picked up where they fall" % roundi(ammo.recover_share * 3.0)
		)
	)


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
	if organ.web_hold <= 0.0:
		lines.append(Line.new("Webs cannot hold you", Tone.GOOD))
	elif not is_equal_approx(organ.web_hold, 1.0):
		lines.append(
			Line.new(
				"Webs hold you %s" % percent_change(organ.web_hold),
				Tone.GOOD if organ.web_hold < 1.0 else Tone.BAD
			)
		)
	if not is_equal_approx(organ.poison_taken, 1.0):
		lines.append(
			Line.new(
				"Poison taken %s" % percent_change(organ.poison_taken),
				Tone.GOOD if organ.poison_taken < 1.0 else Tone.BAD
			)
		)
	if organ.senses_creatures > 0.0:
		lines.append(
			Line.new(
				"Senses eyes through walls, %d tiles" % roundi(organ.senses_creatures / TILE),
				Tone.GOOD
			)
		)
	if not is_equal_approx(organ.damage_taken, 1.0):
		lines.append(
			Line.new(
				"Damage taken %s" % percent_change(organ.damage_taken),
				Tone.GOOD if organ.damage_taken < 1.0 else Tone.BAD
			)
		)
	if not is_equal_approx(organ.healing_taken, 1.0):
		lines.append(
			Line.new(
				"Draughts heal %s" % percent_change(organ.healing_taken),
				Tone.GOOD if organ.healing_taken > 1.0 else Tone.BAD
			)
		)


static func _set_name(set_id: StringName, sets: Array[ArmourSet]) -> String:
	if set_id == &"":
		return ""
	for candidate in sets:
		if candidate != null and candidate.id == set_id:
			return candidate.display_name
	return ""


## What it does beyond its numbers, then its natures and what each wakes worn beside others that
## share it; see [ItemAbility] and [Resonance].
static func _describe_abilities(base: ItemDefinition, lines: Array[Line]) -> void:
	for ability in base.abilities:
		if ability != null:
			lines.append(Line.new("%s. %s" % [ability.display_name, ability.describe()], Tone.GOOD))
	if base.tags.is_empty():
		return
	var names: PackedStringArray = PackedStringArray()
	for tag in base.tags:
		names.append(String(tag).capitalize())
	lines.append(Line.new("Nature: %s" % ", ".join(names), Tone.KIND))
	var book: ResonanceBook = ResonanceBook.load_default()
	if book == null:
		return
	for tag in base.tags:
		for resonance in book.for_tag(tag):
			lines.append(
				Line.new(
					(
						"%s, %d worn: %s"
						% [
							resonance.display_name,
							resonance.pieces_required,
							resonance.ability.describe()
						]
					),
					Tone.FLAVOUR
				)
			)
