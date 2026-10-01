class_name WorldSpace
extends RefCounted
## Where a point of the game's flat world stands in the 3D picture of it.
##
## The game is played on a plane, in pixels. Bodies collide, light is judged and sight
## lines are swept there, and none of that changes when the floor is drawn in 3D; see
## decision 0020. The 3D view only draws that plane, so every position in it comes from
## here: the plane's x stays x, its y becomes the picture's z, and height is new.
## Nothing in the rules has any height at all.
##
## A metre is 32 pixels, one floor tile. A delver drawn 64 pixels tall stands two metres
## high, and a wall band 64 pixels thick is two metres of stone.

const PIXELS_PER_METRE: float = 32.0


## [param point], a position on the game's plane in pixels, at [param height] metres
## above the floor.
static func to_view(point: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(point.x / PIXELS_PER_METRE, height, point.y / PIXELS_PER_METRE)


## The point of the game's plane under [param point].
static func to_plane(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z) * PIXELS_PER_METRE


## [param pixels] as metres.
static func metres(pixels: float) -> float:
	return pixels / PIXELS_PER_METRE


## [param rect], in pixels on the plane, in metres: its x and y are the picture's x and z.
static func rect_metres(rect: Rect2) -> Rect2:
	return Rect2(rect.position / PIXELS_PER_METRE, rect.size / PIXELS_PER_METRE)
