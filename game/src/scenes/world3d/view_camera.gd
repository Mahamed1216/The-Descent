class_name ViewCamera
extends Camera3D
## The camera the 3D picture of a floor is seen through: above the player and behind them
## to the south, looking down on them at a fixed angle, the way the concept art is drawn.
##
## It never turns. North is always up the screen, as it is on the map, so the floor seen
## and the floor remembered are the same way round, and the keys move the delver the way
## they always have.

## How steeply the camera looks down, in degrees below the horizon.
const PITCH_DEGREES: float = 55.0

## The camera's field of view from the top of the screen to the bottom, in degrees.
const FIELD_OF_VIEW: float = 38.0

## How much floor the screen shows from side to side at the player's feet, in metres.
## The 2D view shows thirty.
const VIEW_WIDTH: float = 24.0

## Aspect the view is sized for when there is no viewport to ask, in tests.
const DEFAULT_ASPECT: float = 16.0 / 9.0

## How many metres across the screen frames: [constant VIEW_WIDTH] in play. Only the trailer
## changes it, to frame a fight closer.
static var view_width: float = VIEW_WIDTH


func _init() -> void:
	fov = FIELD_OF_VIEW
	near = 0.5
	far = 150.0
	rotation = Vector3(-pitch(), 0.0, 0.0)


## The camera's downward angle, in radians.
static func pitch() -> float:
	return deg_to_rad(PITCH_DEGREES)


## Which way is up across a card leaning back with the camera: the camera's own up.
static func card_up() -> Vector3:
	return Vector3(0.0, cos(pitch()), -sin(pitch()))


## Frames [param focus], a point on the floor in metres, in the middle of the screen.
func follow(focus: Vector3) -> void:
	rotation = Vector3(-pitch(), 0.0, 0.0)
	global_position = focus + Vector3(0.0, sin(pitch()), cos(pitch())) * distance()


## How far the camera stands from the point it frames, so the screen shows
## [constant VIEW_WIDTH] metres across there.
func distance() -> float:
	var aspect: float = DEFAULT_ASPECT
	if is_inside_tree():
		var size: Vector2 = get_viewport().get_visible_rect().size
		if size.y > 0.0:
			aspect = size.x / size.y
	var across: float = tan(deg_to_rad(fov) * 0.5) * aspect
	return view_width * 0.5 / across
