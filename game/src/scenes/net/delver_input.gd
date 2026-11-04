class_name DelverInput
extends Node
## What a player asks of their delver, tick by tick, online (decisions 0053 and 0055).
##
## Owned by the player's machine, which fills it from the keyboard before every network tick;
## Netfox carries it to the instance server, and nowhere else. Every value is a level or a count
## rather than a press: steering, whether sprint, attack and block are held, whether the torch
## should burn, how many dodges have ever been asked for. A lost packet then costs a tick of
## lateness and never a missed or doubled press, and the server takes none of it on trust (see
## [DelverStep] and [DelverActions]).

## Where the player is steering, as the offline delver reads it.
var steer: Vector2 = Vector2.ZERO
## Whether sprint is held.
var sprint: bool = false
## Whether the player wants their torch burning.
var torch_on: bool = true
## Whether the attack key is held: a tap is the light swing, a hold the heavy one.
var attack: bool = false
## Whether the block key is held.
var block: bool = false
## How many dodges have been asked for, ever: one more for each press of the dodge key.
var dodges: int = 0
## Which way a bow is aimed: from the delver to the floor under the pointer, as a unit vector, or
## nought for the way it faces. A level like the rest; the server makes a unit of it again rather
## than trusting its length. Decision 0070.
var aim: Vector2 = Vector2.ZERO
## Which of the focus's spells is chosen, counted round by the server, and whether the meditation
## key is held. Decision 0071.
var spell: int = 0
var meditate: bool = false

## Whether the keyboard steers: false while a menu has the keys, and on every machine but the
## owner's, which never reads anything into this.
var enabled: bool = true

## Whether something other than the keyboard fills it, as a test's scripted player does: the
## values are then left as they were set.
var scripted: bool = false

## A tap of the attack key shorter than a tick still counts as held for one, so it swings.
var _attack_tapped: bool = false


func _ready() -> void:
	NetworkTime.before_tick_loop.connect(_gather)


func _exit_tree() -> void:
	if NetworkTime.before_tick_loop.is_connected(_gather):
		NetworkTime.before_tick_loop.disconnect(_gather)


## Flips whether the torch should burn, for the torch key.
func toggle_torch() -> void:
	torch_on = not torch_on


## Asks for a dodge, for the dodge key or a script.
func ask_dodge() -> void:
	dodges += 1


func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority() or scripted or not enabled:
		return
	if event.is_action_pressed("attack"):
		_attack_tapped = true
	elif event.is_action_pressed("dodge"):
		ask_dodge()
	elif event.is_action_pressed("spell_next"):
		spell += 1
	elif event.is_action_pressed("spell_previous"):
		spell -= 1


func _gather() -> void:
	if not is_multiplayer_authority() or scripted:
		return
	if not enabled:
		steer = Vector2.ZERO
		sprint = false
		attack = false
		block = false
		meditate = false
		_attack_tapped = false
		return
	steer = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	sprint = Input.is_action_pressed("sprint")
	attack = Input.is_action_pressed("attack") or _attack_tapped
	_attack_tapped = false
	block = Input.is_action_pressed("block")
	meditate = Input.is_action_pressed("meditate")
	aim = _pointer_aim()


## From the delver to the floor under the pointer, or nought where there is no floor drawn.
func _pointer_aim() -> Vector2:
	var delver: Node2D = get_parent() as Node2D
	if delver == null or not is_inside_tree() or WorldView.find(self) == null:
		return Vector2.ZERO
	var under: Vector2 = WorldView.to_plane_from_screen(self, get_viewport().get_mouse_position())
	var towards: Vector2 = under - delver.global_position
	return towards.normalized() if towards.length() >= 1.0 else Vector2.ZERO
