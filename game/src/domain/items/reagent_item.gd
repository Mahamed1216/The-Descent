class_name ReagentItem
extends ItemDefinition
## A pinch of something the crucible wants: grave dust, a salamander's tail, a pearl with no
## reflection. Decision 0039.
##
## Never carried in the pack. A reagent picked up goes into the [Satchel], counted like gold:
## at risk on the way out, banked through the gate, gone with a death. It takes no cell, which
## is what lets a recipe ask for three of something without asking for three cells.
##
## Where it turns up is its own data rather than a row in every loot table: the containers and
## creatures it is found in, the floors it is found on, and how common it is there. A loot
## table only says how often it gives up a reagent at all; see [member LootTable.reagent_chance].

## The loot tables it can turn up from, by file name: urn_loot, rattler_loot.
@export var found_in: Array[StringName] = []

## How likely it is against the other reagents the same source could give up.
@export_range(0.0, 100.0, 0.1) var find_weight: float = 1.0

## The floors it turns up on, both ends included. A deepest floor of 0 means no limit.
@export_range(1, 100, 1) var min_depth: int = 1
@export_range(0, 100, 1) var max_depth: int = 0

## How many one find gives.
@export_range(1, 9, 1) var count_min: int = 1
@export_range(1, 9, 1) var count_max: int = 1


func is_wearable() -> bool:
	return false


## Whether it can turn up from the loot table named [param table] at [param depth].
func found_at(table: StringName, depth: int) -> bool:
	return found_in.has(table) and depth >= min_depth and (max_depth == 0 or depth <= max_depth)


## How many one find gives, rolled.
func roll_count(rng: DeterministicRng) -> int:
	return rng.next_int(mini(count_min, count_max), maxi(count_min, count_max))


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if found_in.is_empty():
		problems.append("%s: a reagent found nowhere can never be found" % id)
	if find_weight <= 0.0:
		problems.append("%s: a reagent needs a positive find weight" % id)
	if max_depth != 0 and max_depth < min_depth:
		problems.append("%s: its deepest floor is above its shallowest" % id)
	if count_min > count_max:
		problems.append("%s: count_min exceeds count_max" % id)
	if fixed_rarity < ItemRarity.Tier.COMMON:
		problems.append("%s: a reagent says how rare it is" % id)
	return problems
