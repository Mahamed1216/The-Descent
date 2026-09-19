extends GdUnitTestSuite
## Eyes adjusting to the dark, through a real player and the real darkness system.
##
## The domain rules are proved next door. These prove the wiring: that a player
## standing still in the dark comes to see something they could not, that a lit
## torch stops it, that Keen Sense arrives with the fourth archer piece, and that
## none of it is light a creature could see the player by.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const ARCHER: String = "res://src/resources/items/armour/archer_%s.tres"

var _controller: VisibilityController
var _player: Player


func before_test() -> void:
	RunState.reset()
	RunState.start_run(8080)

	_controller = auto_free(VisibilityController.new())
	var profile: VisionProfile = VisionProfile.new()
	profile.view_distance = 760.0
	profile.personal_glow_radius = 44.0
	profile.dark_adaptation = 1.3
	profile.dark_adaptation_seconds = 0.5
	_controller.vision_profile = profile
	_controller.track_explored = false
	add_child(_controller)

	_player = auto_free(load(PLAYER_SCENE).instantiate())
	add_child(_player)
	_player.global_position = Vector2.ZERO
	_player.input_enabled = false
	_controller.set_viewer(_player)


func after_test() -> void:
	RunState.reset()


func _run_for(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().physics_frame


## Something that must be hidden unless seen, [param distance] east of the player.
func _entity(distance: float) -> Concealable:
	var entity: Node2D = auto_free(Node2D.new())
	add_child(entity)
	entity.global_position = Vector2(distance, 0.0)
	var concealable: Concealable = Concealable.new()
	concealable.sample_radius = 0.0
	entity.add_child(concealable)
	return concealable


func _dark_sight() -> DarkSightSense:
	return _player.get_node("%DarkSight") as DarkSightSense


func test_standing_still_in_the_dark_reveals_what_the_glow_did_not() -> void:
	# Fifty two pixels: beyond the 44 pixel glow, inside 1.3 times it.
	var entity: Concealable = _entity(52.0)
	await _run_for(0.1)
	(
		assert_bool(entity.is_concealed())
		. override_failure_message("the glow already showed it, so this proves nothing")
		. is_true()
	)

	await _run_for(1.0)
	assert_float(_dark_sight().get_adaptation()).is_equal(1.0)
	assert_float(_controller.get_adapted_dark_sight()).is_equal_approx(57.2, 0.02)
	(
		assert_bool(entity.is_concealed())
		. override_failure_message("adjusted eyes still saw nothing past the glow")
		. is_false()
	)


func test_a_lit_torch_means_the_eyes_never_adjust() -> void:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	add_child(torch)
	torch.global_position = Vector2.ZERO
	torch.radius = 150.0
	await _run_for(1.0)

	assert_float(_dark_sight().get_adaptation()).is_equal(0.0)
	assert_float(_controller.get_adapted_dark_sight()).is_equal(0.0)


func test_adjusted_eyes_are_sight_not_light() -> void:
	# A creature notices a player by the lights on them. Standing still to see
	# better must never add one.
	await _run_for(1.0)
	assert_float(_controller.get_adapted_dark_sight()).is_greater(44.0)
	for light in _controller.get_lights():
		assert_float(light.radius).is_less_equal(44.0)


func test_keen_sense_arrives_with_the_fourth_archer_piece() -> void:
	var loadout: Loadout = (_player.get_node("Equipment") as Equipment).get_loadout()
	for piece in ["hood", "jerkin", "bracers"]:
		var armour: ArmourItem = load(ARCHER % piece)
		loadout.equip(int(armour.slot), ItemInstance.new(armour))
	await _run_for(1.0)
	assert_float(_controller.get_adapted_dark_sight()).is_equal_approx(57.2, 0.02)

	var leggings: ArmourItem = load(ARCHER % "leggings")
	loadout.equip(int(leggings.slot), ItemInstance.new(leggings))
	await _run_for(1.0)
	(
		assert_float(_controller.get_adapted_dark_sight())
		. override_failure_message("four archer pieces standing still should see 2.5x the glow")
		. is_equal_approx(110.0, 0.02)
	)
