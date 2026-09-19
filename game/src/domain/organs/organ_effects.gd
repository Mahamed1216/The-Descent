class_name OrganEffects
extends RefCounted
## Turns an installed organ into the vision profile the darkness system reads.
##
## The Phase 7 acceptance criterion is that an organ "changes darkness behavior
## through a data driven effect". This is the one place where that happens, and
## it contains no organ names: it reads numbers off a resource and writes them
## into a profile, so the next organ is a `.tres` rather than a branch.
##
## Always returns a new profile. The base is an authored resource shared by every
## actor that uses it, and composing into it would leave the last surgery applied
## to everyone forever, including across a reload. That exact class of bug was
## found in the armour system during the pre-Phase-6 audit.


## The profile an actor sees with, given what is installed.
##
## [param organ] may be null, which is the ordinary case: no surgery, and the
## base profile comes back untouched as a copy.
static func compose(base: VisionProfile, organ: OrganItem) -> VisionProfile:
	if base == null:
		return VisionProfile.new()

	var composed: VisionProfile = base.duplicate(true)
	if organ == null:
		return composed

	composed.view_distance = base.view_distance * maxf(0.01, organ.view_distance_multiplier)

	# Dark vision takes the better of the two rather than adding. Two sources of
	# sight in pitch darkness are not twice as far, and adding would make a
	# second organ quietly the strongest thing in the game.
	composed.dark_vision_radius = maxf(base.dark_vision_radius, organ.dark_vision_radius)

	if organ.light_sensitivity_threshold > 0.0:
		composed.light_sensitivity_threshold = organ.light_sensitivity_threshold
		composed.dazzled_view_multiplier = organ.dazzled_view_multiplier

	return composed


## Whether [param organ] would actually change how an actor sees.
##
## Used by the interface to refuse installing something that does nothing, which
## would otherwise take the player's currency for no reason they could observe.
static func changes_anything(base: VisionProfile, organ: OrganItem) -> bool:
	if organ == null or base == null:
		return false
	var composed: VisionProfile = compose(base, organ)
	return (
		not is_equal_approx(composed.view_distance, base.view_distance)
		or not is_equal_approx(composed.dark_vision_radius, base.dark_vision_radius)
		or not is_equal_approx(
			composed.light_sensitivity_threshold, base.light_sensitivity_threshold
		)
	)
