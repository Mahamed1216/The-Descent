class_name RemoteDelver
extends Node2D
## Another player, as this player sees them online (decision 0053).
##
## There only while they are in sight, which the instance server decides; where the server last
## said, drawn a few ticks behind it so their steps run smooth between its words. No body and no
## collision: the server alone decides where anyone stands, and this only shows where it said.
##
## The 3D view draws it as it draws any delver, asking the same questions about facing and what
## it holds.

## How far behind the server's newest word it is drawn, in network ticks: enough to have a word on
## either side to run between, most of the time.
const BEHIND_TICKS: float = 4.0
## The most words kept.
const KEPT: int = 16

## The name the server gave for them.
var username: String = ""
var facing: Facing.Direction = Facing.Direction.SOUTH
var velocity: Vector2 = Vector2.ZERO
var torch_lit: bool = false

## What it holds, for the 3D view.
var light_item: LightItem = null
var weapon: ItemDefinition = null
var shield: ItemDefinition = null
var held_dyes: Dictionary = {}
var climb_height: float = 0.0
var swing_timing: Vector3 = Vector3(-1.0, 0.0, 0.0)

## The server's words, oldest first: [tick, position, velocity, facing].
var _words: Array = []


func _ready() -> void:
	light_item = load(NetDelver.LIGHT) as LightItem
	var look: DelverLook = DelverLook.new()
	look.name = "Look"
	add_child(look)


## Takes what the server says of them as of network tick [param tick]. An older word than the
## newest is ignored: it was overtaken on the way.
func take(tick: int, state: Dictionary) -> void:
	username = str(state.get("name", username))
	torch_lit = bool(state.get("t", torch_lit))
	var at: Vector2 = Vector2(float(state.get("x", position.x)), float(state.get("y", position.y)))
	var moving: Vector2 = Vector2(float(state.get("vx", 0.0)), float(state.get("vy", 0.0)))
	var turned: int = clampi(int(state.get("f", facing)), 0, Facing.Direction.size() - 1)
	if _words.is_empty():
		position = at
	elif tick <= int(_words.back()[0]):
		return
	_words.append([tick, at, moving, turned])
	while _words.size() > KEPT:
		_words.pop_front()


func _process(_delta: float) -> void:
	if _words.is_empty():
		return
	var when: float = float(NetworkTime.tick) + NetworkTime.tick_factor - BEHIND_TICKS
	var earlier: Array = _words[0]
	var later: Array = _words.back()
	for word: Array in _words:
		if float(word[0]) <= when:
			earlier = word
		else:
			later = word
			break
	var span: float = float(later[0]) - float(earlier[0])
	var share: float = 1.0 if span <= 0.0 else clampf((when - float(earlier[0])) / span, 0.0, 1.0)
	position = (earlier[1] as Vector2).lerp(later[1] as Vector2, share)
	velocity = (earlier[2] as Vector2).lerp(later[2] as Vector2, share)
	facing = (later if share > 0.5 else earlier)[3]


func get_facing_vector() -> Vector2:
	return Facing.to_vector(facing)


func pose() -> StringName:
	return &"walk" if velocity.length() > 6.0 else &"idle"


func is_carrying_torch() -> bool:
	return true


func is_guarding() -> bool:
	return false
