extends GdUnitTestSuite
## The Phase 7 acceptance test for "the organ changes darkness behavior through a
## data driven effect".
##
## Data driven means the vision code never asks which organ this is. These tests
## build organs that do not exist as content, and the composition has to handle
## them exactly as well as the one that ships: if it did not, the next organ
## would need a branch rather than a resource.


func _base() -> VisionProfile:
	var profile: VisionProfile = VisionProfile.new()
	profile.view_distance = 190.0
	profile.dark_vision_radius = 0.0
	profile.light_sensitivity_threshold = 0.0
	profile.dazzled_view_multiplier = 1.0
	return profile


func _organ(dark: float = 0.0, threshold: float = 0.0, dazzled: float = 1.0) -> OrganItem:
	var organ: OrganItem = OrganItem.new()
	organ.id = &"test_organ"
	organ.slot = ItemSlot.Slot.ACCESSORY
	organ.grid_size = Vector2i.ONE
	organ.dark_vision_radius = dark
	organ.light_sensitivity_threshold = threshold
	organ.dazzled_view_multiplier = dazzled
	organ.surgery_cost = 100
	return organ


# --- Composition ---------------------------------------------------------------


func test_no_organ_leaves_sight_exactly_as_it_was() -> void:
	var base: VisionProfile = _base()
	var composed: VisionProfile = OrganEffects.compose(base, null)

	assert_float(composed.view_distance).is_equal_approx(base.view_distance, 0.001)
	assert_float(composed.dark_vision_radius).is_equal_approx(0.0, 0.001)


func test_an_organ_grants_sight_in_complete_darkness() -> void:
	var composed: VisionProfile = OrganEffects.compose(_base(), _organ(96.0))
	assert_float(composed.dark_vision_radius).is_equal_approx(96.0, 0.001)


func test_an_organ_brings_its_drawback_with_it() -> void:
	var composed: VisionProfile = OrganEffects.compose(_base(), _organ(96.0, 0.45, 0.2))

	assert_float(composed.light_sensitivity_threshold).is_equal_approx(0.45, 0.001)
	(
		assert_float(composed.dazzled_view_multiplier)
		. override_failure_message("the advantage was installed and the drawback was not")
		. is_equal_approx(0.2, 0.001)
	)


func test_a_multiplier_scales_the_base_rather_than_replacing_it() -> void:
	var organ: OrganItem = _organ()
	organ.view_distance_multiplier = 0.5

	assert_float(OrganEffects.compose(_base(), organ).view_distance).is_equal_approx(95.0, 0.001)


func test_dark_vision_takes_the_better_of_the_two_rather_than_adding() -> void:
	# Two sources of sight in pitch darkness are not twice as far, and adding
	# would quietly make stacking the strongest thing in the game.
	var base: VisionProfile = _base()
	base.dark_vision_radius = 40.0

	var composed: VisionProfile = OrganEffects.compose(base, _organ(96.0))
	assert_float(composed.dark_vision_radius).is_equal_approx(96.0, 0.001)

	var weaker: VisionProfile = OrganEffects.compose(base, _organ(10.0))
	assert_float(weaker.dark_vision_radius).is_equal_approx(40.0, 0.001)


func test_composing_never_writes_into_the_authored_profile() -> void:
	# The base is a resource shared by every actor that uses it. Writing into it
	# would leave the last surgery applied to everyone, forever, across reloads.
	var base: VisionProfile = _base()
	OrganEffects.compose(base, _organ(96.0, 0.45, 0.2))

	(
		assert_float(base.dark_vision_radius)
		. override_failure_message("installing an organ edited the shared vision resource")
		. is_equal_approx(0.0, 0.001)
	)
	assert_float(base.light_sensitivity_threshold).is_equal_approx(0.0, 0.001)


func test_removing_an_organ_puts_sight_back_where_it_was() -> void:
	# Half of the acceptance criterion. Composing from the same base with nothing
	# installed has to be indistinguishable from never having had surgery.
	var base: VisionProfile = _base()
	var installed: VisionProfile = OrganEffects.compose(base, _organ(96.0, 0.45, 0.2))
	var removed: VisionProfile = OrganEffects.compose(base, null)

	assert_float(installed.dark_vision_radius).is_greater(0.0)
	(
		assert_float(removed.dark_vision_radius)
		. override_failure_message("sight did not return to normal after the organ came out")
		. is_equal_approx(base.dark_vision_radius, 0.001)
	)
	assert_float(removed.light_sensitivity_threshold).is_equal_approx(0.0, 0.001)


func test_an_organ_that_does_nothing_is_reported_as_doing_nothing() -> void:
	assert_bool(OrganEffects.changes_anything(_base(), _organ())).is_false()
	assert_bool(OrganEffects.changes_anything(_base(), _organ(96.0))).is_true()
	assert_bool(OrganEffects.changes_anything(_base(), null)).is_false()


# --- It has to be a tradeoff ---------------------------------------------------


func test_an_organ_with_no_drawback_is_refused_by_its_own_validation() -> void:
	# The bible reserves organs for powerful tradeoffs. An organ that only helps
	# is a stat increase wearing a more interesting name.
	var free_lunch: OrganItem = _organ(96.0)
	assert_str("\n".join(free_lunch.describe_problems())).contains("not a tradeoff")


func test_a_free_organ_is_refused() -> void:
	var organ: OrganItem = _organ(96.0, 0.45, 0.2)
	organ.surgery_cost = 0
	assert_str("\n".join(organ.describe_problems())).contains("expensive")


func test_a_real_tradeoff_passes() -> void:
	assert_array(_organ(96.0, 0.45, 0.2).describe_problems()).is_empty()
