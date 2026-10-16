class_name RemoteCreature
extends Node2D
## A creature, as a player sees it online (decision 0055).
##
## There only while it is in sight, which the instance server decides, and once dead, a body
## remembered where it fell. Where the server last said, drawn a few ticks behind it so it moves
## smoothly between its words, as a [RemoteDelver] is. No body to collide with and no mind: what
## it does, the server decides, and this only shows it.
##
## The 3D view draws it as it draws a creature offline, asking the same questions of it: what it
## is, which way it faces, whether it is swinging and with what, how high it hangs.

## How far behind the server's newest word it is drawn, in network ticks.
const BEHIND_TICKS: float = 4.0
const KEPT: int = 16

## Every creature the game has, by id, read once.
static var _known: Dictionary = {}

## What it is, its state as offline, and what the 3D view asks of it.
var definition: EnemyDefinition = null
var state: Enemy.State = Enemy.State.IDLE
var velocity: Vector2 = Vector2.ZERO
var lift: float = 0.0
var dormant: bool = false
var swing_timing: Vector3 = Vector3(-1.0, 0.0, 0.0)
var current_attack: AttackDefinition = null
## How much health it has left, as a share, for its bar.
var health: float = 1.0
## Whether it has been searched, once dead.
var searched: bool = false
## Whether it was dead when it first came into sight: a body found lying, which was never seen to
## fall and is not drawn falling.
var found_dead: bool = false

var _facing: Vector2 = Vector2.DOWN
## The server's words, oldest first: [tick, position, velocity].
var _words: Array = []


## The creature called [param id], or null for one the game does not have: never loaded from a
## path the server names, only found among the game's own.
static func definition_of(id: String) -> EnemyDefinition:
	if _known.is_empty():
		for config: FloorConfig in BiomeLadder.load_default().biomes:
			for creature in config.creatures:
				if creature != null:
					_known[String(creature.id)] = creature
		for path in FloorBuilder.ENEMY_ROSTER:
			var creature: EnemyDefinition = load(path) as EnemyDefinition
			_known[String(creature.id)] = creature
	return _known.get(id, null)


func _ready() -> void:
	var look: CreatureLook = CreatureLook.new()
	look.name = "Visual"
	add_child(look)


## Takes what the server says of it as of network tick [param tick]. An older word than the newest
## is ignored: it was overtaken on the way.
func take(tick: int, said: Dictionary) -> void:
	if definition == null:
		definition = definition_of(str(said.get("d", "")))
	var at: Vector2 = Vector2(float(said.get("x", position.x)), float(said.get("y", position.y)))
	if said.get("dead", false):
		# Dead in the first word of it: it fell out of sight.
		if _words.is_empty() and state != Enemy.State.DEAD:
			found_dead = true
		state = Enemy.State.DEAD
		searched = bool(said.get("searched", false))
		swing_timing = Vector3(-1.0, 0.0, 0.0)
		current_attack = null
		velocity = Vector2.ZERO
		_words.clear()
		position = at
		return
	state = clampi(int(said.get("st", 0)), 0, Enemy.State.size() - 1) as Enemy.State
	health = clampf(float(said.get("h", 1.0)), 0.0, 1.0)
	lift = clampf(float(said.get("lift", 0.0)), 0.0, 1.0)
	dormant = bool(said.get("dormant", false))
	var timing: Variant = said.get("sw")
	swing_timing = timing if timing is Vector3 else Vector3(-1.0, 0.0, 0.0)
	current_attack = _attack_of(int(said.get("atk", 0)))
	var facing: Vector2 = Vector2(float(said.get("fx", 0.0)), float(said.get("fy", 1.0)))
	if facing.is_finite() and not facing.is_zero_approx():
		_facing = facing.normalized()
	var moving: Vector2 = Vector2(float(said.get("vx", 0.0)), float(said.get("vy", 0.0)))
	if _words.is_empty():
		position = at
	elif tick <= int(_words.back()[0]):
		return
	_words.append([tick, at, moving])
	while _words.size() > KEPT:
		_words.pop_front()


func _process(_delta: float) -> void:
	if _words.is_empty() or state == Enemy.State.DEAD:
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


func get_facing_vector() -> Vector2:
	return _facing


## How long ago it began to fall, in seconds, as far as this player can tell: long ago for a body
## found lying, and only now for one seen to die.
func fallen_for() -> float:
	return INF if found_dead else 0.0


## Whether it is a body that can be searched.
func can_be_searched() -> bool:
	return state == Enemy.State.DEAD and not searched


## What pressing the interact key over it would do, for the prompt.
func get_prompt(_actor: Node) -> String:
	if not can_be_searched() or definition == null:
		return ""
	return "Search %s" % definition.display_name


func _attack_of(which: int) -> AttackDefinition:
	if definition == null or which == 0:
		return null
	return definition.close_attack if which == 2 else definition.attack
