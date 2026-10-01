class_name ModelMeshes
extends RefCounted
## The solid shapes the 3D picture's furniture is built from: boxes, and shapes turned on a
## lathe, gathered by what each is made of into one mesh with a surface for each finish.
##
## Nothing here knows what a crate or an urn is; [PropModels] says that. This only makes the
## shapes, placed by a transform each, with texture coordinates in metres so a plank or a
## stone is the same size on a barrel as on a door, and with every triangle's front facing
## out. Godot draws the clockwise side of a triangle as its front, and rather than trusting
## each shape to list its corners in the right order, every triangle is put in order against
## the way its surface faces, so no face of any model can end up facing in.

## Two profile edges meeting at less than this many degrees are shaded as one curve; at
## more, as a corner.
const SMOOTH_ANGLE: float = 35.0

## How many sides a turned shape has unless it says otherwise.
const SEGMENTS: int = 16


## A model being built.
class Builder:
	extends RefCounted

	var _tools: Dictionary = {}
	var _parts: Array[Array] = []

	## A box [param size] metres across, centred on [param place]'s origin and turned with it,
	## finished in [param finish] and tinted [param tint].
	func box(
		finish: StringName, size: Vector3, place: Transform3D, tint: Color = Color.WHITE
	) -> void:
		var tool: SurfaceTool = _tool(finish, tint)
		var half: Vector3 = size * 0.5
		for axis in 3:
			for side in [-1.0, 1.0]:
				var normal: Vector3 = Vector3.ZERO
				normal[axis] = side
				var across: int = (axis + 1) % 3
				var up: int = (axis + 2) % 3
				var corners: Array[Vector3] = []
				for corner: Vector2 in [
					Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)
				]:
					var point: Vector3 = Vector3.ZERO
					point[axis] = side * half[axis]
					point[across] = corner.x * half[across]
					point[up] = corner.y * half[up]
					corners.append(point)
				_box_face(tool, corners, normal, place)

	## A shape turned round [param place]'s up axis from [param profile]: each point a radius
	## and a height in metres, from the bottom of the shape to its top.
	##
	## Which side of the profile is the outside follows the way it is drawn: walking along
	## it, the surface faces to the right of the way it goes, so a profile climbing an outside
	## wall faces out, one running in across the top faces up, and one coming back down an
	## inside wall faces in towards the middle. A point on the axis closes the shape there.
	func lathe(
		finish: StringName,
		profile: PackedVector2Array,
		place: Transform3D,
		segments: int = SEGMENTS,
		tint: Color = Color.WHITE
	) -> void:
		if profile.size() < 2 or segments < 3:
			return
		var tool: SurfaceTool = _tool(finish, tint)
		var widest: float = 0.0
		for point in profile:
			widest = maxf(widest, point.x)
		var along: PackedFloat32Array = ModelMeshes.lengths_along(profile)
		for edge in profile.size() - 1:
			var from: Vector2 = profile[edge]
			var to: Vector2 = profile[edge + 1]
			if from.is_equal_approx(to):
				continue
			var start_normal: Vector2 = ModelMeshes.profile_normal(profile, edge, true)
			var end_normal: Vector2 = ModelMeshes.profile_normal(profile, edge, false)
			for step in segments:
				var turn_a: float = TAU * float(step) / float(segments)
				var turn_b: float = TAU * float(step + 1) / float(segments)
				var points: Array[Vector3] = [
					ModelMeshes.turned(from, turn_a),
					ModelMeshes.turned(from, turn_b),
					ModelMeshes.turned(to, turn_b),
					ModelMeshes.turned(to, turn_a),
				]
				var normals: Array[Vector3] = [
					ModelMeshes.turned_normal(start_normal, turn_a),
					ModelMeshes.turned_normal(start_normal, turn_b),
					ModelMeshes.turned_normal(end_normal, turn_b),
					ModelMeshes.turned_normal(end_normal, turn_a),
				]
				var uvs: Array[Vector2] = [
					Vector2(turn_a * widest, -along[edge]),
					Vector2(turn_b * widest, -along[edge]),
					Vector2(turn_b * widest, -along[edge + 1]),
					Vector2(turn_a * widest, -along[edge + 1]),
				]
				ModelMeshes.add_quad(tool, points, normals, uvs, place)

	## A flat shape cut from [param outline], points in metres across and up, [param depth]
	## metres thick and centred on [param place]'s origin through its thickness: a shield, a
	## banner with a notched tail.
	func extrude(
		finish: StringName,
		outline: PackedVector2Array,
		depth: float,
		place: Transform3D,
		tint: Color = Color.WHITE
	) -> void:
		var corners: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
		if corners.is_empty():
			return
		var tool: SurfaceTool = _tool(finish, tint)
		var half: float = depth * 0.5
		for side in [1.0, -1.0]:
			var normal: Vector3 = Vector3(0.0, 0.0, side)
			for first in range(0, corners.size(), 3):
				var points: Array[Vector3] = []
				var uvs: Array[Vector2] = []
				for index in 3:
					var at: Vector2 = outline[corners[first + index]]
					points.append(Vector3(at.x, at.y, side * half))
					uvs.append(Vector2(at.x * side, -at.y))
				ModelMeshes.add_shape_triangle(tool, points, normal, uvs, place)
		# The edge all round. Walking an outline that winds anticlockwise, the outside is on
		# the right; one that winds the other way has it on the left.
		var winding: float = 1.0 if ModelMeshes.signed_area(outline) > 0.0 else -1.0
		for index in outline.size():
			var a: Vector2 = outline[index]
			var b: Vector2 = outline[(index + 1) % outline.size()]
			var run: Vector2 = b - a
			if run.is_zero_approx():
				continue
			var out: Vector2 = Vector2(run.y, -run.x).normalized() * winding
			var normal: Vector3 = Vector3(out.x, out.y, 0.0)
			var points: Array[Vector3] = [
				Vector3(a.x, a.y, half),
				Vector3(b.x, b.y, half),
				Vector3(b.x, b.y, -half),
				Vector3(a.x, a.y, -half),
			]
			var length: float = run.length()
			var uvs: Array[Vector2] = [
				Vector2(0.0, 0.0), Vector2(length, 0.0), Vector2(length, depth), Vector2(0.0, depth)
			]
			ModelMeshes.add_quad(tool, points, [normal, normal, normal, normal], uvs, place)

	## The finished mesh: one surface for each finish and tint, in the order they were first
	## used.
	func commit() -> ArrayMesh:
		var mesh: ArrayMesh = ArrayMesh.new()
		for part in _parts:
			var tool: SurfaceTool = _tools[_key(part[0], part[1])]
			tool.generate_tangents()
			tool.commit(mesh)
		return mesh

	## What each surface of [method commit]'s mesh is made of, in surface order.
	func finishes() -> Array[StringName]:
		var made: Array[StringName] = []
		for part in _parts:
			made.append(part[0])
		return made

	## The tint of each surface of [method commit]'s mesh, in surface order.
	func tints() -> Array[Color]:
		var made: Array[Color] = []
		for part in _parts:
			made.append(part[1])
		return made

	func _tool(finish: StringName, tint: Color) -> SurfaceTool:
		var key: String = _key(finish, tint)
		if not _tools.has(key):
			var tool: SurfaceTool = SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[key] = tool
			_parts.append([finish, tint])
		return _tools[key]

	func _key(finish: StringName, tint: Color) -> String:
		return "%s/%s" % [finish, tint.to_html()]

	## One face of a box, with its texture laid along the box rather than along the world,
	## so the boards of a crate run along the crate however it is turned.
	func _box_face(
		tool: SurfaceTool, corners: Array[Vector3], normal: Vector3, place: Transform3D
	) -> void:
		var uvs: Array[Vector2] = []
		for corner in corners:
			uvs.append(ModelMeshes.face_uv(corner + place.origin, normal))
		var normals: Array[Vector3] = [normal, normal, normal, normal]
		ModelMeshes.add_quad(tool, corners, normals, uvs, place)


## A quad as two triangles, every corner moved by [param place] and every normal turned with
## it.
static func add_quad(
	tool: SurfaceTool,
	points: Array[Vector3],
	normals: Array[Vector3],
	uvs: Array[Vector2],
	place: Transform3D
) -> void:
	var turn: Basis = place.basis.inverse().transposed()
	var moved: Array[Vector3] = []
	var faced: Array[Vector3] = []
	for index in points.size():
		moved.append(place * points[index])
		faced.append((turn * normals[index]).normalized())
	for triangle: Array in [[0, 1, 2], [0, 2, 3]]:
		add_triangle(tool, triangle, moved, faced, uvs)


## Twice the area [param outline] encloses, positive when it winds anticlockwise with y up.
static func signed_area(outline: PackedVector2Array) -> float:
	var area: float = 0.0
	for index in outline.size():
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % outline.size()]
		area += a.x * b.y - b.x * a.y
	return area


## One triangle of a flat face facing [param normal], moved by [param place].
static func add_shape_triangle(
	tool: SurfaceTool,
	points: Array[Vector3],
	normal: Vector3,
	uvs: Array[Vector2],
	place: Transform3D
) -> void:
	var turn: Basis = place.basis.inverse().transposed()
	var faced: Vector3 = (turn * normal).normalized()
	var moved: Array[Vector3] = []
	for point in points:
		moved.append(place * point)
	add_triangle(tool, [0, 1, 2], moved, [faced, faced, faced], uvs)


## The triangle [param corners] of [param points], with its front facing the way its normals
## do, or nothing at all when it has no area, as where a turned shape closes on its axis.
static func add_triangle(
	tool: SurfaceTool,
	corners: Array,
	points: Array[Vector3],
	normals: Array[Vector3],
	uvs: Array[Vector2]
) -> void:
	var a: Vector3 = points[corners[0]]
	var b: Vector3 = points[corners[1]]
	var c: Vector3 = points[corners[2]]
	var face: Vector3 = (b - a).cross(c - a)
	if face.length_squared() < 1e-12:
		return
	var outward: Vector3 = normals[corners[0]] + normals[corners[1]] + normals[corners[2]]
	# The clockwise side is the front, which is the side the cross product points away from.
	var order: Array = corners if face.dot(outward) <= 0.0 else [corners[0], corners[2], corners[1]]
	for index: int in order:
		tool.set_normal(normals[index])
		tool.set_uv(uvs[index])
		tool.add_vertex(points[index])


## Where a profile point turned [param turn] radians round the up axis lies: east at nought,
## and on round through north.
static func turned(point: Vector2, turn: float) -> Vector3:
	return Vector3(point.x * cos(turn), point.y, -point.x * sin(turn))


## A profile normal, radial and up, turned [param turn] radians round the up axis.
static func turned_normal(normal: Vector2, turn: float) -> Vector3:
	return Vector3(normal.x * cos(turn), normal.y, -normal.x * sin(turn)).normalized()


## The way the profile faces at one end of its edge [param edge], [param at_start] or not:
## the edge's own facing, or the mean of it and its neighbour's where the two meet gently
## enough to be one curve.
static func profile_normal(profile: PackedVector2Array, edge: int, at_start: bool) -> Vector2:
	var own: Vector2 = edge_normal(profile, edge)
	var other_edge: int = edge - 1 if at_start else edge + 1
	if other_edge < 0 or other_edge >= profile.size() - 1:
		return own
	var other: Vector2 = edge_normal(profile, other_edge)
	if other.is_zero_approx() or absf(rad_to_deg(own.angle_to(other))) > SMOOTH_ANGLE:
		return own
	return (own + other).normalized()


## The way edge [param edge] of a profile faces: to the right of the way it runs.
static func edge_normal(profile: PackedVector2Array, edge: int) -> Vector2:
	var run: Vector2 = profile[edge + 1] - profile[edge]
	if run.is_zero_approx():
		return Vector2.ZERO
	return Vector2(run.y, -run.x).normalized()


## How far along [param profile] each of its points lies, in metres from its first.
static func lengths_along(profile: PackedVector2Array) -> PackedFloat32Array:
	var lengths: PackedFloat32Array = PackedFloat32Array([0.0])
	for index in range(1, profile.size()):
		lengths.append(lengths[index - 1] + profile[index].distance_to(profile[index - 1]))
	return lengths


## Where a point of a box face falls on a texture laid along the box: across a level face as
## the plane, and along an upright face and down it.
static func face_uv(point: Vector3, normal: Vector3) -> Vector2:
	if absf(normal.y) > 0.5:
		return Vector2(point.x, point.z)
	if absf(normal.x) > 0.5:
		return Vector2(-point.z * signf(normal.x), -point.y)
	return Vector2(point.x * signf(normal.z), -point.y)


## A transform standing at [param origin], turned by [param euler] radians round x, y and z.
static func at(origin: Vector3, euler: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(euler), origin)


## A transform standing at [param origin], scaled by [param scale] along each axis: an oval
## turned shape, or a squashed one.
static func scaled(origin: Vector3, scale: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(scale), origin)
