class_name InstanceBots
extends Node
## Players the instance server makes for itself, for measuring how hard it works (decision 0059).
## Only with its test hooks on, never in production.
##
## Each bot is a player in every way the server's work counts: a delver it simulates, a party, a
## torch, and a look taken for it as often as for anybody, though what it sees is told to nobody.
## Bots walk wide squares about their entrances, as the load test's players do. A load test of
## eighteen game processes on one machine measures the machine; bots let it measure the server,
## with a few real players beside them to say what they are told.

## How long each side of a bot's square takes, in seconds.
const SIDE_SECONDS: float = 1.5
const SIDES: Array[Vector2] = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]

var _server: InstanceServer = null
var _bots: Array[InstancePlayer] = []
var _walked: float = 0.0


## Makes [param count] bots in [param server]'s instance, three to a party.
func setup(server: InstanceServer, count: int) -> void:
	_server = server
	for index in count:
		_bots.append(server.add_bot(index))
	Log.warn("Instance", "%d bots walk the floor, for measuring" % count)
	NetworkTime.before_tick_loop.connect(_steer)


func _exit_tree() -> void:
	if NetworkTime.before_tick_loop.is_connected(_steer):
		NetworkTime.before_tick_loop.disconnect(_steer)


## Each bot steers along its square, each starting on a side of its own.
func _steer() -> void:
	_walked += NetworkTime.ticktime
	var side: int = int(_walked / SIDE_SECONDS)
	for index in _bots.size():
		var bot: InstancePlayer = _bots[index]
		if bot.delver == null or bot.ended:
			continue
		var input: DelverInput = bot.delver.get_node("Input") as DelverInput
		input.steer = SIDES[(side + index) % SIDES.size()]
		input.torch_on = true
