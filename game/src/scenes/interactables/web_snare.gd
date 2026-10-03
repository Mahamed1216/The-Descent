class_name WebSnare
extends Trap
## A web strung across the floor of the Spider Abyss: walked into, it holds whoever walked
## into it, slowed to a crawl and unable to dodge, until it gives; then it is torn.
##
## Not a blow, so it costs no health and no footing: it holds, and whatever spun it is
## usually close by. Only a delver is held: the spiders that spin them cross their own webs
## freely. Whole, it is a pale wheel of thread that catches a torch; torn, a few broken
## spokes, so it reads by its shape like any trap.

## How long it holds, in seconds, and how much of their speed the held keep meanwhile.
@export_range(0.1, 10.0, 0.1) var hold_seconds: float = 2.5
@export_range(0.0, 1.0, 0.05) var keeps: float = 0.25


func spring(victim: Node) -> void:
	if not is_armed():
		return
	_armed = false
	var player: Player = victim as Player
	if player != null and player.snare.catch(hold_seconds, keeps):
		player.tell("You are caught in a web.")
	elif player != null:
		player.tell("You tear through a web.")
	Log.info("Trap", "%s torn" % name)
	triggered.emit(victim)
	_visual.queue_redraw()


## Whole, a wheel of thread; torn, a few broken spokes.
func drawn_fixtures() -> Array[StringName]:
	return [&"web_armed"] if is_armed() else [&"web_torn"]
