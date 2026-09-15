class_name Condition
extends RefCounted
## How worn an item is, and what that costs.
##
## The design bible lists condition alongside rarity and affixes as part of what
## an item is, and makes repair an economy sink for Phase 8. Condition is
## applied last in the resolution pipeline and only to performance, so a rusted
## sword swings worse but is not lighter and is not worth less to carry out.
##
## A worn item never becomes useless. The floor multiplier stops a neglected
## weapon reaching zero damage, because an item that does nothing is just a
## slower way of being empty handed.

## Below this, an item is broken and refuses to be used.
const BROKEN_THRESHOLD: float = 0.15

## Performance of an item at zero condition, before the broken threshold bites.
const FLOOR_MULTIPLIER: float = 0.55


## Performance multiplier for [param condition], from 0 to 1.
static func performance_multiplier(condition: float) -> float:
	return lerpf(FLOOR_MULTIPLIER, 1.0, clampf(condition, 0.0, 1.0))


## Whether an item at [param condition] is too damaged to use.
static func is_broken(condition: float) -> bool:
	return condition < BROKEN_THRESHOLD


## Condition after [param wear] is applied. Never below zero.
static func degraded(condition: float, wear: float) -> float:
	return clampf(condition - maxf(0.0, wear), 0.0, 1.0)


## Condition after [param amount] of repair. Never above one.
static func repaired(condition: float, amount: float) -> float:
	return clampf(condition + maxf(0.0, amount), 0.0, 1.0)


## Readable band, for the interface.
static func to_name(condition: float) -> String:
	if is_broken(condition):
		return "broken"
	if condition < 0.35:
		return "battered"
	if condition < 0.65:
		return "worn"
	if condition < 0.9:
		return "serviceable"
	return "pristine"
