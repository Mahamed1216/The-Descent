extends GdUnitTestSuite
## Props, pits and stains on a real generated floor.
##
## The template tests prove where dressing may go. These prove what the builder
## makes of it: that a sarcophagus stops a body and a scatter of bones does not,
## and that a pit stops a body while light and sight carry straight across it. A
## pit built like a wall would black out the far side of every room it crossed,
## and nothing but a player looking would notice.
##
## The catacombs have no pits, so one is cut into a copy of a room here. The
## shared template is never touched.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

## Across the middle of the hall, between its lower pillars and clear of both.
const PIT: Rect2 = Rect2(288, 352, 192, 64)

var _config: FloorConfig
var _plan: FloorPlan
var _root: Node2D
var _controller: VisibilityController
var _built: FloorBuilder.Built
var _pit_room: FloorPlan.PlacedRoom


func before_test() -> void:
	RunState.reset()
	RunState.start_run(2468)
	_config = load(CONFIG_PATH) as FloorConfig
	_plan = _generate()
	_pit_room = _cut_pit(_plan)
	var floor: Array = _build(_plan)
	_root = floor[0]
	_controller = floor[1]
	_built = floor[2]


func after_test() -> void:
	RunState.reset()


func _generate() -> FloorPlan:
	var result: FloorGenerator.Result = FloorGenerator.generate(
		_config, DeterministicRng.new(2468), 1, 2468
	)
	assert_bool(result.is_ok()).is_true()
	return result.plan


## Swaps the first hall's template for a copy with a pit in it.
func _cut_pit(plan: FloorPlan) -> FloorPlan.PlacedRoom:
	for room in plan.rooms:
		if room.definition.id == &"catacomb_hall":
			var copy: RoomDefinition = room.definition.duplicate() as RoomDefinition
			copy.pit_rects = [PIT]
			room.definition = copy
			return room
	return null


func _build(plan: FloorPlan) -> Array:
	var controller: VisibilityController = auto_free(VisibilityController.new())
	controller.vision_profile = VisionProfile.new()
	controller.track_explored = false
	add_child(controller)
	var root: Node2D = auto_free(Node2D.new())
	add_child(root)
	var built: FloorBuilder.Built = FloorBuilder.build(plan, _config, root, controller)
	return [root, controller, built]


func _solid_at(point: Vector2) -> Array[Node]:
	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = WallGeometry.WORLD_LAYER
	var hits: Array[Node] = []
	for hit in _root.get_world_2d().direct_space_state.intersect_point(query):
		hits.append(hit["collider"])
	return hits


func _settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


## What the builder makes of [param definition], asked in the order it asks: candles a
## player can light, furniture that holds something, or a plain prop.
static func _kind_of(definition: PropDefinition) -> StringName:
	if definition.lightable:
		return &"lightable"
	if definition.holds_loot():
		return &"container"
	return &"plain"


## Every prop placement on the floor the builder makes into [param kind], and where its
## room is. Plain dressing by default.
func _placements(kind: StringName = &"plain") -> Array[Dictionary]:
	var placements: Array[Dictionary] = []
	for room in _plan.rooms:
		for placement in room.definition.prop_points:
			if _kind_of(placement.definition) != kind:
				continue
			placements.append({"placement": placement, "origin": _plan.cell_origin(room.cell)})
	return placements


# --- Props --------------------------------------------------------------------------


func test_every_placed_prop_is_built_where_its_template_puts_it() -> void:
	var placements: Array[Dictionary] = _placements()
	assert_int(placements.size()).is_greater(0)
	assert_int(_built.props.size()).is_equal(placements.size())
	for index in placements.size():
		var placement: PropPlacement = placements[index]["placement"]
		var sprite: Sprite2D = _built.props[index]
		var region: Rect2i = PropPainter.region_of(placement.definition.id)
		assert_vector(sprite.global_position).is_equal(
			placements[index]["origin"] + placement.position
		)
		assert_that(sprite.region_rect).is_equal(Rect2(region))
		assert_bool(sprite.flip_h).is_equal(placement.flip)
		# Standing on its anchor: the bottom edge of the art is the node's origin.
		assert_float(sprite.offset.y + float(region.size.y)).is_equal(0.0)
		var painted: Texture2D = LitTexture.diffuse_of(sprite.texture)
		assert_str(painted.resource_path).is_equal(FloorBuilder.PROP_ATLAS)
		# Lit through its normal map, like the floor it stands on.
		assert_bool(LitTexture.has_normals(sprite.texture)).is_true()


func test_a_crate_or_a_barrel_is_built_as_a_container_where_its_template_puts_it() -> void:
	# Playtesting found every crate a picture of a crate: nothing opened it and a
	# sword went straight through it.
	var placements: Array[Dictionary] = _placements(&"container")
	assert_int(placements.size()).is_greater(0)
	assert_int(_built.containers.size()).is_equal(placements.size())
	await _settle()
	for index in placements.size():
		var placement: PropPlacement = placements[index]["placement"]
		var crate: LootCrate = _built.containers[index]
		assert_vector(crate.global_position).is_equal(
			placements[index]["origin"] + placement.position
		)
		assert_object(crate.loot_table).is_same(placement.definition.loot_table)
		assert_int(crate.source_id).is_equal(index)
		assert_str(String(crate.drawn_art())).is_equal(String(placement.definition.id))
		# Solid until it is opened, and struck like anything else in the way.
		var centre: Vector2 = placements[index]["origin"] + placement.footprint().get_center()
		assert_array(_solid_at(centre)).contains([crate.get_node("Footprint")])


func test_candles_are_built_to_be_lit_where_their_template_puts_them() -> void:
	# Playtesting found candelabra that were only pictures of candles nobody could light.
	var placements: Array[Dictionary] = _placements(&"lightable")
	assert_int(placements.size()).is_greater(0)
	assert_int(_built.lightables.size()).is_equal(placements.size())
	for index in placements.size():
		var placement: PropPlacement = placements[index]["placement"]
		var candles: LightableProp = _built.lightables[index]
		assert_vector(candles.global_position).is_equal(
			placements[index]["origin"] + placement.position
		)
		# Unlit until a player brings a flame to them.
		assert_bool(candles.is_lit()).is_false()


func test_a_blocking_prop_stops_bodies_and_dressing_does_not() -> void:
	await _settle()
	var blocking: int = 0
	var dressing: int = 0
	var placements: Array[Dictionary] = _placements()
	for index in _built.props.size():
		var entry: Dictionary = placements[index]
		var placement: PropPlacement = entry["placement"]
		var sprite: Sprite2D = _built.props[index]
		if placement.definition.blocks_movement():
			blocking += 1
			var centre: Vector2 = entry["origin"] + placement.footprint().get_center()
			assert_array(_solid_at(centre)).contains([sprite.get_node("Footprint")])
			assert_int(sprite.z_index).is_equal(0)
		else:
			dressing += 1
			assert_object(sprite.get_node_or_null("Footprint")).is_null()
			# Walked over, so drawn under whoever walks over it.
			assert_int(sprite.z_index).is_equal(FloorTiles.LYING_Z)
	assert_int(blocking).is_greater(0)
	assert_int(dressing).is_greater(0)


func test_props_and_pits_hide_nothing_and_cast_no_shadow() -> void:
	# Exactly the segments the walls and the doors have between them, and not one
	# more: nothing a prop or a pit adds is registered with the darkness system.
	# The walls' own count leaves out the faces buried in other walls; a door is
	# whole, because it swings in a gap with stone only at its ends.
	var wall_rects: Array[Rect2] = FloorBuilder._wall_rects(_plan, _config)
	var outline: int = Occlusion.rect_to_segments(Rect2(0, 0, 2, 2)).size()
	var expected: int = WallGeometry.segments_for(wall_rects).size() + outline * _built.doors.size()
	assert_int(_controller.get_segments().size()).is_equal(expected)

	# One light occluder for every wall, and none anywhere under the dressing.
	var loose: int = 0
	for child in _root.get_children():
		if child is LightOccluder2D:
			loose += 1
	assert_int(loose).is_equal(wall_rects.size())
	for sprite in _built.props:
		assert_int(sprite.find_children("*", "LightOccluder2D", true, false).size()).is_equal(0)


# --- Pits --------------------------------------------------------------------------


func test_a_pit_stops_a_body() -> void:
	assert_object(_pit_room).is_not_null()
	await _settle()
	var origin: Vector2 = _plan.cell_origin(_pit_room.cell)
	var hits: Array[Node] = _solid_at(origin + PIT.get_center())
	assert_array(hits).contains([_built.pits])
	# And only the pit: the floor beside it is open.
	assert_array(_solid_at(origin + PIT.position + Vector2(-64, -48))).is_empty()


func test_sight_crosses_a_pit() -> void:
	var origin: Vector2 = _plan.cell_origin(_pit_room.cell)
	var west: Vector2 = origin + Vector2(PIT.position.x - 16.0, PIT.get_center().y)
	var east: Vector2 = origin + Vector2(PIT.end.x + 16.0, PIT.get_center().y)
	assert_bool(Occlusion.has_line_of_sight(west, east, _controller.get_segments())).is_true()
	assert_int(_built.pits.find_children("*", "LightOccluder2D", true, false).size()).is_equal(0)


func test_a_pit_is_drawn_in_place_of_the_floor() -> void:
	var origin: Vector2 = _plan.cell_origin(_pit_room.cell)
	var pits: TileMapLayer = _root.get_node(FloorTiles.PIT_LAYER) as TileMapLayer
	var floor: TileMapLayer = _root.get_node(FloorTiles.FLOOR_LAYER) as TileMapLayer
	var tile: int = _config.tile_size
	var first: Vector2i = Vector2i((origin + PIT.position) / tile)
	var cells: int = int(PIT.size.x / tile) * int(PIT.size.y / tile)
	assert_int(pits.get_used_cells().size()).is_equal(cells)
	assert_that(pits.get_cell_atlas_coords(first)).is_equal(TilePainter.pit_lip_coords())
	assert_that(floor.get_cell_source_id(first)).is_equal(-1)


func test_stained_floors_are_drawn_over_the_slabs() -> void:
	var decals: TileMapLayer = _root.get_node(FloorTiles.DECAL_LAYER) as TileMapLayer
	var floor: TileMapLayer = _root.get_node(FloorTiles.FLOOR_LAYER) as TileMapLayer
	assert_int(decals.get_used_cells().size()).is_greater(0)
	for cell in decals.get_used_cells():
		assert_int(floor.get_cell_source_id(cell)).is_not_equal(-1)
	assert_int(decals.z_index).is_greater(floor.z_index)


# --- Draw order ----------------------------------------------------------------------


func test_the_level_sorts_bodies_and_props_by_where_they_stand() -> void:
	var scene: Node = load(FLOOR_SCENE).instantiate()
	assert_bool((scene as Node2D).y_sort_enabled).is_true()
	assert_bool((scene.get_node("Geometry") as Node2D).y_sort_enabled).is_true()
	scene.free()


func test_things_lying_on_the_floor_draw_under_bodies_and_over_tiles() -> void:
	for path in [
		"res://src/scenes/interactables/trap.tscn",
		"res://src/scenes/items/ground_item.tscn",
		"res://src/scenes/interactables/dungeon_key.tscn",
	]:
		var node: Node2D = load(path).instantiate() as Node2D
		assert_int(node.z_index).override_failure_message(path).is_equal(FloorTiles.LYING_Z)
		node.free()
	assert_int(FloorTiles.LYING_Z).is_greater(FloorTiles.EDGE_Z)
	assert_int(FloorTiles.LYING_Z).is_less(0)


# --- Other biomes ------------------------------------------------------------------


## One room of [param config] with [param id], built the way the chamber captures
## build it: structure, then whatever the room lights.
func _chamber(config_path: String, id: StringName) -> Dictionary:
	var config: FloorConfig = load(config_path) as FloorConfig
	var template: RoomDefinition = null
	for candidate in config.room_templates:
		if candidate.id == id:
			template = candidate
	(
		assert_object(template)
		. override_failure_message("%s has no %s" % [config_path, id])
		. is_not_null()
	)

	var room: FloorPlan.PlacedRoom = FloorPlan.PlacedRoom.new(Vector2i.ZERO)
	room.definition = template
	room.lighting = FloorPlan.Lighting.LIT
	for point in template.light_points:
		room.lights.append(point)

	var plan: FloorPlan = FloorPlan.new()
	plan.cell_size = config.cell_size
	plan.rooms = [room]

	var controller: VisibilityController = auto_free(VisibilityController.new())
	controller.vision_profile = VisionProfile.new()
	controller.track_explored = false
	add_child(controller)
	var root: Node2D = auto_free(Node2D.new())
	add_child(root)
	FloorBuilder.build_structure(plan, config, root, controller)
	var lights: Array[Torch] = FloorBuilder.build_lights(room, config, root)
	return {"config": config, "room": room, "root": root, "lights": lights}


func test_the_alchemy_lab_burns_green_and_the_catacombs_do_not() -> void:
	var lab: Dictionary = _chamber(
		"res://src/resources/dungeon/plague_warrens.tres", &"plague_alchemy_lab"
	)
	var lights: Array[Torch] = lab["lights"]
	assert_int(lights.size()).is_greater(0)
	for light in lights:
		assert_that(light.colour).is_equal(lab["room"].definition.light_colour)
		assert_bool(light.colour.g > light.colour.r).is_true()

	var hall: Dictionary = _chamber(
		"res://src/resources/dungeon/forgotten_catacombs.tres", &"catacomb_hall"
	)
	for light in hall["lights"] as Array[Torch]:
		assert_bool(light.colour.r > light.colour.g).is_true()


func test_a_plank_is_floor_and_the_chasm_beside_it_is_not() -> void:
	var nest: Dictionary = _chamber(
		"res://src/resources/dungeon/spider_abyss.tres", &"abyss_spider_nest"
	)
	var root: Node2D = nest["root"]
	var template: RoomDefinition = nest["room"].definition
	await _settle()

	var query: PhysicsPointQueryParameters2D = PhysicsPointQueryParameters2D.new()
	query.collision_mask = WallGeometry.WORLD_LAYER
	for bridge in template.bridge_rects:
		query.position = bridge.get_center()
		(
			assert_array(root.get_world_2d().direct_space_state.intersect_point(query, 1))
			. override_failure_message("the crossing at %s stops a body" % bridge)
			. is_empty()
		)
	for pit in template.pit_rects:
		query.position = pit.get_center()
		(
			assert_array(root.get_world_2d().direct_space_state.intersect_point(query, 1))
			. override_failure_message("the chasm at %s lets a body walk over it" % pit)
			. is_not_empty()
		)

	# And the planks are drawn where the crossings are.
	var bridges: TileMapLayer = root.get_node(FloorTiles.BRIDGE_LAYER) as TileMapLayer
	assert_int(bridges.get_used_cells().size()).is_greater(0)
	for cell in bridges.get_used_cells():
		assert_int(bridges.get_cell_atlas_coords(cell).y).is_equal(TilePainter.PIT_ROW)
