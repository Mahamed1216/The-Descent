class_name LootUrn
extends LootSource
## A catacomb burial urn, and the only loot on a floor that nothing had to die
## for.
##
## Searching one is loud. The design bible wants greed to be audible, so an urn
## announces itself on the [NoiseBus] the moment it is opened: taking the detour
## is a decision about who hears you, not a free reward for walking past.
##
## Everything about the loot itself lives in [LootSource]. This adds the noise
## and the pot.

## How far the sound of a lid coming off carries. Louder than a walk and quieter
## than a sprint, so it draws whatever is already in the room without calling the
## whole floor.
const SEARCH_LOUDNESS: float = 384.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


func _on_interact(actor: Node) -> void:
	NoiseBus.announce(self, global_position, SEARCH_LOUDNESS, &"search")
	super._on_interact(actor)
	_visual.queue_redraw()


func _on_marked() -> void:
	if is_node_ready():
		_visual.queue_redraw()


## A searched urn is cracked open rather than merely a different colour, so a floor
## can be read at a glance without reopening everything on it.
func drawn_fixtures() -> Array[StringName]:
	return [&"urn_spent"] if is_searched() else [&"urn"]


func _on_visual_draw() -> void:
	for kind in drawn_fixtures():
		FixtureArt.draw(_visual, kind)
