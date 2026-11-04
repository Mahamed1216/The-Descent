class_name WeaponItem
extends ItemDefinition
## A weapon base, carrying the two swings it offers.
##
## Replaced the standalone WeaponDefinition from Phase 4, which existed only
## because items did not. The field names and the two methods were kept
## identical on purpose, so swapping the player over was a one word change.
##
## The design bible gives each family a physical identity rather than a damage
## number, and these fields are how that is said: a dagger has a short windup
## and a narrow arc, a hammer trades damage for stagger, an axe breaks guards.

## The tap swing: quick, cheap, low stagger.
@export var light: AttackDefinition

## The held swing: slow, expensive, heavy stagger.
@export var heavy: AttackDefinition

## How long the attack button must be held to commit to the heavy swing.
@export_range(0.05, 1.5, 0.01) var heavy_hold_time: float = 0.28

## Movement speed multiplier while swinging.
@export_range(0.0, 1.0, 0.05) var attack_move_multiplier: float = 0.30

## Movement speed multiplier while guarding.
@export_range(0.0, 1.0, 0.05) var block_move_multiplier: float = 0.55

## Damage multiplier at the worst and best roll quality. A high roll of a lesser
## rarity can reach into the range of a poor roll of a better one.
@export var damage_scale_range: Vector2 = Vector2(0.85, 1.25)

## Guard damage multiplier at worst and best quality. Axes set this high: the
## bible has them breaking armour, shields and doors.
@export var guard_break_range: Vector2 = Vector2(1.0, 1.0)

## How far the light it gives off reaches while it is held, in pixels: a blade of the Ancient
## City that burns with its own light. Nought for a weapon that gives none. Light that is held
## cannot be put out: it lights the way, and it shows the bearer to everything.
@export_range(0.0, 600.0, 1.0) var gives_light: float = 0.0

## What each blow it looses spends from the bag: &"arrow" for a bow, nothing for a blade. A
## weapon that spends ammunition looses nothing without it; see [AmmoItem] and [Quiver].
@export var ammo: StringName = &""

## What holding a draw costs, in stamina a second: a bow drawn and held. Nought for a blade,
## whose charge costs nothing until it swings. Decision 0070.
@export_range(0.0, 100.0, 0.5) var draw_cost_per_second: float = 0.0


## The swing earned by holding the button for [param held_seconds].
func swing_for(held_seconds: float) -> AttackDefinition:
	if heavy != null and held_seconds >= heavy_hold_time:
		return heavy
	return light


## Whether each blow spends something from the bag: a bow's arrows.
func spends_ammo() -> bool:
	return ammo != &""


## Longest reach of either swing, for sizing an attack sensor.
func max_reach() -> float:
	var reach: float = 0.0 if light == null else light.reach
	if heavy != null:
		reach = maxf(reach, heavy.reach)
	return reach


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if light == null:
		problems.append("%s: a weapon needs a light swing" % id)
	if slot != ItemSlot.Slot.WEAPON and slot != ItemSlot.Slot.OFFHAND:
		problems.append("%s: a weapon must occupy a hand" % id)
	# A bow looses what it spends: a blow struck by hand with an arrow is a knife with a cost.
	for blow: AttackDefinition in [light, heavy]:
		if spends_ammo() and blow != null and not blow.is_loosed():
			problems.append("%s: spends %s on a blow that looses nothing" % [id, ammo])
	return problems
