extends GdUnitTestSuite
## Proves darkness hides things from your hands as well as your eyes.
##
## Concealment hides the node, which stops it being drawn. It never stopped the
## interaction sensor finding it, so an urn in an unlit room could be searched
## blind, and the prompt named the item before it was taken. That is information
## coming out of a room the player cannot see into, which is the one rule the
## project is not allowed to bend.
##
## The same gap let a player reach through a wall: the interaction range is 44px
## and a wall is 32px thick, so anything just beyond one was in reach.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const URN_SCENE: String = "res://src/scenes/interactables/loot_urn.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"

var _controller: VisibilityController
var _root: Node2D
var _player: Player


func before_test() -> void:
	RunState.reset()
	RunState.start_run(4004)

	_controller = auto_free(VisibilityController.new())
	var profile: VisionProfile = VisionProfile.new()
	profile.view_distance = 960.0
	profile.dark_vision_radius = 0.0
	profile.personal_glow_radius = 0.0
	_controller.vision_profile = profile
	_controller.track_explored = false
	add_child(_controller)

	_root = auto_free(Node2D.new())
	add_child(_root)

	_player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(_player)
	_player.global_position = Vector2.ZERO
	_player.input_enabled = false
	# No torch is attached, so these tests decide the lighting entirely. A level
	# hands the player one; a bare player scene carries none.
	_controller.set_viewer(_player)


func after_test() -> void:
	RunState.reset()


func _settle() -> void:
	for i in 4:
		await get_tree().process_frame


## An urn just in front of the player, who faces south by default.
func _urn(offset: Vector2 = Vector2(0.0, 28.0)) -> LootUrn:
	var urn: LootUrn = auto_free(load(URN_SCENE).instantiate())
	_root.add_child(urn)
	urn.global_position = _player.global_position + offset
	return urn


func _light(at: Vector2, radius: float = 240.0) -> Torch:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	torch.global_position = at
	torch.radius = radius
	torch.lit = true
	return torch


func test_a_lit_urn_is_reachable() -> void:
	# The control. Every refusal below is meaningless if nothing is ever
	# reachable in the first place.
	var urn: LootUrn = _urn()
	_light(Vector2.ZERO)
	await _settle()

	assert_bool(urn.is_visible_in_tree()).is_true()
	(
		assert_object(_player.get_interaction_target())
		. override_failure_message("a lit urn at arm's length could not be reached at all")
		. is_same(urn)
	)


func test_an_urn_in_the_dark_cannot_be_searched_blind() -> void:
	var urn: LootUrn = _urn()
	await _settle()

	(
		assert_bool(urn.is_visible_in_tree())
		. override_failure_message("the urn was never concealed, so this proves nothing")
		. is_false()
	)
	(
		assert_object(_player.get_interaction_target())
		. override_failure_message("an invisible urn was offered as an interaction target")
		. is_null()
	)


func test_the_prompt_never_names_something_that_cannot_be_seen() -> void:
	# The leak is not only the loot. The prompt reads "Search urn" on a node the
	# player has no way of knowing is there.
	var seen: Array[Node] = []
	_player.interaction_target_changed.connect(func(node: Node) -> void: seen.append(node))

	_urn()
	await _settle()

	(
		assert_array(seen)
		. override_failure_message(
			"a concealed urn announced itself through the interaction prompt"
		)
		. is_empty()
	)


func test_light_arriving_makes_it_reachable_again() -> void:
	# Concealment is a live state, not a decision taken once when it spawned.
	var urn: LootUrn = _urn()
	await _settle()
	assert_object(_player.get_interaction_target()).is_null()

	_light(Vector2.ZERO)
	await _settle()

	(
		assert_object(_player.get_interaction_target())
		. override_failure_message("bringing a light did not make the urn reachable")
		. is_same(urn)
	)
