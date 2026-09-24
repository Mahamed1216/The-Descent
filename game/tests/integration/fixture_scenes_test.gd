extends GdUnitTestSuite
## What each fixture in the world shows, and when.
##
## The painter proves the art exists; these prove the scenes ask for the right
## piece of it. Most of them are about a thing whose state a player reads at a
## glance across a dark room: a brazier that is out, an urn already searched, a
## trap already sprung, a gate that is no longer a way out.
##
## The rule underneath all of them is the darkness rule. Nothing here may promise
## light that is not burning, and nothing may be drawn in a way that escapes the
## dark: no fixture gets a material that ignores lighting, and none gets a canvas
## layer of its own.

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SCONCE_SCENE: String = "res://src/scenes/vision/wall_sconce.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const URN_SCENE: String = "res://src/scenes/interactables/loot_urn.tscn"
const TRAP_SCENE: String = "res://src/scenes/interactables/trap.tscn"
const GATE_SCENE: String = "res://src/scenes/interactables/extraction_point.tscn"
const KEY_SCENE: String = "res://src/scenes/interactables/dungeon_key.tscn"
const STAIRS_SCENE: String = "res://src/scenes/interactables/descent_point.tscn"
const GROUND_SCENE: String = "res://src/scenes/items/ground_item.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(606)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _spawn(path: String) -> Node:
	var node: Node = auto_free(load(path).instantiate())
	_root.add_child(node)
	return node


# --- Fire -----------------------------------------------------------------------


func test_a_brazier_shows_its_fire_only_while_it_burns() -> void:
	var brazier: Torch = _spawn(TORCH_SCENE)
	brazier.fixture = &"brazier"

	assert_array(brazier.drawn_fixtures()).contains_exactly([&"brazier", &"brazier_flame"])
	brazier.lit = false
	(
		assert_array(brazier.drawn_fixtures())
		. override_failure_message("a dead brazier still shows a flame")
		. contains_exactly([&"brazier"])
	)
	brazier.lit = true
	assert_array(brazier.drawn_fixtures()).contains_exactly([&"brazier", &"brazier_flame"])


func test_a_sconce_carries_its_bracket_and_its_own_flame() -> void:
	var sconce: WallSconce = _spawn(SCONCE_SCENE)
	assert_array(sconce.drawn_fixtures()).contains_exactly([&"sconce", &"sconce_flame"])
	sconce.lit = false
	assert_array(sconce.drawn_fixtures()).contains_exactly([&"sconce"])


func test_a_carried_torch_draws_its_flame_and_nothing_to_hold_it() -> void:
	# This test used to assert the opposite, on the belief that a carried flame
	# belonged to the character sprite. No sprite ever drew one, so the light in
	# the player's hand was the only light in the game with nothing to look at:
	# putting it out changed how much of the room could be seen and altered
	# nothing on the character, which reads as the room going dark, not your
	# torch. It still draws no brazier - one would stand wherever the player
	# walked.
	var carried: Torch = _spawn(TORCH_SCENE)
	assert_array(carried.drawn_fixtures()).contains_exactly([&"sconce_flame"])

	carried.lit = false
	assert_array(carried.drawn_fixtures()).is_empty()


func test_a_floor_stands_its_lights_in_braziers() -> void:
	var config: FloorConfig = load("res://src/resources/dungeon/forgotten_catacombs.tres")
	var plan: FloorPlan = FloorGenerator.generate(config, DeterministicRng.new(31), 1, 31).plan
	var controller: VisibilityController = auto_free(VisibilityController.new())
	controller.vision_profile = VisionProfile.new()
	controller.track_explored = false
	add_child(controller)
	var built: FloorBuilder.Built = FloorBuilder.build(plan, config, _root, controller)

	assert_int(built.torches.size()).is_greater(0)
	for light in built.torches:
		assert_str(String(light.fixture)).is_not_empty()
		assert_array(light.drawn_fixtures()).contains([light.fixture])


# --- Doors, urns, plates and gates ------------------------------------------------


func test_a_door_shows_whether_it_is_shut_and_whether_it_is_locked() -> void:
	var door: Door = _spawn(DOOR_SCENE)
	door.side = RoomSide.Side.NORTH
	door.closed = true
	door.locked = true
	assert_array(door.drawn_fixtures()).contains_exactly([&"door_shut_h", &"lock"])

	door.locked = false
	assert_array(door.drawn_fixtures()).contains_exactly([&"door_shut_h"])

	door.closed = false
	assert_array(door.drawn_fixtures()).contains_exactly([&"door_open_h"])

	# A door in a side wall is the same door turned through a right angle.
	door.side = RoomSide.Side.EAST
	door.closed = true
	assert_array(door.drawn_fixtures()).contains_exactly([&"door_shut_v"])


func test_a_searched_urn_stays_visibly_searched() -> void:
	var urn: LootUrn = _spawn(URN_SCENE)
	urn.loot_table = LootTable.new()
	assert_array(urn.drawn_fixtures()).contains_exactly([&"urn"])

	urn.interact(_spawn(PLAYER_SCENE))
	assert_array(urn.drawn_fixtures()).contains_exactly([&"urn_spent"])


func test_a_sprung_trap_stays_visibly_sprung() -> void:
	var trap: Trap = _spawn(TRAP_SCENE)
	assert_array(trap.drawn_fixtures()).contains_exactly([&"trap_armed"])

	trap.spring(_spawn(PLAYER_SCENE))
	assert_bool(trap.is_armed()).is_false()
	assert_array(trap.drawn_fixtures()).contains_exactly([&"trap_spent"])


func test_the_gate_shows_its_veil_only_while_it_is_a_way_out() -> void:
	var gate: ExtractionPoint = _spawn(GATE_SCENE)
	gate.open = true
	assert_array(gate.drawn_fixtures()).contains_exactly([&"portal", &"portal_veil"])

	gate.open = false
	(
		assert_array(gate.drawn_fixtures())
		. override_failure_message("a spent gate still shows a way out")
		. contains_exactly([&"portal"])
	)


# --- Nothing escapes the dark ------------------------------------------------------


func test_no_fixture_is_drawn_in_a_way_that_escapes_the_darkness() -> void:
	# An unshaded material or a canvas layer of its own would let a lit brazier
	# shine out of a room the player cannot see into, which is the one thing the
	# whole darkness system exists to prevent.
	for path in [
		TORCH_SCENE,
		SCONCE_SCENE,
		DOOR_SCENE,
		URN_SCENE,
		TRAP_SCENE,
		GATE_SCENE,
		KEY_SCENE,
		STAIRS_SCENE,
		GROUND_SCENE
	]:
		var node: Node = _spawn(path)
		for item in node.find_children("*", "CanvasItem", true, false):
			var canvas: CanvasItem = item as CanvasItem
			(
				assert_object(canvas.material)
				. override_failure_message("%s draws with its own material" % path)
				. is_null()
			)
			(
				assert_int(canvas.z_index)
				. override_failure_message("%s draws over the shadow overlay" % path)
				. is_less(_overlay_layer())
			)
		assert_int(node.find_children("*", "CanvasLayer", true, false).size()).is_equal(0)


## The z the shadow overlay draws at. Nothing a fixture draws may reach it.
func _overlay_layer() -> int:
	return (load("res://src/scenes/vision/shadow_overlay.gd") as GDScript).DRAW_LAYER
