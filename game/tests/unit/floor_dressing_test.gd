extends GdUnitTestSuite
## Blood, grime and bones on a floor: laid from the seed, only ever on open floor, and
## more of it in the rooms their templates say are bloodier.

const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"


func _plan(seed_value: int) -> FloorPlan:
	return (
		FloorGenerator
		. generate(load(CONFIG) as FloorConfig, DeterministicRng.new(seed_value), 1, seed_value)
		. plan
	)


func _dress(plan: FloorPlan) -> FloorDressing:
	var config: FloorConfig = load(CONFIG)
	return FloorDressing.lay(plan, config, FloorBuilder.shape_of(plan, config))


func test_the_same_seed_dresses_the_same_floor() -> void:
	var first: FloorDressing = _dress(_plan(2468))
	var again: FloorDressing = _dress(_plan(2468))
	assert_int(again.stains.size()).is_equal(first.stains.size())
	assert_int(again.remains.size()).is_equal(first.remains.size())
	for index in first.stains.size():
		assert_vector(again.stains[index].position).is_equal(first.stains[index].position)
		assert_int(again.stains[index].cell).is_equal(first.stains[index].cell)
	for index in first.remains.size():
		assert_str(String(again.remains[index].kind)).is_equal(String(first.remains[index].kind))


func test_every_stain_and_body_lies_on_open_floor() -> void:
	var plan: FloorPlan = _plan(1234)
	var config: FloorConfig = load(CONFIG)
	var shape: FloorShape = FloorBuilder.shape_of(plan, config)
	var dressing: FloorDressing = FloorDressing.lay(plan, config, shape)
	var grid: GroundGrid = GroundGrid.new(shape)
	assert_int(dressing.stains.size()).is_greater(0)
	for stain in dressing.stains:
		var reach: float = stain.size * 0.35 * WorldSpace.PIXELS_PER_METRE
		assert_bool(FloorDressing.is_open_floor(grid, stain.position, reach)).is_true()
	for body in dressing.remains:
		assert_bool(FloorDressing.is_open_floor(grid, body.position, 0.0)).is_true()
		assert_bool(PropPainter.LAYOUT.has(body.kind)).is_true()


func test_a_bloodier_room_is_bloodier() -> void:
	# Two rooms the same size, one clean and one a slaughterhouse.
	var config: FloorConfig = load(CONFIG)
	var clean: int = 0
	var bloody: int = 0
	for seed_value in 30:
		var plan: FloorPlan = _plan(seed_value + 1)
		var dressing: FloorDressing = FloorDressing.new()
		var shape: FloorShape = FloorBuilder.shape_of(plan, config)
		var grid: GroundGrid = GroundGrid.new(shape)
		var room: FloorPlan.PlacedRoom = plan.rooms[0]
		var interior: Rect2 = RoomGeometry.interior(plan.cell_size, config.wall_thickness)
		interior.position += plan.cell_origin(room.cell)
		var quiet: RoomDefinition = room.definition.duplicate()
		quiet.decal_density = 0.0
		var slaughter: RoomDefinition = room.definition.duplicate()
		slaughter.decal_density = 0.3
		dressing._dress(quiet, interior, grid, DeterministicRng.new(seed_value))
		clean += dressing.stains.size()
		dressing.stains.clear()
		dressing._dress(slaughter, interior, grid, DeterministicRng.new(seed_value))
		bloody += dressing.stains.size()
	assert_int(bloody).is_greater(clean)


func test_stains_come_from_cells_that_exist_and_blood_is_wet_grime_is_not() -> void:
	var dressing: FloorDressing = _dress(_plan(777))
	for stain in dressing.stains:
		assert_int(stain.cell).is_between(0, DecalPainter.SHAPES.size() - 1)
		if DecalPainter.SHAPES[stain.cell] == DecalPainter.Shape.GRIME:
			assert_float(stain.wetness).is_less(0.1)
		assert_float(stain.strength).is_between(0.0, 1.0)
