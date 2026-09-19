extends GdUnitTestSuite
## Planked crossings over a chasm, and the stains a biome leaves on its floor.
##
## A bridge is floor: a body walks it, it is drawn in planks instead of slabs, and
## the chasm is authored around it. What it must never be is a pit with a picture
## of a bridge on it.

const TILE: int = 16


## One room, 384 by 288, with 32 pixel walls and no doors.
func _room() -> Dictionary:
	var walls: Array[Rect2] = RoomGeometry.perimeter_walls(
		RoomSide.NONE, Vector2i(384, 288), 32, 64
	)
	var floors: Array[Rect2] = [RoomGeometry.interior(Vector2i(384, 288), 32)]
	return {"walls": walls, "floors": floors}


func _bridged(bridges: Array[Rect2], pits: Array[Rect2] = []) -> TileLayout.Layout:
	var room: Dictionary = _room()
	return TileLayout.build(room["walls"], room["floors"], 3, TILE, pits, [], bridges)


func test_a_bridge_is_planked_across_the_way_it_is_walked() -> void:
	# A crossing wider than it is tall is walked east to west, so its boards are
	# laid the other way and its rails run along the top and bottom.
	var layout: TileLayout.Layout = _bridged([Rect2(96, 112, 128, 48)])
	assert_that(layout.bridges[Vector2i(8, 7)]).is_equal(
		TilePainter.plank_coords(true, TilePainter.PLANK_RAIL_LOW)
	)
	assert_that(layout.bridges[Vector2i(8, 8)]).is_equal(
		TilePainter.plank_coords(true, TilePainter.PLANK_PLAIN)
	)
	assert_that(layout.bridges[Vector2i(8, 9)]).is_equal(
		TilePainter.plank_coords(true, TilePainter.PLANK_RAIL_HIGH)
	)
	assert_int(layout.bridges.size()).is_equal(24)


func test_a_bridge_the_other_way_round_is_railed_down_its_sides() -> void:
	var layout: TileLayout.Layout = _bridged([Rect2(160, 64, 48, 128)])
	assert_that(layout.bridges[Vector2i(10, 6)]).is_equal(
		TilePainter.plank_coords(false, TilePainter.PLANK_RAIL_LOW)
	)
	assert_that(layout.bridges[Vector2i(11, 6)]).is_equal(
		TilePainter.plank_coords(false, TilePainter.PLANK_PLAIN)
	)
	assert_that(layout.bridges[Vector2i(12, 6)]).is_equal(
		TilePainter.plank_coords(false, TilePainter.PLANK_RAIL_HIGH)
	)


func test_planks_replace_the_floor_and_hold_no_stain() -> void:
	var room: Dictionary = _room()
	var bridges: Array[Rect2] = [Rect2(96, 112, 128, 48)]
	var areas: Array[TileLayout.DecalArea] = [
		TileLayout.DecalArea.new(Rect2(Vector2.ZERO, Vector2(384, 288)), 0.5)
	]
	var layout: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 3, TILE, [], areas, bridges
	)
	for cell: Vector2i in layout.bridges.keys():
		assert_bool(layout.floor.has(cell)).is_false()
		assert_bool(layout.decals.has(cell)).is_false()


func test_a_pit_under_a_bridge_is_planked_over_and_the_pit_beside_it_keeps_its_lip() -> void:
	# A chasm is authored around its crossings, but a pit that overlaps one must
	# still come out as floor a body can walk: the planks win.
	var bridges: Array[Rect2] = [Rect2(160, 64, 48, 128)]
	var pits: Array[Rect2] = [Rect2(96, 64, 128, 64)]
	var layout: TileLayout.Layout = _bridged(bridges, pits)
	assert_bool(layout.bridges.has(Vector2i(10, 4))).is_true()
	assert_bool(layout.pits.has(Vector2i(10, 4))).is_false()
	assert_that(layout.pits[Vector2i(6, 4)]).is_equal(TilePainter.pit_lip_coords())
	assert_that(layout.pits[Vector2i(6, 5)]).is_equal(TilePainter.pit_coords())


func test_slime_rooms_run_with_slime_rather_than_grime() -> void:
	var room: Dictionary = _room()
	var areas: Array[TileLayout.DecalArea] = [
		TileLayout.DecalArea.new(
			RoomGeometry.interior(Vector2i(384, 288), 32), 0.5, TileLayout.Stains.SLIME_AND_BLOOD
		)
	]
	var layout: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 4, TILE, [], areas
	)
	var slime: int = 0
	var blood: int = 0
	for coords: Vector2i in layout.decals.values():
		if coords.x >= TilePainter.SLIME:
			slime += 1
		elif coords.x < TilePainter.DECAL + TilePainter.BLOOD_VARIANTS:
			blood += 1
		else:
			assert_bool(false).override_failure_message("grime in a slime room").is_true()
	assert_float(float(slime) / float(slime + blood)).is_between(0.5, 0.7)
