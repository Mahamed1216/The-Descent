class_name RoomGeometry
extends RefCounted
## Turns a room's door mask into wall rectangles.
##
## Perimeter walls are generated rather than authored, which is what makes door
## alignment structural. Two neighbouring cells each cut their gap at the centre
## of the shared edge, so the openings line up because they are computed from
## the same numbers, not because someone drew them carefully.
##
## Pure geometry with no nodes, so a doorway can be proven to exist where a door
## is and nowhere else.
##
## All coordinates are local to a cell's top left corner.


## Perimeter walls for a cell opening on [param door_mask].
##
## A side with a door produces two wall pieces with a gap between them; a solid
## side produces one.
static func perimeter_walls(
	door_mask: int, cell_size: Vector2i, thickness: int, door_width: int
) -> Array[Rect2]:
	var walls: Array[Rect2] = []
	var width: float = float(cell_size.x)
	var height: float = float(cell_size.y)
	var edge: float = float(thickness)

	var gap_x: float = (width - float(door_width)) * 0.5
	var gap_y: float = (height - float(door_width)) * 0.5
	var far_x: float = gap_x + float(door_width)
	var far_y: float = gap_y + float(door_width)

	if RoomSide.has(door_mask, RoomSide.Side.NORTH):
		walls.append(Rect2(0.0, 0.0, gap_x, edge))
		walls.append(Rect2(far_x, 0.0, width - far_x, edge))
	else:
		walls.append(Rect2(0.0, 0.0, width, edge))

	if RoomSide.has(door_mask, RoomSide.Side.SOUTH):
		walls.append(Rect2(0.0, height - edge, gap_x, edge))
		walls.append(Rect2(far_x, height - edge, width - far_x, edge))
	else:
		walls.append(Rect2(0.0, height - edge, width, edge))

	# Side walls stop short of the top and bottom bands, so corners are not
	# covered twice. Overlapping rectangles would work, but they would also put
	# duplicate segments into the visibility sweep for no benefit.
	if RoomSide.has(door_mask, RoomSide.Side.WEST):
		walls.append(Rect2(0.0, edge, edge, gap_y - edge))
		walls.append(Rect2(0.0, far_y, edge, height - far_y - edge))
	else:
		walls.append(Rect2(0.0, edge, edge, height - edge * 2.0))

	if RoomSide.has(door_mask, RoomSide.Side.EAST):
		walls.append(Rect2(width - edge, edge, edge, gap_y - edge))
		walls.append(Rect2(width - edge, far_y, edge, height - far_y - edge))
	else:
		walls.append(Rect2(width - edge, edge, edge, height - edge * 2.0))

	return walls


## Centre of the opening on [param side], local to the cell.
##
## This sits exactly on the cell boundary, so the door node placed there is
## shared between both rooms rather than belonging to one of them.
static func door_offset(side: int, cell_size: Vector2i) -> Vector2:
	var half: Vector2 = Vector2(cell_size) * 0.5
	match side:
		RoomSide.Side.NORTH:
			return Vector2(half.x, 0.0)
		RoomSide.Side.SOUTH:
			return Vector2(half.x, float(cell_size.y))
		RoomSide.Side.WEST:
			return Vector2(0.0, half.y)
		_:
			return Vector2(float(cell_size.x), half.y)


## The panel a door fills, local to the door node.
##
## Deep enough to span both rooms' wall bands, so a shut door is solid all the
## way through the passage rather than leaving a sliver to see past.
static func door_panel(side: int, thickness: int, door_width: int) -> Rect2:
	var depth: float = float(thickness)
	var width: float = float(door_width)
	if side == RoomSide.Side.NORTH or side == RoomSide.Side.SOUTH:
		return Rect2(-width * 0.5, -depth, width, depth * 2.0)
	return Rect2(-depth, -width * 0.5, depth * 2.0, width)


## The walkable interior of a cell, local coordinates.
static func interior(cell_size: Vector2i, thickness: int) -> Rect2:
	return Rect2(
		float(thickness),
		float(thickness),
		float(cell_size.x - thickness * 2),
		float(cell_size.y - thickness * 2)
	)


## [param panel] cut in two across the passage, one half in each room's wall band.
##
## A shut door is one rectangle to movement and to the sweep, but two to light and
## to the screen. Lit as one piece, a torch on the far side would light the whole
## panel, and the half facing the player would show that the next room has a
## light in it without the door ever opening.
static func door_halves(panel: Rect2, side: int) -> Array[Rect2]:
	var halves: Array[Rect2] = []
	if side == RoomSide.Side.NORTH or side == RoomSide.Side.SOUTH:
		var half_height: float = panel.size.y * 0.5
		halves.append(Rect2(panel.position, Vector2(panel.size.x, half_height)))
		halves.append(
			Rect2(panel.position + Vector2(0.0, half_height), Vector2(panel.size.x, half_height))
		)
	else:
		var half_width: float = panel.size.x * 0.5
		halves.append(Rect2(panel.position, Vector2(half_width, panel.size.y)))
		halves.append(
			Rect2(panel.position + Vector2(half_width, 0.0), Vector2(half_width, panel.size.y))
		)
	return halves
