extends GdUnitTestSuite
## Verifies that a generated plan becomes a playable floor.
##
## The unit tests prove the plan is sound. These prove the builder honours it:
## that the locked door in the plan is a locked door in the scene, that its key
## opens it, and that extraction ends the run.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"

var _controller: VisibilityController
var _root: Node2D
var _plan: FloorPlan
var _built: FloorBuilder.Built


func before_test() -> void:
	RunState.reset()
	RunState.start_run(2468)

	_controller = auto_free(VisibilityController.new())
	_controller.vision_profile = VisionProfile.new()
	_controller.track_explored = false
	add_child(_controller)

	_root = auto_free(Node2D.new())
	add_child(_root)

	var config: FloorConfig = load(CONFIG_PATH) as FloorConfig
	var result: FloorGenerator.Result = FloorGenerator.generate(
		config, RunState.rng_for("dungeon"), 1, RunState.run_seed
	)
	(
		assert_bool(result.is_ok())
		. override_failure_message("generation failed: %s" % ", ".join(result.problems))
		. is_true()
	)

	_plan = result.plan
	_built = FloorBuilder.build(_plan, config, _root, _controller)


func after_test() -> void:
	RunState.reset()


func test_every_planned_door_is_built() -> void:
	assert_int(_built.doors.size()).is_equal(_plan.doors.size())


func test_doors_start_shut() -> void:
	# A floor of open doorways would give away its shape the moment a torch
	# reached any of them.
	for door in _built.doors:
		assert_bool(door.closed).is_true()


func test_every_planned_trap_is_built_and_armed() -> void:
	assert_int(_built.traps.size()).is_equal(_plan.trap_count())
	for trap in _built.traps:
		assert_bool(trap.is_armed()).is_true()


func test_every_planned_container_is_built_and_holds_a_table() -> void:
	# Loot that nothing had to die for, which is what makes exploring a floor
	# worth something on its own.
	assert_int(_built.urns.size()).is_equal(_plan.container_count())
	assert_int(_built.urns.size()).is_greater(0)
	for urn in _built.urns:
		(
			assert_object(urn.loot_table)
			. override_failure_message("an urn was built with nothing in it to find")
			. is_not_null()
		)
		assert_bool(urn.is_searched()).is_false()


func test_containers_are_never_placed_inside_a_wall() -> void:
	# The authored loot points sit in five templates by hand, which is exactly
	# where a typo puts an urn inside a pillar and nothing says a word.
	var problems: String = "\n".join(FloorValidator.check_spawns(_plan, load(CONFIG_PATH)))
	assert_str(problems).not_contains("container")


func test_the_extraction_point_stands_where_the_plan_says() -> void:
	assert_object(_built.extraction).is_not_null()
	assert_vector(_built.extraction.global_position).is_equal(_plan.extraction_position)


func test_walls_are_registered_with_the_visibility_system() -> void:
	# Without this a generated floor would be fully visible, whatever the
	# darkness system does.
	assert_int(_controller.get_segments().size()).is_greater(100)


func test_the_floor_is_drawn_with_the_painted_tileset() -> void:
	for label in [
		FloorTiles.FLOOR_LAYER, FloorTiles.FACE_LAYER, FloorTiles.TOP_LAYER, FloorTiles.EDGE_LAYER
	]:
		var layer: TileMapLayer = _root.get_node_or_null(NodePath(label)) as TileMapLayer
		assert_object(layer).override_failure_message("no %s layer" % label).is_not_null()
		assert_int(layer.get_used_cells().size()).is_greater(0)
	# The flat rectangles are gone, not hidden under the tiles.
	assert_object(_root.get_node_or_null("FloorVisual")).is_null()


func test_wall_tops_stay_cold_under_torchlight() -> void:
	# Faces take a torch's colour and the tops of walls do not. Losing the shader
	# would still draw every tile and pass every other test.
	var tops: TileMapLayer = _root.get_node(FloorTiles.TOP_LAYER) as TileMapLayer
	var material: ShaderMaterial = tops.material as ShaderMaterial
	assert_object(material).is_not_null()
	assert_str(material.shader.resource_path).is_equal(FloorTiles.WALL_TOP_SHADER)
	assert_object(_root.get_node(FloorTiles.FACE_LAYER).material).is_null()


func test_a_locked_door_refuses_until_the_key_is_carried() -> void:
	var locked: Door = null
	for door in _built.doors:
		if door.locked:
			locked = door
			break
	if locked == null:
		# Not every seed locks a door; this seed does, but do not assume it.
		return

	assert_bool(locked.can_unlock()).is_false()
	locked.interact(null)
	(
		assert_bool(locked.closed)
		. override_failure_message("a locked door opened without its key")
		. is_true()
	)

	RunState.grant_key(locked.key_id)
	assert_bool(locked.can_unlock()).is_true()
	locked.interact(null)
	assert_bool(locked.closed).is_false()


func test_every_key_is_built_and_grants_its_own_key_on_use() -> void:
	# One key per locked door, each opening only its own, so four locks are four
	# errands rather than one key that opens everything.
	assert_int(_built.keys.size()).is_equal(_plan.keys.size())
	for index in _plan.keys.size():
		var id: StringName = _plan.keys[index].id
		assert_bool(RunState.has_key(id)).is_false()
		_built.keys[index].interact(null)
		assert_bool(RunState.has_key(id)).is_true()


func test_a_key_cannot_be_taken_twice() -> void:
	if _built.keys.is_empty():
		return
	var key: DungeonKey = _built.keys[0]
	assert_bool(key.can_interact(null)).is_true()
	key.interact(null)
	assert_bool(key.can_interact(null)).is_false()


func test_extraction_ends_the_run_as_extracted() -> void:
	assert_int(RunState.phase).is_equal(RunState.Phase.IN_RUN)

	_built.extraction.interact(null)

	assert_int(RunState.phase).is_equal(RunState.Phase.ENDED)
	assert_bool(RunState.extracted).is_true()


func test_a_gate_cannot_extract_the_same_run_twice() -> void:
	# The roadmap makes "duplicate extraction cannot duplicate items" a Phase 6
	# acceptance criterion, and Phase 6 will hang the stash commit on this
	# signal. A gate that answers a second press is where that duplication comes
	# from, so it is closed before anything is built on top of it.
	var payouts: Array[Node] = []
	_built.extraction.extracted.connect(func(actor: Node) -> void: payouts.append(actor))

	assert_bool(_built.extraction.interact(null)).is_true()
	assert_bool(_built.extraction.can_interact(null)).is_false()
	assert_bool(_built.extraction.interact(null)).is_false()

	(
		assert_int(payouts.size())
		. override_failure_message("the gate paid out twice, which is a duplicated extraction")
		. is_equal(1)
	)


func test_a_trap_springs_once_and_costs_health_and_stamina() -> void:
	if _built.traps.is_empty():
		return

	var player: Player = auto_free(load("res://src/scenes/player/player.tscn").instantiate())
	add_child(player)
	await get_tree().process_frame

	var trap: Trap = _built.traps[0]
	var before: float = player.get_stamina().get_current()

	trap.spring(player)
	assert_bool(trap.is_armed()).is_false()
	assert_float(player.get_stamina().get_current()).is_less(before)

	# A hazard that only cost the sprint you were saving could be walked over and
	# forgotten, which would make concealing it in the dark pointless.
	(
		assert_float(player.get_combatant().get_health().get_ratio())
		. override_failure_message("a sprung trap took no health at all")
		. is_less(1.0)
	)

	# A sprung trap is spent, not a permanent stamina drain.
	var after: float = player.get_stamina().get_current()
	trap.spring(player)
	assert_float(player.get_stamina().get_current()).is_equal_approx(after, 0.001)


func test_keys_do_not_survive_the_end_of_a_run() -> void:
	# A key carried out through extraction and reused would break every locked
	# route on every later floor.
	if _plan.keys.is_empty():
		return
	var id: StringName = _plan.keys[0].id
	RunState.grant_key(id)
	assert_bool(RunState.has_key(id)).is_true()

	RunState.start_run(999)
	assert_bool(RunState.has_key(id)).is_false()


func test_the_same_seed_rebuilds_the_same_floor() -> void:
	var config: FloorConfig = load(CONFIG_PATH) as FloorConfig
	RunState.reset()
	RunState.start_run(2468)

	var again: FloorPlan = (
		FloorGenerator.generate(config, RunState.rng_for("dungeon"), 1, RunState.run_seed).plan
	)

	assert_int(again.rooms.size()).is_equal(_plan.rooms.size())
	assert_vector(again.extraction_position).is_equal(_plan.extraction_position)
	for index in _plan.rooms.size():
		assert_vector(again.rooms[index].cell).is_equal(_plan.rooms[index].cell)


func test_a_shut_door_blocks_sight_where_it_stands() -> void:
	# The door's sight line segments must be in the doorway, not wherever the node
	# happened to be when it entered the tree. A sight line straight through the
	# middle of the panel, from one room's side to the other's, must be blocked.
	var segments: PackedVector2Array = _controller.get_segments()
	for door in _built.doors:
		var centre: Vector2 = door.global_position + door.panel.get_center()
		var across: Vector2 = Vector2(door.panel.size.x, 0.0)
		if door.side == RoomSide.Side.NORTH or door.side == RoomSide.Side.SOUTH:
			across = Vector2(0.0, door.panel.size.y)
		(
			assert_bool(Occlusion.has_line_of_sight(centre - across, centre + across, segments))
			. override_failure_message("%s at %s lets sight through" % [door.name, centre])
			. is_false()
		)
