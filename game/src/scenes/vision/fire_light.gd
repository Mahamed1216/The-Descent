class_name FireLight
extends RefCounted
## Light given off by fire that is not a torch or a brazier: a jet of flame bursting from the
## floor, an ember spat across a room.
##
## Fire is light, and the darkness rule counts it as light: a room a jet of flame bursts in is
## lit for as long as it burns, and only then. So it is a [Torch] in everything but its
## picture, registered with the darkness like any torch, so what it lights and what the game
## reveals cannot disagree, and drawn by whatever burns rather than by itself.

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"

## The colour of open fire: redder than a torch.
const FIRE: Color = Color(1.0, 0.55, 0.25)


## A light of [param reach] pixels in [param colour], burning under [param parent] where it
## stands, with no picture of its own.
static func kindle(parent: Node, reach: float, colour: Color = FIRE) -> Torch:
	var torch: Torch = (load(TORCH_SCENE) as PackedScene).instantiate()
	var visual: Node = torch.get_node_or_null("Visual")
	if visual != null:
		torch.remove_child(visual)
		visual.free()
	torch.name = "FireLight"
	torch.carried_flame = &""
	torch.radius = reach
	torch.colour = colour
	parent.add_child(torch)
	return torch
