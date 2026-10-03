class_name Crossing
extends RefCounted
## A delver climbing from one place to another along a fixed line: across a chasm on a web
## line in the Spider Abyss, or over a wall on a siege ladder in the Black Fortress.
##
## A climb is a commitment: it goes at a climber's pace from one end to the other, and the
## climber can do nothing else on the way, not fight, not dodge, not turn back. Whatever is
## waiting at either end, or shooting from the side, has that long.

## How fast a climber goes, in pixels a second.
const PACE: float = 80.0

## How quickly a ladder climb gets up to its height: well before the wall it crosses begins.
const CLIMB_STEEPNESS: float = 2.4

var _from: Vector2 = Vector2.ZERO
var _to: Vector2 = Vector2.ZERO
var _done: float = 1.0
var _length: float = 0.0
var _over: float = 0.0


## Starts climbing from [param from] to [param to], going [param over] metres up on the way:
## a ladder goes up over the top of the wall it is laid across, and a web line does not.
func begin(from: Vector2, to: Vector2, over: float = 0.0) -> void:
	_over = over
	_from = from
	_to = to
	_length = from.distance_to(to)
	_done = 0.0 if _length > 0.0 else 1.0


## Climbs on by [param delta] seconds, and says where the climber is now.
func advance(delta: float) -> Vector2:
	if _length > 0.0:
		_done = minf(1.0, _done + PACE * delta / _length)
	return where()


## Where the climber is on the line.
func where() -> Vector2:
	return _from.lerp(_to, _done)


## How far up the climber is now, in metres: climbing a ladder to the top of the wall, over it
## and down the far side, and level along a web line.
func height() -> float:
	if not is_active() or _over <= 0.0:
		return 0.0
	return clampf(sin(PI * _done) * _over * CLIMB_STEEPNESS, 0.0, _over)


## Whether a climb is under way.
func is_active() -> bool:
	return _done < 1.0


## How long a climb from [param from] to [param to] takes, in seconds.
static func seconds_for(from: Vector2, to: Vector2) -> float:
	return from.distance_to(to) / PACE
