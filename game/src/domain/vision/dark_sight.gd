class_name DarkSight
extends RefCounted
## How far a viewer sees in complete darkness, as their eyes adjust.
##
## The design bible's rule, owner specified: a player standing still in complete
## darkness slowly sees 1.3 times as far around themselves. Armour deepens it at
## four pieces. The Archer set's Keen Sense sees 2.5 times as far once still and
## 1.8 times while moving; the Assassin set 3 times once still. The strongest
## applicable multiple counts, and nothing multiplies another.
##
## Measured as a multiple of the personal glow, the little the viewer already sees
## of themselves with no light, so an ordinary pair of eyes in the dark goes from
## seeing their own feet to seeing an arm's length past them.
##
## This is sight, not light. The radius it produces feeds the vision field's dark
## vision and nothing else: no [LightSource] is ever made from it, so standing
## still to see better never lights the player up for a creature.
##
## Pure state and arithmetic, so the rules are asserted directly; the scene side
## only reports stillness, darkness and what is worn.

## How adjusted the eyes are, from zero to one.
var adaptation: float = 0.0


## Advances or resets adjustment for one step of [param delta] seconds.
##
## Moving, or any light reaching the viewer, resets it at once. Eyes that have
## to adjust again after every step are what make stillness the price.
func advance(delta: float, in_darkness: bool, still: bool, profile: VisionProfile) -> void:
	if not in_darkness or not still or profile == null:
		adaptation = 0.0
		return
	if profile.dark_adaptation_seconds <= 0.0:
		adaptation = 1.0
		return
	adaptation = minf(1.0, adaptation + maxf(0.0, delta) / profile.dark_adaptation_seconds)


## The multiple of the personal glow the viewer sees right now.
##
## [param moving_bonus] and [param still_bonus] are the strongest rungs worn, as
## [EquipmentSummary] reports them. Out of darkness this is always one: in light,
## sight is the light's business.
func multiplier(
	in_darkness: bool, profile: VisionProfile, moving_bonus: float = 1.0, still_bonus: float = 1.0
) -> float:
	if not in_darkness or profile == null:
		return 1.0
	var moving: float = maxf(1.0, moving_bonus)
	var adjusted: float = maxf(moving, maxf(profile.dark_adaptation, still_bonus))
	return lerpf(moving, adjusted, adaptation)


## The dark sight radius to hand the vision field, or zero when there is nothing
## beyond what the personal glow already shows.
func radius(
	in_darkness: bool, profile: VisionProfile, moving_bonus: float = 1.0, still_bonus: float = 1.0
) -> float:
	if profile == null:
		return 0.0
	var scale: float = multiplier(in_darkness, profile, moving_bonus, still_bonus)
	if scale <= 1.0:
		return 0.0
	return profile.personal_glow_radius * scale
