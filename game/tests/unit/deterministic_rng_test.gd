extends GdUnitTestSuite
## Guards the reproducibility rule: the same seed must always produce the same
## run. Procedural generation and loot tests depend on this holding.


func test_same_seed_produces_same_sequence() -> void:
	var first: DeterministicRng = DeterministicRng.new(12345)
	var second: DeterministicRng = DeterministicRng.new(12345)
	for i in 64:
		assert_int(first.next_int(0, 1000)).is_equal(second.next_int(0, 1000))


func test_different_seeds_diverge() -> void:
	var first: DeterministicRng = DeterministicRng.new(1)
	var second: DeterministicRng = DeterministicRng.new(2)
	var matches: int = 0
	for i in 64:
		if first.next_int(0, 1_000_000) == second.next_int(0, 1_000_000):
			matches += 1
	# Collisions are possible but 64 identical draws would mean the seed is ignored.
	assert_int(matches).is_less(8)


func test_derived_streams_are_independent_of_draw_order() -> void:
	# Rolling loot must not change the dungeon layout. Drawing from one derived
	# stream must not advance any other.
	var parent_a: DeterministicRng = DeterministicRng.new(777)
	var layout_a: DeterministicRng = parent_a.derive("layout")
	var expected: Array[int] = []
	for i in 16:
		expected.append(layout_a.next_int(0, 9999))

	var parent_b: DeterministicRng = DeterministicRng.new(777)
	var loot_b: DeterministicRng = parent_b.derive("loot")
	for i in 100:
		loot_b.next_int(0, 9999)
	var layout_b: DeterministicRng = parent_b.derive("layout")
	var actual: Array[int] = []
	for i in 16:
		actual.append(layout_b.next_int(0, 9999))

	assert_array(actual).is_equal(expected)


func test_derived_streams_differ_from_each_other() -> void:
	var parent: DeterministicRng = DeterministicRng.new(42)
	var layout: DeterministicRng = parent.derive("layout")
	var loot: DeterministicRng = parent.derive("loot")
	var matches: int = 0
	for i in 32:
		if layout.next_int(0, 1_000_000) == loot.next_int(0, 1_000_000):
			matches += 1
	assert_int(matches).is_less(4)


func test_derive_is_reproducible() -> void:
	var a: DeterministicRng = DeterministicRng.new(99).derive("floor:3:layout")
	var b: DeterministicRng = DeterministicRng.new(99).derive("floor:3:layout")
	for i in 32:
		assert_int(a.next_int(-500, 500)).is_equal(b.next_int(-500, 500))


func test_next_int_respects_inclusive_bounds() -> void:
	var rng: DeterministicRng = DeterministicRng.new(5)
	var saw_low: bool = false
	var saw_high: bool = false
	for i in 500:
		var value: int = rng.next_int(3, 6)
		assert_int(value).is_between(3, 6)
		if value == 3:
			saw_low = true
		if value == 6:
			saw_high = true
	assert_bool(saw_low).is_true()
	assert_bool(saw_high).is_true()


func test_next_int_with_equal_bounds_is_constant() -> void:
	var rng: DeterministicRng = DeterministicRng.new(5)
	for i in 10:
		assert_int(rng.next_int(4, 4)).is_equal(4)


func test_chance_handles_certain_and_impossible() -> void:
	var rng: DeterministicRng = DeterministicRng.new(8)
	for i in 20:
		assert_bool(rng.chance(0.0)).is_false()
		assert_bool(rng.chance(1.0)).is_true()
		assert_bool(rng.chance(-1.0)).is_false()
		assert_bool(rng.chance(2.0)).is_true()


func test_weighted_pick_never_returns_zero_weight_entry() -> void:
	var rng: DeterministicRng = DeterministicRng.new(31)
	# Index 1 must never be chosen because its weight is zero.
	var weights: PackedFloat32Array = PackedFloat32Array([1.0, 0.0, 1.0])
	for i in 400:
		assert_int(rng.pick_weighted_index(weights)).is_not_equal(1)


func test_weighted_pick_follows_weights() -> void:
	var rng: DeterministicRng = DeterministicRng.new(31)
	var weights: PackedFloat32Array = PackedFloat32Array([9.0, 1.0])
	var zero_count: int = 0
	for i in 1000:
		if rng.pick_weighted_index(weights) == 0:
			zero_count += 1
	assert_int(zero_count).is_between(820, 970)


func test_shuffle_is_seeded_and_preserves_contents() -> void:
	var a: Array = [1, 2, 3, 4, 5, 6, 7, 8]
	var b: Array = [1, 2, 3, 4, 5, 6, 7, 8]
	DeterministicRng.new(1234).shuffle(a)
	DeterministicRng.new(1234).shuffle(b)
	assert_array(a).is_equal(b)
	a.sort()
	assert_array(a).is_equal([1, 2, 3, 4, 5, 6, 7, 8])


func test_state_can_be_saved_and_restored() -> void:
	var rng: DeterministicRng = DeterministicRng.new(2024)
	for i in 10:
		rng.next_int(0, 100)
	var state: int = rng.get_state()
	var expected: Array[int] = []
	for i in 10:
		expected.append(rng.next_int(0, 100))

	rng.set_state(state)
	var actual: Array[int] = []
	for i in 10:
		actual.append(rng.next_int(0, 100))
	assert_array(actual).is_equal(expected)


func test_fnv1a_is_stable_and_distinct() -> void:
	# Hard coded expectations pin the hash so a future refactor cannot silently
	# change every recorded run seed.
	assert_int(DeterministicRng.fnv1a_64("")).is_equal(-3750763034362895579)
	assert_int(DeterministicRng.fnv1a_64("layout")).is_not_equal(DeterministicRng.fnv1a_64("loot"))
	assert_int(DeterministicRng.fnv1a_64("layout")).is_equal(DeterministicRng.fnv1a_64("layout"))


func test_seed_from_text() -> void:
	assert_int(DeterministicRng.seed_from_text("4711")).is_equal(4711)
	assert_int(DeterministicRng.seed_from_text("  4711  ")).is_equal(4711)
	assert_int(DeterministicRng.seed_from_text("catacombs")).is_equal(
		DeterministicRng.fnv1a_64("catacombs")
	)
	# An empty phrase must still yield a usable seed.
	assert_int(DeterministicRng.seed_from_text("")).is_not_equal(0)
