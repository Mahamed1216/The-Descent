class_name ScriptedPlayer
extends Node
## Plays an online delver from a list of steps instead of a keyboard (decision 0053), for tests
## and for captures of the game online.
##
## Steps, separated by commas: wait:<seconds>, torch:on, torch:off,
## steer:<x>:<y>:<seconds>[:sprint], door, use, leave, quit; and from milestone 11d (decision
## 0055) attack[:<seconds held>], block:on, block:off, dodge:<x>:<y>, face:<x>:<y>, and
## seek:<what>:<seconds>, steering at whatever [member aim_at] says that is; and from Phase 13
## aim:<what> (a bow or a spell aimed at it from then on; aim:off for the way it faces),
## spell:<index>, the focus's spell chosen, fight:<seconds>, the nearest creature fought the
## way what is held is fought with ([ScriptedFighter]), and await:<seconds>, standing until
## [method release] is called or the seconds run out. It only fills the delver's input, as
## a keyboard would: everything it asks for is decided by the instance server like anything
## else.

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
## A fight asked for a draught of [param kind]: empty for healing, else a definition's id.
signal drink_wanted(kind: String)

## Where the nearest of what a seek step names is, in the world, or [constant Vector2.INF]: given
## by whoever runs this.
var aim_at: Callable = Callable()
## Fights for a fight step; whoever runs this tells it the delver's health as it hears it.
var fighter: ScriptedFighter = ScriptedFighter.new()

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
## What an aim step aims at, until it is told otherwise.
var _aiming: String = ""
## Whether an await step is standing.
var _awaiting: bool = false


## Ends an await step at once: whoever runs this has heard what it was waiting for.
func release() -> void:
	if _awaiting:
		_awaiting = false
		_left = 0.0


## Starts playing [param delver] by [param steps].
func play(delver: NetDelver, steps: PackedStringArray) -> void:
	if not fighter.drink_wanted.is_connected(drink_wanted.emit):
		fighter.drink_wanted.connect(drink_wanted.emit)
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
	if fighter.is_fighting():
		var foe: Vector2 = aim_at.call("creature") if aim_at.is_valid() else Vector2.INF
		fighter.step(delta, _delver, input, foe)
		_left -= delta
		if _left <= 0.0:
			_advance()
		return
	input.steer = _steering
	if not _seeking.is_empty() and aim_at.is_valid():
		var toward: Vector2 = aim_at.call(_seeking)
		var gap: Vector2 = toward - _delver.global_position
		input.steer = (
			Vector2.ZERO if toward == Vector2.INF or gap.length() < 40.0 else gap.normalized()
		)
	input.sprint = _sprinting
	if not _aiming.is_empty() and aim_at.is_valid():
		var target: Vector2 = aim_at.call(_aiming)
		input.aim = (
			Vector2.ZERO
			if target == Vector2.INF
			else (target - _delver.global_position).normalized()
		)
	_attack_left -= delta
	input.attack = _attack_left > 0.0
	_left -= delta
	if _left <= 0.0:
		_advance()


func _advance() -> void:
	_awaiting = false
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
		"aim":
			_aiming = "" if parts.size() < 2 or parts[1] == "off" else parts[1]
			if _aiming.is_empty():
				_delver.get_input().aim = Vector2.ZERO
		"spell":
			_delver.get_input().spell = parts[1].to_int() if parts.size() > 1 else 0
		"fight":
			_left = parts[1].to_float() if parts.size() > 1 else 20.0
			fighter.begin(_left)
		"await":
			_left = parts[1].to_float() if parts.size() > 1 else 30.0
			_awaiting = true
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
