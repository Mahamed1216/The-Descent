class_name DelverInput
extends Node
## What a player asks of their delver, tick by tick, online (decision 0053).
##
## Owned by the player's machine, which fills it from the keyboard before every network tick;
## Netfox carries it to the instance server, and nowhere else. Every value is a level rather than
## a press: steering, whether sprint is held, whether the torch should burn. A lost packet then
## costs a tick of lateness and never a missed or doubled press, and the server takes none of it
## on trust (see [DelverStep]).

## Where the player is steering, as the offline delver reads it.
var steer: Vector2 = Vector2.ZERO
## Whether sprint is held.
var sprint: bool = false
## Whether the player wants their torch burning.
var torch_on: bool = true

## Whether the keyboard steers: false while a menu has the keys, and on every machine but the
## owner's, which never reads anything into this.
var enabled: bool = true

## Whether something other than the keyboard fills it, as a test's scripted player does: the
## values are then left as they were set.
var scripted: bool = false


func _ready() -> void:
	NetworkTime.before_tick_loop.connect(_gather)


func _exit_tree() -> void:
	if NetworkTime.before_tick_loop.is_connected(_gather):
		NetworkTime.before_tick_loop.disconnect(_gather)


## Flips whether the torch should burn, for the torch key.
func toggle_torch() -> void:
	torch_on = not torch_on


func _gather() -> void:
	if not is_multiplayer_authority() or scripted:
		return
	if not enabled:
		steer = Vector2.ZERO
		sprint = false
		return
	steer = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	sprint = Input.is_action_pressed("sprint")
