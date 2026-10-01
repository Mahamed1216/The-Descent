extends GdUnitTestSuite
## Which face of which wall a thing hangs on: the one it was placed against, the one the
## camera sees when two are as near, and never the seam between two pieces of one wall.


func test_a_banner_on_a_wall_s_south_face_hangs_on_it_facing_the_room() -> void:
	# As the armoury hangs its banners: on the foot of the wall block above them.
	var walls: Array[Rect2] = [Rect2(192, 64, 128, 64)]
	var face: Array = WallFaces.nearest(walls, Vector2(224, 128))
	assert_vector(face[0]).is_equal(Vector2(224, 128))
	assert_vector(face[1]).is_equal(Vector2.DOWN)


func test_a_sconce_half_a_metre_off_a_side_wall_hangs_on_that_wall() -> void:
	var walls: Array[Rect2] = [Rect2(0, 192, 288, 160)]
	var face: Array = WallFaces.nearest(walls, Vector2(304, 272))
	assert_vector(face[0]).is_equal(Vector2(288, 272))
	assert_vector(face[1]).is_equal(Vector2.RIGHT)


func test_in_a_corner_a_thing_hangs_on_the_face_the_camera_sees() -> void:
	# The flooded gallery's sconces stand as near a wall to the north as to one to the east.
	var walls: Array[Rect2] = [Rect2(256, 0, 32, 128), Rect2(288, 0, 192, 192)]
	var face: Array = WallFaces.nearest(walls, Vector2(272, 144))
	assert_vector(face[1]).is_equal(Vector2.DOWN)
	assert_vector(face[0]).is_equal(Vector2(272, 128))


func test_the_seam_between_two_pieces_of_one_wall_is_not_a_face() -> void:
	var walls: Array[Rect2] = [Rect2(0, 0, 50, 100), Rect2(50, 0, 50, 100)]
	assert_array(WallFaces.nearest(walls, Vector2(48, 50))).is_empty()


func test_nothing_hangs_on_a_wall_out_of_reach() -> void:
	var walls: Array[Rect2] = [Rect2(0, 0, 64, 64)]
	assert_array(WallFaces.nearest(walls, Vector2(32, 64 + WallFaces.REACH + 10))).is_empty()
