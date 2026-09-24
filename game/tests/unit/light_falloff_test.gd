extends GdUnitTestSuite
## How a light draws, now that the art it lights has normal maps.
##
## The property that matters is the one the darkness rule rests on: what a room looks
## like and what the game admits a player can see are the same circle. A light that
## meets a normal map lights flat floor less squarely the further it is from it, so the
## texture holds the rule divided by that, and flat floor comes out exactly on the rule.

const CORES: Array[float] = [LightFalloff.TORCH_CORE, 0.45, 0.2, 0.8]


func test_flat_floor_is_lit_exactly_as_the_rule_says() -> void:
	# The worst disagreement anywhere, asserted once rather than a hundred times a core.
	var worst: float = 0.0
	var worst_at: String = ""
	for core in CORES:
		var rule: LightSource = LightSource.new(Vector2.ZERO, 1.0)
		rule.core_ratio = core
		for step in 100:
			var reach: float = float(step) / 100.0
			var drawn: float = LightFalloff.level(reach, core) * LightFalloff.facing(reach)
			var said: float = LightFalloff.EXPOSURE * rule.level_at(Vector2(reach, 0.0))
			if absf(drawn - said) > worst:
				worst = absf(drawn - said)
				worst_at = "%.2f of the radius with a core of %.2f" % [reach, core]
	(
		assert_float(worst)
		. override_failure_message("flat floor is off the rule at %s" % worst_at)
		. is_less(0.0001)
	)


func test_nothing_is_drawn_at_or_beyond_the_radius() -> void:
	for core in CORES:
		assert_float(LightFalloff.level(1.0, core)).is_equal(0.0)
		assert_float(LightFalloff.level(1.3, core)).is_equal(0.0)
	# The corners of the texture lie outside the circle it draws.
	var image: Image = LightFalloff.texture().get_image()
	var last: int = LightFalloff.SIZE - 1
	for corner in [Vector2i(0, 0), Vector2i(last, 0), Vector2i(0, last), Vector2i(last, last)]:
		assert_float(image.get_pixelv(corner).r).is_equal(0.0)


func test_the_texture_never_has_to_clip() -> void:
	# Eight bits a channel hold up to one. The headroom is what a low light needs.
	var highest: float = 0.0
	for core in CORES:
		for step in 1000:
			var reach: float = float(step) / 1000.0
			highest = maxf(highest, LightFalloff.level(reach, core) / LightFalloff.HEADROOM)
	assert_float(highest).is_less_equal(1.0)


func test_the_texture_holds_the_falloff() -> void:
	var image: Image = LightFalloff.texture(LightFalloff.TORCH_CORE).get_image()
	var half: float = float(LightFalloff.SIZE) * 0.5
	for x in [128, 150, 180, 200, 230, 250]:
		var reach: float = (float(x) + 0.5 - half) / half
		var wanted: float = (
			LightFalloff.level(reach, LightFalloff.TORCH_CORE) / LightFalloff.HEADROOM
		)
		assert_float(image.get_pixel(x, LightFalloff.SIZE / 2).r).is_equal_approx(
			wanted, 1.0 / 255.0
		)


func test_one_texture_is_made_per_core() -> void:
	assert_object(LightFalloff.texture(0.42)).is_same(LightFalloff.texture(0.42))
	assert_object(LightFalloff.texture(0.42)).is_not_same(LightFalloff.texture(0.6))


func test_a_light_stands_higher_the_further_it_reaches() -> void:
	assert_float(LightFalloff.height_for(300.0)).is_equal(300.0 * LightFalloff.HEIGHT_RATIO)
	assert_float(LightFalloff.height_for(600.0)).is_equal(2.0 * LightFalloff.height_for(300.0))


func test_what_the_texture_gives_up_the_energy_gets_back() -> void:
	assert_float(LightFalloff.energy_for(1.15)).is_equal(1.15 * LightFalloff.HEADROOM)


func test_flat_floor_faces_a_light_less_squarely_further_away() -> void:
	assert_float(LightFalloff.facing(0.0)).is_equal_approx(1.0, 0.000001)
	assert_float(LightFalloff.facing(0.5)).is_less(LightFalloff.facing(0.2))
	assert_float(LightFalloff.facing(1.0)).is_greater(0.0)
