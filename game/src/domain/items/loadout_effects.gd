class_name LoadoutEffects
extends RefCounted
## What a delver's gear does to them, worked out once from what they wear and carry.
##
## The one place a [Loadout] turns into consequences: the weapon swung and how good a one, the
## shield or the light in the off hand, how weight and armour slow them and what acting costs,
## how loud they are and what they resist. [Equipment] pushes these onto the offline delver; an
## instance pushes the same onto a delver online, on the instance server and on its player's
## machine alike, so a delver moves and fights by the same numbers wherever it is worked out
## (decision 0055).

var weapon: WeaponItem = null
## What the held weapon's own roll does to a blow, and to a guard.
var weapon_damage_scale: float = 1.0
var weapon_guard_break_scale: float = 1.0
## The shield in the off hand, or null when that hand holds a light or nothing.
var shield: ShieldItem = null
## The light carried, or null when nothing burns.
var light: LightItem = null
## Carried weight over what can be carried: nought empty, one full, above one overloaded.
var load_ratio: float = 0.0
## What armour does to speed, to the price of acting, and to noise.
var move_multiplier: float = 1.0
var stamina_multiplier: float = 1.0
var noise_multiplier: float = 1.0
## What the armour resists, to compose with the body's own.
var resistances: Resistances = null
## How much can be carried before it slows.
var carry_capacity: float = 0.0
## The dye of each held thing, by &"weapon", &"shield" and &"light".
var dyes: Dictionary = {}
## The abilities of everything worn.
var abilities: Array = []


## What [param loadout] does to whoever wears it, carrying [param carried_weight] in the bag.
static func of(loadout: Loadout, carried_weight: float) -> LoadoutEffects:
	var effects: LoadoutEffects = LoadoutEffects.new()
	var summary: EquipmentSummary = loadout.summarise()
	effects.carry_capacity = summary.carry_capacity
	effects.load_ratio = carried_weight / maxf(0.01, summary.carry_capacity)
	effects.weapon = loadout.get_weapon()
	effects.noise_multiplier = summary.get_noise_multiplier()
	effects.move_multiplier = summary.get_move_multiplier()
	effects.stamina_multiplier = summary.get_stamina_multiplier()
	effects.resistances = summary.to_resistances()
	effects.abilities = summary.abilities
	# Read from the held instance rather than the composed summary: the summary multiplies every
	# equipped item's damage scale together, and a breastplate has no business changing how hard
	# a sword hits.
	var held: ItemInstance = loadout.get_item(ItemSlot.Slot.WEAPON)
	var stats: ItemStats = null if held == null else held.get_stats()
	effects.weapon_damage_scale = 1.0 if stats == null else stats.damage_scale
	effects.weapon_guard_break_scale = 1.0 if stats == null else stats.guard_break_scale
	var off_hand: ItemInstance = loadout.get_item(ItemSlot.Slot.OFFHAND)
	effects.shield = null if off_hand == null else off_hand.definition as ShieldItem
	effects.light = loadout.get_light()
	effects.dyes = {
		&"weapon": DyeBook.tint_of(held),
		&"shield": DyeBook.tint_of(off_hand) if effects.shield != null else Color.WHITE,
		&"light": DyeBook.tint_of(held_light(loadout)),
	}
	return effects


## The light being carried, as the item it is: the body's before the hand's, as the loadout
## chooses it.
static func held_light(loadout: Loadout) -> ItemInstance:
	for slot in [ItemSlot.Slot.LIGHT, ItemSlot.Slot.OFFHAND]:
		var held: ItemInstance = loadout.get_item(slot)
		if held != null and held.definition is LightItem:
			return held
	return null
