class_name WallFaces
extends RefCounted
## Which face of which wall a thing hangs on.
##
## A banner's anchor lies on the face of the wall it hangs from, and a corridor sconce's half a
## metre out from it, sometimes in a corner with walls on two sides. The face is found rather
## than recorded: the nearest face of any wall that looks out onto open floor, preferring one
## that looks south when two are as near, because a face the camera looks at is the face the
## thing was painted on.

## How far from a wall face a thing may stand and still hang on it, in pixels.
const REACH: float = 40.0

## How much nearer one face must be than another to win over a face looking south, in pixels.
const TIE: float = 2.0

## The order faces are preferred in when equally near: south, east, west, north.
const PREFERRED: Array[Vector2] = [Vector2.DOWN, Vector2.RIGHT, Vector2.LEFT, Vector2.UP]


## The face nearest [param point] among [param walls], as where on it the point hangs and the
## way the face looks, both on the plane in pixels; or empty when no face is within
## [param reach].
static func nearest(walls: Array[Rect2], point: Vector2, reach: float = REACH) -> Array:
	var best: Array = []
	var best_distance: float = INF
	for wall in walls:
		for face in faces_of(wall, point):
			var distance: float = face[2]
			if distance > reach or _is_buried(walls, face[0], face[1]):
				continue
			var better: bool = distance < best_distance - TIE
			var as_near: bool = absf(distance - best_distance) <= TIE
			if better or (as_near and _rank(face[1]) < _rank(best[1])):
				best = face
				best_distance = distance
	if best.is_empty():
		return []
	return [best[0], best[1]]


## The faces of [param wall] that [param point] could hang on, each as the point on it, the
## way it looks and how far the point is from it. From outside the wall, the faces it stands
## in front of; from inside, the face it is nearest, which is the one it was hung on.
static func faces_of(wall: Rect2, point: Vector2) -> Array:
	var faces: Array = []
	var inside_x: bool = point.x >= wall.position.x and point.x <= wall.end.x
	var inside_y: bool = point.y >= wall.position.y and point.y <= wall.end.y
	if inside_x and inside_y:
		var distances: Dictionary = {
			Vector2.DOWN: wall.end.y - point.y,
			Vector2.UP: point.y - wall.position.y,
			Vector2.RIGHT: wall.end.x - point.x,
			Vector2.LEFT: point.x - wall.position.x,
		}
		var nearest_way: Vector2 = Vector2.DOWN
		for way: Vector2 in distances.keys():
			if distances[way] < distances[nearest_way]:
				nearest_way = way
		faces.append([_onto(wall, point, nearest_way), nearest_way, 0.0])
		return faces
	if inside_x and point.y > wall.end.y:
		faces.append([Vector2(point.x, wall.end.y), Vector2.DOWN, point.y - wall.end.y])
	if inside_x and point.y < wall.position.y:
		faces.append([Vector2(point.x, wall.position.y), Vector2.UP, wall.position.y - point.y])
	if inside_y and point.x > wall.end.x:
		faces.append([Vector2(wall.end.x, point.y), Vector2.RIGHT, point.x - wall.end.x])
	if inside_y and point.x < wall.position.x:
		faces.append([Vector2(wall.position.x, point.y), Vector2.LEFT, wall.position.x - point.x])
	return faces


## Where [param point] meets the face of [param wall] looking [param way].
static func _onto(wall: Rect2, point: Vector2, way: Vector2) -> Vector2:
	match way:
		Vector2.DOWN:
			return Vector2(point.x, wall.end.y)
		Vector2.UP:
			return Vector2(point.x, wall.position.y)
		Vector2.RIGHT:
			return Vector2(wall.end.x, point.y)
	return Vector2(wall.position.x, point.y)


## Whether the floor just in front of a face is inside another wall, so the face is the seam
## between two pieces of one wall rather than a face anything can hang on.
static func _is_buried(walls: Array[Rect2], at: Vector2, way: Vector2) -> bool:
	var front: Vector2 = at + way * 2.0
	for wall in walls:
		if wall.has_point(front):
			return true
	return false


static func _rank(way: Vector2) -> int:
	var index: int = PREFERRED.find(way)
	return index if index >= 0 else PREFERRED.size()
