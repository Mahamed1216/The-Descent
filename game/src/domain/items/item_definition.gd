class_name ItemDefinition
extends Resource
## The authored base of an item, before anything is rolled.
##
## The design bible: "Each item combines a base item, equipment tier, rarity,
## stat rolls, affixes, condition, and possibly a special trait." This is the
## first of those. [ItemInstance] is what a base becomes once rolled.
##
## Weapons and armour extend this rather than filling one resource with fields
## that only half apply. A [LootTable] can still hold both, because both are
## [ItemDefinition].
##
## Quality is a single number per instance rather than a roll per stat. One
## value scaling everything is what makes "a high roll Rare can outperform a
## poor Legendary" hold across every stat at once instead of only sometimes.

## Stable identifier, recorded in save data. Must not change once it ships.
@export var id: StringName = &""

@export var display_name: String = ""

## Flavour, shown in the interface.
@export_multiline var description: String = ""

## Where it is worn or held.
@export var slot: ItemSlot.Slot = ItemSlot.Slot.WEAPON

## Weapon or armour family: sword, dagger, axe, hammer, plate, leather. Used by
## affix restrictions and by set bonuses.
@export var family: StringName = &""

## Which armour set this belongs to, if any. Empty for everything else.
@export var set_id: StringName = &""

## Material tier, standing for depth. The bible ties tier to material and
## dungeon depth, so iron is tier one and blacksteel is deeper.
@export_range(1, 10, 1) var tier: int = 1

## Footprint in inventory cells, before rotation.
@export var grid_size: Vector2i = Vector2i(1, 1)

## Weight in kilograms. Drives encumbrance through the curve already tested in
## [MovementSolver.load_multiplier].
@export_range(0.0, 200.0, 0.05) var weight: float = 1.0

## Lowest and highest condition a freshly found item can have, from 0 to 1.
## Loot from a catacomb is rarely pristine.
@export var condition_range: Vector2 = Vector2(0.55, 1.0)

## Whether it is one of a kind: a named thing from the Ancient City, always found whole, at its
## best, and as it was made, never with a random affix on it: the Named Unique rung.
@export var unique: bool = false

## For something never worn, how rare it is: a reagent, a trophy, a recipe book or a torn page.
## Not a power level, since such a thing has no stats, but how hard it is to come by. -1 keeps
## the old rule that a thing never worn is Common. Decision 0039.
@export_range(-1, 9, 1) var fixed_rarity: int = -1

## What it does beyond its numbers, whatever its roll: its own abilities. See [ItemAbility].
@export var abilities: Array[ItemAbility] = []

## Its natures, for resonance: worn beside other pieces that share one, they wake a power none
## has alone. See [Resonance].
@export var tags: Array[StringName] = []

## For an item without its own picture or model: the item whose shape it is drawn with, and the
## colour it is drawn in, so a new blade looks like a blade until it is given its own art.
@export var look: StringName = &""
@export var look_tint: Color = Color.WHITE


## Whether this is worn or held at all.
##
## Most things are. Trophies and draughts are carried in the pack and never go on
## the body, and [member slot] means nothing for them: the slot enum is saved as a
## number and may only be appended to, so rather than a slot that means "none" the
## kinds of item that are never worn say so themselves.
func is_wearable() -> bool:
	return true


## Whether this definition is sound. Subclasses add their own checks.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("item has no id")
	if grid_size.x < 1 or grid_size.y < 1:
		problems.append("%s: grid_size must be at least one cell" % id)
	if condition_range.x > condition_range.y:
		problems.append("%s: condition_range is inverted" % id)
	if weight < 0.0:
		problems.append("%s: negative weight" % id)
	for ability in abilities:
		if ability == null:
			problems.append("%s: an ability is missing" % id)
		else:
			problems.append_array(ability.describe_problems())
	return problems


## Rolls a starting condition for a new instance.
func roll_condition(rng: DeterministicRng) -> float:
	if condition_range.y <= condition_range.x:
		return clampf(condition_range.x, 0.0, 1.0)
	return clampf(rng.next_float(condition_range.x, condition_range.y), 0.0, 1.0)
