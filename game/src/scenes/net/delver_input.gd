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


func _gather() -> void:
	if not is_multiplayer_authority() or scripted:
		return
	if not enabled:
		steer = Vector2.ZERO
		sprint = false
		attack = false
		block = false
		_attack_tapped = false
		return
	steer = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	sprint = Input.is_action_pressed("sprint")
	attack = Input.is_action_pressed("attack") or _attack_tapped
	_attack_tapped = false
	block = Input.is_action_pressed("block")
