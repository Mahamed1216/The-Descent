class_name SetBonusTier
extends Resource
## One rung of an armour set bonus, earned at a piece count.
##
## The owner chose tiered bonuses at two, four and six pieces, and the tiering
## is what makes the design bible's requirement work: "Mixed sets must remain
## competitive. A hybrid using two Knight, two Assassin, and two Ranger pieces
## should have a legitimate purpose." Wearing two of each earns three separate
## two-piece rungs, so a hybrid is a real build rather than a penalty.
##
## The balance rule, which the tests assert rather than merely state: the two
## piece rung is the most stat efficient, and the four and six piece rungs grant
## identity rather than raw numbers. Otherwise a full set would dominate and the
## hybrid would be a trap.

## How many pieces of the set must be worn to earn this.
@export_range(1, 6, 1) var pieces_required: int = 2

## What the player is told they get.
@export var description: String = ""

## Damage reductions added on top of the worn pieces.
@export_range(0.0, 8.0, 0.01) var reduction_slash: float = 0.0
@export_range(0.0, 8.0, 0.01) var reduction_pierce: float = 0.0
@export_range(0.0, 8.0, 0.01) var reduction_blunt: float = 0.0
@export_range(0.0, 8.0, 0.01) var reduction_stagger: float = 0.0
@export_range(0.0, 8.0, 0.01) var reduction_fire: float = 0.0

## Noise multiplier. Below one is the Assassin set's whole identity.
@export_range(0.0, 4.0, 0.01) var noise_multiplier: float = 1.0

## Movement speed multiplier.
@export_range(0.1, 3.0, 0.01) var move_multiplier: float = 1.0

## Stamina cost multiplier. Below one is the Knight set rewarding a held guard.
@export_range(0.1, 4.0, 0.01) var stamina_multiplier: float = 1.0

## Extra carrying capacity in kilograms.
@export_range(0.0, 200.0, 0.5) var carry_capacity_bonus: float = 0.0

## How much further its wearer sees in complete darkness while moving, as a
## multiple of the personal glow. One is no change. The Archer set's Keen Sense.
##
## Sight, never light: see [DarkSight]. Rungs do not multiply each other for this;
## the strongest one worn counts.
@export_range(1.0, 6.0, 0.05) var moving_darkness_sight: float = 1.0

## The same, once the wearer has stood still long enough for their eyes to adjust.
## The Assassin set's reward for waiting in the dark, and the Archer set's for
## watching from it.
@export_range(1.0, 6.0, 0.05) var still_darkness_sight: float = 1.0

## Reserved for Phase 12, when set bonuses can trigger on behaviour rather than
## only on piece count: a Knight rung that rewards blocking a doorway needs
## doorway detection that does not exist yet. Empty in every shipped set.
@export var behaviour_id: StringName = &""


## This rung as a stat contribution, so it composes exactly like an item does.
func to_stats() -> ItemStats:
	var stats: ItemStats = ItemStats.new()
	stats.reduction_slash = reduction_slash
	stats.reduction_pierce = reduction_pierce
	stats.reduction_blunt = reduction_blunt
	stats.reduction_stagger = reduction_stagger
	stats.reduction_fire = reduction_fire
	stats.noise_multiplier = noise_multiplier
	stats.move_multiplier = move_multiplier
	stats.stamina_multiplier = stamina_multiplier
	stats.carry_capacity_bonus = carry_capacity_bonus
	return stats
