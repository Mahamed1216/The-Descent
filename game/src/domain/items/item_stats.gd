class_name ItemStats
extends RefCounted
## One item's final numbers, after everything has been applied.
##
## The flat, immutable end of the resolution pipeline. Nothing downstream needs
## to know whether a number came from the base item, its tier, its roll, an
## affix or its condition, which is what keeps the pipeline from becoming a
## tangle: there is exactly one place that composes, and one shape that comes
## out.
##
## Armour contributes [b]reductions[/b] rather than multipliers, because they add
## across the six worn slots and are converted once at the end.

## Weight in kilograms, after any affix that lightens it.
var weight: float = 0.0

## Weapon damage multiplier.
var damage_scale: float = 1.0

## Weapon guard damage multiplier. The design bible's axes set this high.
var guard_break_scale: float = 1.0

## Damage reductions, summed across worn pieces before conversion.
var reduction_slash: float = 0.0
var reduction_pierce: float = 0.0
var reduction_blunt: float = 0.0
var reduction_stagger: float = 0.0
var reduction_poison: float = 0.0
var reduction_fire: float = 0.0

## How loud this makes its wearer. Zero is silent.
var noise_multiplier: float = 1.0

## Movement speed multiplier.
var move_multiplier: float = 1.0

## Stamina cost multiplier.
var stamina_multiplier: float = 1.0

## Extra carrying capacity in kilograms. The accessory's whole purpose.
var carry_capacity_bonus: float = 0.0


## Adds [param other] into this block.
##
## Reductions, weight and capacity add. Multipliers multiply. Because each
## channel only ever composes one way, the order pieces are added in cannot
## change the result, which is asserted directly in the tests.
func absorb(other: ItemStats) -> void:
	weight += other.weight
	reduction_slash += other.reduction_slash
	reduction_pierce += other.reduction_pierce
	reduction_blunt += other.reduction_blunt
	reduction_stagger += other.reduction_stagger
	reduction_poison += other.reduction_poison
	reduction_fire += other.reduction_fire
	carry_capacity_bonus += other.carry_capacity_bonus

	damage_scale *= other.damage_scale
	guard_break_scale *= other.guard_break_scale
	noise_multiplier *= other.noise_multiplier
	move_multiplier *= other.move_multiplier
	stamina_multiplier *= other.stamina_multiplier


## The resistance profile these reductions produce.
func to_resistances() -> Resistances:
	return Resistances.from_reductions(
		reduction_slash,
		reduction_pierce,
		reduction_blunt,
		reduction_stagger,
		reduction_poison,
		reduction_fire
	)


## A copy, so a cached block cannot be mutated by a caller.
func duplicate_stats() -> ItemStats:
	var copy: ItemStats = ItemStats.new()
	copy.absorb(self)
	return copy


## An empty block that composes as a no-op.
static func neutral() -> ItemStats:
	return ItemStats.new()
