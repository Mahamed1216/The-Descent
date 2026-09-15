class_name WeaponDefinition
extends Resource
## A weapon, as the pair of swings it offers.
##
## The design bible gives each weapon family a physical identity rather than a
## damage number, so a family is recorded here and the difference is expressed
## through the two [AttackDefinition] resources: a dagger has a fast light and a
## barely slower heavy, an axe has a slow heavy that breaks guards, a hammer
## trades damage for stagger.
##
## Phase 5 turns this into a real item with rarity, condition and affixes. For
## now it is the starting weapon, held directly by the actor.

## Stable identifier, recorded in save data.
@export var id: StringName = &""

@export var display_name: String = ""

## Which family this belongs to, for set bonuses and proficiency later.
@export var family: StringName = &"sword"

## The tap swing: quick, cheap, low stagger.
@export var light: AttackDefinition

## The held swing: slow, expensive, heavy stagger. The design bible makes this
## a stamina cost, so it is never simply better.
@export var heavy: AttackDefinition

## How long the attack button must be held to commit to the heavy swing.
@export_range(0.05, 1.5, 0.01) var heavy_hold_time: float = 0.28

## Movement speed multiplier while swinging. Attacks commit the actor, which is
## what makes positioning matter.
@export_range(0.0, 1.0, 0.05) var attack_move_multiplier: float = 0.30

## Movement speed multiplier while guarding.
@export_range(0.0, 1.0, 0.05) var block_move_multiplier: float = 0.55


## The swing earned by holding the button for [param held_seconds].
func swing_for(held_seconds: float) -> AttackDefinition:
	if heavy != null and held_seconds >= heavy_hold_time:
		return heavy
	return light


## Longest reach of either swing, for sizing an attack sensor.
func max_reach() -> float:
	var reach: float = 0.0 if light == null else light.reach
	if heavy != null:
		reach = maxf(reach, heavy.reach)
	return reach
