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
## The poses the server may name: how the offline delver is drawn (decision 0055).
const POSES: Array[StringName] = [
	&"idle", &"walk", &"attack", &"block", &"hit", &"death", &"draw", &"cast"
]

## The name the server gave for them, and the skulls they carry: games of red in x, of purple in y
## (decision 0056).
var username: String = ""
var skulls: Vector2i = Vector2i.ZERO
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
## The body it is drawn as and the colours it is worn in, as the server says: a class's body by a
## plain name it knows, and four choices from the fixed lists (decision 0072).
var body: StringName = &"player"
var look: CharacterLook = CharacterLook.new()
## How far through a spell or a draw, as the server says, or below nought for neither.
var action_timing: float = -1.0

## The server's words, oldest first: [tick, position, velocity, facing].
var _words: Array = []
## The pose the server last named, and whether its guard is up.
var _pose: StringName = &""
var _guarding: bool = false


func _ready() -> void:
	light_item = load(NetDelver.LIGHT) as LightItem
	var look: DelverLook = DelverLook.new()
	look.name = "Look"
	add_child(look)


## Takes what the server says of them as of network tick [param tick]. An older word than the
## newest is ignored: it was overtaken on the way.
func take(tick: int, state: Dictionary) -> void:
	username = str(state.get("name", username)).left(32)
	skulls = Vector2i(clampi(int(state.get("rs", 0)), 0, 3), clampi(int(state.get("ps", 0)), 0, 10))
	torch_lit = bool(state.get("t", torch_lit))
	var named: StringName = StringName(str(state.get("p", "")))
	_pose = named if POSES.has(named) else &""
	_guarding = bool(state.get("g", false))
	body = CharacterModels.body_of(StringName(str(state.get("cls", ""))))
	look = CharacterLook.from_dictionary(state.get("lk", {}))
	var acting: Variant = state.get("at", -1.0)
	action_timing = clampf(float(acting), -1.0, 1.0) if (acting is float or acting is int) else -1.0
	var timing: Variant = state.get("sw")
	swing_timing = timing if timing is Vector3 else Vector3(-1.0, 0.0, 0.0)
	_hold(state)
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
	if not _pose.is_empty():
		return _pose
	return &"walk" if velocity.length() > 6.0 else &"idle"


## What it holds, as the server names it: only ever the game's own items, by their ids.
func _hold(state: Dictionary) -> void:
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	if catalogue == null:
		return
	weapon = _held(catalogue, state.get("w", ""))
	shield = _held(catalogue, state.get("s", ""))
	var light: ItemDefinition = _held(catalogue, state.get("l", ""))
	light_item = light as LightItem if light is LightItem else null


static func _held(catalogue: ItemCatalogue, id: Variant) -> ItemDefinition:
	var named: String = str(id)
	if named.is_empty() or named.length() > 64:
		return null
	return catalogue.find_definition(StringName(named))


func is_carrying_torch() -> bool:
	return light_item != null


func is_guarding() -> bool:
	return _guarding
