extends GdUnitTestSuite
## The surfaces of the 3D floor are painted, not drawn by hand, so the painting is held to
## the same promises as the rest of the art: one seed, one picture, the size it says, and
## a relief a light reads the right way up.


func test_the_same_seed_paints_the_same_iron() -> void:
	var first: MaterialPainter.Painted = MaterialPainter.paint(&"iron", 7)
	var again: MaterialPainter.Painted = MaterialPainter.paint(&"iron", 7)
	assert_bool(first.albedo.get_data() == again.albedo.get_data()).is_true()
	assert_bool(first.normal.get_data() == again.normal.get_data()).is_true()
	var other: MaterialPainter.Painted = MaterialPainter.paint(&"iron", 8)
	assert_bool(first.albedo.get_data() == other.albedo.get_data()).is_false()


func test_each_texture_is_the_size_its_material_says() -> void:
	var painted: MaterialPainter.Painted = MaterialPainter.paint(&"planks", 1)
	var size: int = MaterialPainter.SIZES[&"planks"]
	for image: Image in [painted.albedo, painted.normal, painted.roughness]:
		assert_vector(Vector2(image.get_size())).is_equal(Vector2(size, size))


func test_level_ground_faces_straight_out() -> void:
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(16)
	var normals: Image = MaterialPainter.normal_map(heights, 4, 0.01)
	for y in 4:
		for x in 4:
			var colour: Color = normals.get_pixel(x, y)
			assert_float(colour.r).is_equal_approx(0.5, 0.01)
			assert_float(colour.g).is_equal_approx(0.5, 0.01)
			assert_float(colour.b).is_equal_approx(1.0, 0.01)


func test_ground_rising_towards_the_top_of_the_texture_faces_down_it() -> void:
	# Ground rising towards the top of the image faces the bottom, as a hillside rising
	# north faces south, and Godot reads a face turned towards the bottom as green below
	# half. Painted the other way round, every bevel would catch light from the wrong side.
	var size: int = 8
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(size * size)
	for y in size:
		for x in size:
			heights[y * size + x] = float(size - y) * 0.01
	var normals: Image = MaterialPainter.normal_map(heights, size, 0.01)
	# Away from the wrapped edge, where the slope runs straight.
	var colour: Color = normals.get_pixel(4, 4)
	assert_float(colour.g).is_less(0.5)


func test_every_material_has_a_size_and_a_scale() -> void:
	for kind: StringName in MaterialPainter.METRES.keys():
		assert_bool(MaterialPainter.SIZES.has(kind)).is_true()
		assert_float(float(MaterialPainter.METRES[kind])).is_greater(0.0)
