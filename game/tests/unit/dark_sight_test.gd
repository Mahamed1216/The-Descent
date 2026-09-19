extends GdUnitTestSuite
## Eyes adjusting to the dark, and the set rungs that deepen it.
##
## The owner's rules, as numbers: standing still in complete darkness sees 1.3
## times as far once adjusted; Keen Sense 2.5 times once still and 1.8 while
## moving; the Assassin set 3 times once still. The strongest applies, nothing
## multiplies, and in light none of it applies at all.


func _profile() -> VisionProfile:
	var profile: VisionProfile = VisionProfile.new()
	profile.personal_glow_radius = 22.0
	profile.dark_adaptation = 1.3
	profile.dark_adaptation_seconds = 2.0
	return profile


func _adjusted(sight: DarkSight, profile: VisionProfile) -> void:
	for i in 30:
		sight.advance(0.1, true, true, profile)


# --- Adjusting ---------------------------------------------------------------------


func test_fresh_eyes_see_only_their_glow() -> void:
	var sight: DarkSight = DarkSight.new()
	assert_float(sight.multiplier(true, _profile())).is_equal(1.0)
	assert_float(sight.radius(true, _profile())).is_equal(0.0)


func test_standing_still_in_the_dark_adjusts_to_1_3() -> void:
	var sight: DarkSight = DarkSight.new()
	_adjusted(sight, _profile())
	assert_float(sight.adaptation).is_equal(1.0)
	assert_float(sight.multiplier(true, _profile())).is_equal_approx(1.3, 0.0001)
	assert_float(sight.radius(true, _profile())).is_equal_approx(28.6, 0.001)


func test_adjusting_takes_the_time_the_profile_says() -> void:
	var sight: DarkSight = DarkSight.new()
	sight.advance(1.0, true, true, _profile())
	assert_float(sight.adaptation).is_equal_approx(0.5, 0.0001)
	assert_float(sight.multiplier(true, _profile())).is_equal_approx(1.15, 0.0001)


func test_moving_resets_the_adjustment_at_once() -> void:
	var sight: DarkSight = DarkSight.new()
	_adjusted(sight, _profile())
	sight.advance(0.016, true, false, _profile())
	assert_float(sight.adaptation).is_equal(0.0)
	assert_float(sight.multiplier(true, _profile())).is_equal(1.0)


func test_light_resets_the_adjustment_and_cancels_it() -> void:
	var sight: DarkSight = DarkSight.new()
	_adjusted(sight, _profile())
	assert_float(sight.multiplier(false, _profile())).is_equal(1.0)
	sight.advance(0.016, false, true, _profile())
	assert_float(sight.adaptation).is_equal(0.0)


# --- Set rungs ---------------------------------------------------------------------


func test_keen_sense_sees_further_while_moving() -> void:
	var sight: DarkSight = DarkSight.new()
	assert_float(sight.multiplier(true, _profile(), 1.8, 2.5)).is_equal_approx(1.8, 0.0001)
	assert_float(sight.radius(true, _profile(), 1.8, 2.5)).is_equal_approx(39.6, 0.001)


func test_keen_sense_sees_furthest_once_still() -> void:
	var sight: DarkSight = DarkSight.new()
	_adjusted(sight, _profile())
	assert_float(sight.multiplier(true, _profile(), 1.8, 2.5)).is_equal_approx(2.5, 0.0001)


func test_the_assassin_set_sees_three_times_as_far_once_still() -> void:
	var sight: DarkSight = DarkSight.new()
	assert_float(sight.multiplier(true, _profile(), 1.0, 3.0)).is_equal(1.0)
	_adjusted(sight, _profile())
	assert_float(sight.multiplier(true, _profile(), 1.0, 3.0)).is_equal_approx(3.0, 0.0001)


func test_the_strongest_applies_and_nothing_multiplies() -> void:
	# Archer and Assassin rungs worn together: the better of each, never a product.
	var sight: DarkSight = DarkSight.new()
	assert_float(sight.multiplier(true, _profile(), 1.8, 3.0)).is_equal_approx(1.8, 0.0001)
	_adjusted(sight, _profile())
	assert_float(sight.multiplier(true, _profile(), 1.8, 3.0)).is_equal_approx(3.0, 0.0001)


func test_no_set_bonus_works_in_the_light() -> void:
	var sight: DarkSight = DarkSight.new()
	_adjusted(sight, _profile())
	assert_float(sight.multiplier(false, _profile(), 1.8, 3.0)).is_equal(1.0)
	assert_float(sight.radius(false, _profile(), 1.8, 3.0)).is_equal(0.0)


func test_a_profile_can_turn_adjusting_off() -> void:
	var profile: VisionProfile = _profile()
	profile.dark_adaptation = 1.0
	var sight: DarkSight = DarkSight.new()
	_adjusted(sight, profile)
	assert_float(sight.radius(true, profile)).is_equal(0.0)


# --- Worn sets report the strongest rungs -------------------------------------------


func test_four_archer_pieces_earn_keen_sense_and_three_do_not() -> void:
	var sets: Array[ArmourSet] = [load("res://src/resources/items/sets/archer_set.tres")]
	var loadout: Loadout = Loadout.new(sets, 20.0)
	var slots: Array[String] = ["hood", "jerkin", "bracers", "leggings"]
	for index in 3:
		_wear(loadout, slots[index])
	assert_float(loadout.summarise().still_darkness_sight).is_equal(1.0)

	_wear(loadout, slots[3])
	assert_float(loadout.summarise().still_darkness_sight).is_equal_approx(2.5, 0.001)
	assert_float(loadout.summarise().moving_darkness_sight).is_equal_approx(1.8, 0.001)


func _wear(loadout: Loadout, piece: String) -> void:
	var armour: ArmourItem = load("res://src/resources/items/armour/archer_%s.tres" % piece)
	loadout.equip(int(armour.slot), ItemInstance.new(armour))
