extends GdUnitTestSuite
## Candles a player can light with the flame they carry: lit, they are a real light the
## darkness system counts; snuffed, they are not.

const SCENE: String = "res://src/scenes/interactables/lightable_prop.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const CANDELABRA: String = "res://src/resources/props/candelabra.tres"
const FLOOR_CANDLES: String = "res://src/resources/props/candles.tres"
const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"

var _root: Node2D = null
var _controller: VisibilityController = null
var _viewer: Node2D = null


func before_test() -> void:
	RunState.reset()
	RunState.start_run(4321)
	_controller = auto_free(VisibilityController.new())
	var profile: VisionProfile = VisionProfile.new()
	profile.view_distance = 600.0
	profile.dark_vision_radius = 0.0
	profile.personal_glow_radius = 0.0
	_controller.vision_profile = profile
	add_child(_controller)
	_root = auto_free(Node2D.new())
	add_child(_root)
	_viewer = auto_free(Node2D.new())
	add_child(_viewer)
	_controller.set_viewer(_viewer)


func after_test() -> void:
	RunState.reset()


func _candles(at: Vector2 = Vector2(200.0, 0.0), path: String = CANDELABRA) -> LightableProp:
	var placement: PropPlacement = PropPlacement.new()
	placement.definition = load(path)
	placement.position = at
	var candles: LightableProp = auto_free(load(SCENE).instantiate())
	candles.position = at
	candles.setup(placement, LitTexture.load_from(PropPainter.ATLAS))
	_root.add_child(candles)
	return candles


## A player carrying a torch, lit or not.
func _player(lit: bool) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	player.attach_torch(torch, _root)
	torch.lit = lit
	return player


## A creature-sized thing hidden by the dark until something lights it.
func _hidden_thing(at: Vector2) -> Node2D:
	var thing: Node2D = auto_free(Node2D.new())
	_root.add_child(thing)
	thing.global_position = at
	var concealable: Concealable = Concealable.new()
	concealable.sample_radius = 4.0
	thing.add_child(concealable)
	return thing


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func test_the_candelabrum_and_the_floor_candles_are_complete() -> void:
	for path in [CANDELABRA, FLOOR_CANDLES]:
		var definition: PropDefinition = load(path)
		(
			assert_array(Array(definition.describe_problems()))
			. override_failure_message(path)
			. is_empty()
		)
		assert_bool(definition.lightable).is_true()


func test_each_light_burns_where_its_own_flames_are_painted() -> void:
	# The candles on the floor are lit from just above the floor, and the candelabrum from
	# among its candles, in the plane the darkness works in and in the 3D picture alike.
	var standing: LightableProp = _candles(Vector2(200.0, 0.0))
	var low: LightableProp = _candles(Vector2(-200.0, 0.0), FLOOR_CANDLES)
	for candles: LightableProp in [standing, low]:
		var painted: float = candles.definition.flame_height()
		assert_float(painted).is_greater(0.0)
		assert_float(-candles.get_light().position.y).is_equal_approx(
			painted * LightableProp.LIGHT_RISE, 0.01
		)
		assert_float(LightView.height_of(candles.get_light())).is_equal_approx(
			WorldSpace.metres(painted), 0.001
		)
	assert_float(LightView.height_of(low.get_light())).is_less(
		LightView.height_of(standing.get_light())
	)


func test_it_asks_for_a_flame_and_is_lit_with_one() -> void:
	var candles: LightableProp = _candles()
	var dark: Player = _player(false)
	assert_str(candles.get_prompt(dark)).is_equal("Needs a flame")
	candles.interact(dark)
	assert_bool(candles.is_lit()).is_false()

	var lit: Player = _player(true)
	assert_str(candles.get_prompt(lit)).is_equal("Light the candles")
	candles.interact(lit)
	assert_bool(candles.is_lit()).is_true()
	assert_str(candles.get_prompt(lit)).is_equal("Snuff the candles")


func test_lit_candles_show_what_stands_beside_them() -> void:
	var candles: LightableProp = _candles(Vector2(200.0, 0.0))
	var thing: Node2D = _hidden_thing(Vector2(240.0, 0.0))
	await _settle()
	assert_bool(thing.visible).is_false()

	# Lit by a player standing well away, so only the candles can be what shows it.
	var player: Player = _player(true)
	player.global_position = Vector2(-1200.0, 0.0)
	candles.interact(player)
	await _settle()
	assert_bool(candles.get_light().get_light_source().enabled).is_true()
	assert_bool(thing.visible).is_true()

	# Snuffed, the dark comes back.
	candles.interact(null)
	await _settle()
	assert_bool(candles.is_lit()).is_false()
	assert_bool(thing.visible).is_false()


func test_a_generated_floor_builds_its_candelabra_to_be_lit() -> void:
	var config: FloorConfig = load(CONFIG)
	var built_any: bool = false
	for seed_value in [2468, 1234, 777, 4242]:
		var plan: FloorPlan = (
			FloorGenerator.generate(config, DeterministicRng.new(seed_value), 1, seed_value).plan
		)
		var parent: Node2D = auto_free(Node2D.new())
		add_child(parent)
		var built: FloorBuilder.Built = FloorBuilder.build(plan, config, parent, _controller)
		for candles in built.lightables:
			assert_bool(candles.is_lit()).is_false()
			built_any = true
		for prop in built.props:
			assert_object(prop.region_rect).is_not_equal(
				Rect2(PropPainter.region_of(&"candelabra"))
			)
		if built_any:
			break
	assert_bool(built_any).is_true()
