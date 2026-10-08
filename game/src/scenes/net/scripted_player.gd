class_name ScriptedPlayer
extends Node
## Plays an online delver from a list of steps instead of a keyboard (decision 0053), for tests
## and for captures of the game online.
##
## Steps, separated by commas: wait:<seconds>, torch:on, torch:off,
## steer:<x>:<y>:<seconds>[:sprint], door, use, leave, quit; and from milestone 11d (decision
## 0055) attack[:<seconds held>], block:on, block:off, dodge:<x>:<y>, face:<x>:<y>, and
## seek:<what>:<seconds>, steering at whatever [member aim_at] says that is. It only fills
## the delver's input, as a keyboard would: everything it asks for is decided by the instance
## server like anything else.

## A step began.
signal stepped(step: String)
## A door step: whoever runs this asks for the door in reach.
signal door_wanted
## A use step: whoever runs this asks to use whatever is in reach.
signal use_wanted
## A leave step: whoever runs this leaves the instance on purpose.
signal leave_wanted
## The steps ran out, or a quit step.
signal finished

## Where the nearest of what a seek step names is, in the world, or [constant Vector2.INF]: given
## by whoever runs this.
var aim_at: Callable = Callable()

var _delver: NetDelver = null
var _steps: PackedStringArray = PackedStringArray()
var _next: int = 0
var _left: float = 0.0
var _steering: Vector2 = Vector2.ZERO
var _sprinting: bool = false
var _done: bool = false
## Seconds the attack key is still held for.
var _attack_left: float = 0.0
## What a seek step steers at, while one runs.
var _seeking: String = ""


## Starts playing [param delver] by [param steps].
func play(delver: NetDelver, steps: PackedStringArray) -> void:
	_delver = delver
	_steps = steps
	_delver.get_input().scripted = true


## Goes on playing with [param delver]: the same player stood anew, down the stairs or moved.
func retarget(delver: NetDelver) -> void:
	_delver = delver
	if _delver != null:
		_delver.get_input().scripted = true


func _process(delta: float) -> void:
	if _delver == null or _done or not is_instance_valid(_delver):
		return
	var input: DelverInput = _delver.get_input()
	input.steer = _steering
	if not _seeking.is_empty() and aim_at.is_valid():
		var toward: Vector2 = aim_at.call(_seeking)
		var gap: Vector2 = toward - _delver.global_position
		input.steer = (
			Vector2.ZERO if toward == Vector2.INF or gap.length() < 40.0 else gap.normalized()
		)
	input.sprint = _sprinting
	_attack_left -= delta
	input.attack = _attack_left > 0.0
	_left -= delta
	if _left <= 0.0:
		_advance()


func _advance() -> void:
	_steering = Vector2.ZERO
	_sprinting = false
	_seeking = ""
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
		"use":
			use_wanted.emit()
		"attack":
			# A tap is a tick held; longer is a heavy swing.
			_attack_left = parts[1].to_float() if parts.size() > 1 else 0.05
		"block":
			_delver.get_input().block = parts.size() > 1 and parts[1] == "on"
		"dodge":
			if parts.size() >= 3:
				_steering = Vector2(parts[1].to_float(), parts[2].to_float())
			_delver.get_input().ask_dodge()
		"seek":
			_seeking = parts[1] if parts.size() > 1 else "delver"
			_left = parts[2].to_float() if parts.size() > 2 else 1.0
		"face":
			# Turned by a moment's steering, too short to go anywhere much.
			if parts.size() >= 3:
				_steering = Vector2(parts[1].to_float(), parts[2].to_float())
				_left = 0.07
		"leave":
			leave_wanted.emit()
		"quit":
			_finish()


func _finish() -> void:
	if not _done:
		_done = true
		finished.emit()
