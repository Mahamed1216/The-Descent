class_name FloorShape
extends RefCounted
## A floor's architecture as rectangles in world pixels: its walls, its open ground, the
## pits in that ground and the bridges over them.
##
## One set of lists gives a floor its collision, its light and sight, its tiles, its map
## and its 3D picture, so none of those can disagree about where a wall is.

var walls: Array[Rect2] = []
var floors: Array[Rect2] = []
var pits: Array[Rect2] = []
var bridges: Array[Rect2] = []

## Where stairs lead down out of the floor. Walkable ground to the rules, and a well of
## steps to the 3D picture.
var stairs: Array[Rect2] = []

## Edge length of a floor tile, in pixels.
var tile_size: int = 32


func _init(
	wall_rects: Array[Rect2] = [],
	floor_rects: Array[Rect2] = [],
	pit_rects: Array[Rect2] = [],
	bridge_rects: Array[Rect2] = [],
	tile: int = 32
) -> void:
	walls = wall_rects
	floors = floor_rects
	pits = pit_rects
	bridges = bridge_rects
	tile_size = maxi(1, tile)


## One rectangle holding everything on the floor, or an empty one for a floor with
## nothing on it.
func get_bounds() -> Rect2:
	var everything: Array[Rect2] = []
	everything.append_array(walls)
	everything.append_array(floors)
	everything.append_array(pits)
	everything.append_array(bridges)
	everything.append_array(stairs)
	if everything.is_empty():
		return Rect2()
	var bounds: Rect2 = everything[0]
	for rect in everything:
		bounds = bounds.merge(rect)
	return bounds
