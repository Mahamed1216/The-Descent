class_name ScriptedPlayer
extends Node
## Plays an online delver from a list of steps instead of a keyboard (decision 0053), for tests
## and for captures of the game online.
##
## Steps, separated by commas: wait:<seconds>, torch:on, torch:off,
## steer:<x>:<y>:<seconds>[:sprint], door, leave, quit. It only fills the delver's input, as a
## keyboard would: everything it asks for is decided by the instance server like anything else.

## A step began.
signal stepped(step: String)
## A door step: whoever runs this asks for the door in reach.
signal door_wanted
## A leave step: whoever runs this leaves the instance on purpose.
signal leave_wanted
## The steps ran out, or a quit step.
signal finished

var _delver: NetDelver = null
var _steps: PackedStringArray = PackedStringArray()
var _next: int = 0
var _left: float = 0.0
var _steering: Vector2 = Vector2.ZERO
var _sprinting: bool = false
var _done: bool = false


## Starts playing [param delver] by [param steps].
func play(delver: NetDelver, steps: PackedStringArray) -> void:
	_delver = delver
	_steps = steps
	_delver.get_input().scripted = true


func _process(delta: float) -> void:
	if _delver == null or _done or not is_instance_valid(_delver):
		return
	var input: DelverInput = _delver.get_input()
	input.steer = _steering
	input.sprint = _sprinting
	_left -= delta
	if _left <= 0.0:
		_advance()


func _advance() -> void:
	_steering = Vector2.ZERO
	_sprinting = false
	if _next >= _steps.size():
		_finish()
		return
	var step: String = _steps[_next]
	_next += 1
	stepped.emit(step)
	var parts: PackedStringArray = step.split(":")
	_left = 0.0
	match parts[0]:
		"wait":
			_left = parts[1].to_float() if parts.size() > 1 else 1.0
		"torch":
			_delver.get_input().torch_on = parts.size() > 1 and parts[1] == "on"
		"steer":
			if parts.size() >= 4:
				_steering = Vector2(parts[1].to_float(), parts[2].to_float())
				_left = parts[3].to_float()
				_sprinting = parts.size() > 4 and parts[4] == "sprint"
		"door":
			door_wanted.emit()
		"leave":
			leave_wanted.emit()
		"quit":
			_finish()


func _finish() -> void:
	if not _done:
		_done = true
		finished.emit()
