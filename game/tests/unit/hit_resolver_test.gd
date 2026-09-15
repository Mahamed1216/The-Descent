extends GdUnitTestSuite
## Guards swing timing, reach and arc.


func _sword() -> AttackDefinition:
	var attack: AttackDefinition = AttackDefinition.new()
	attack.id = &"test_sword"
	attack.damage = 14.0
	attack.kind = DamageType.Kind.SLASH
	attack.stagger = 10.0
	attack.windup = 0.20
	attack.active = 0.10
	attack.recovery = 0.25
	attack.reach = 30.0
	attack.arc_degrees = 100.0
	attack.stamina_cost = 14.0
	return attack


func _spear() -> AttackDefinition:
	# Long and narrow: the design bible has polearms controlling corridors.
	var attack: AttackDefinition = _sword()
	attack.reach = 60.0
	attack.arc_degrees = 30.0
	return attack


# --- Reach -----------------------------------------------------------------


func test_a_target_in_front_and_in_reach_is_hit() -> void:
	(
		assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), Vector2(20.0, 0.0)))
		. is_true()
	)


func test_a_target_beyond_reach_is_missed() -> void:
	(
		assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), Vector2(45.0, 0.0)))
		. is_false()
	)


func test_target_radius_extends_effective_reach() -> void:
	# A large creature is hit before its centre is in range.
	(
		assert_bool(
			HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), Vector2(40.0, 0.0), 0.0)
		)
		. is_false()
	)
	(
		assert_bool(
			HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), Vector2(40.0, 0.0), 12.0)
		)
		. is_true()
	)


func test_a_spear_reaches_further_than_a_sword() -> void:
	var far: Vector2 = Vector2(50.0, 0.0)
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), far)).is_false()
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _spear(), far)).is_true()


# --- Arc -------------------------------------------------------------------


func test_a_target_behind_the_attacker_is_missed() -> void:
	(
		assert_bool(
			HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), Vector2(-20.0, 0.0))
		)
		. is_false()
	)


func test_a_target_just_inside_the_arc_is_hit() -> void:
	# A 100 degree arc reaches 50 degrees either side of facing.
	var inside: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(45.0)) * 20.0
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), inside)).is_true()


func test_a_target_just_outside_the_arc_is_missed() -> void:
	var outside: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(55.0)) * 20.0
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), outside)).is_false()


func test_the_arc_is_symmetric() -> void:
	var above: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(40.0)) * 20.0
	var below: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(-40.0)) * 20.0
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), above)).is_true()
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), below)).is_true()


func test_a_narrow_spear_misses_what_a_wide_sword_catches() -> void:
	var off_angle: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(40.0)) * 25.0
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), off_angle)).is_true()
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _spear(), off_angle)).is_false()


func test_arc_follows_the_attacker_facing() -> void:
	var north: Vector2 = Vector2(0.0, -20.0)
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.UP, _sword(), north)).is_true()
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.DOWN, _sword(), north)).is_false()


func test_an_overlapping_target_is_always_hit() -> void:
	# Two bodies in the same place have no direction between them, so arc cannot
	# be judged and the blow simply lands.
	assert_bool(HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), Vector2.ZERO)).is_true()
	(
		assert_bool(
			HitResolver.connects(Vector2.ZERO, Vector2.RIGHT, _sword(), Vector2(-3.0, 0.0), 8.0)
		)
		. is_true()
	)


# --- Target selection ------------------------------------------------------


func test_the_nearest_connecting_target_is_chosen() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(28.0, 0.0), Vector2(12.0, 0.0)])
	(
		assert_int(
			HitResolver.nearest_connecting_index(Vector2.ZERO, Vector2.RIGHT, _sword(), positions)
		)
		. is_equal(1)
	)


func test_targets_out_of_arc_are_skipped_in_favour_of_further_valid_ones() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(-8.0, 0.0), Vector2(26.0, 0.0)])
	(
		assert_int(
			HitResolver.nearest_connecting_index(Vector2.ZERO, Vector2.RIGHT, _sword(), positions)
		)
		. is_equal(1)
	)


func test_no_connecting_target_returns_minus_one() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(-40.0, 0.0)])
	(
		assert_int(
			HitResolver.nearest_connecting_index(Vector2.ZERO, Vector2.RIGHT, _sword(), positions)
		)
		. is_equal(-1)
	)
	(
		assert_int(
			HitResolver.nearest_connecting_index(
				Vector2.ZERO, Vector2.RIGHT, _sword(), PackedVector2Array()
			)
		)
		. is_equal(-1)
	)
