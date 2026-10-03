class_name Inscription
extends Interactable
## A piece of the Ancient City's hidden history cut into stone: read, it is learned, and carried
## home in the head like loot in the bag. Brought out alive it goes into the chronicle for
## good; a death takes it with everything else.
##
## Concealed like anything else, so an inscription in a dark room is found, not seen across it.

## What it says.
var entry: LoreEntry = null

var _read: bool = false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	prompt = get_prompt(null)
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


func can_interact(actor: Node) -> bool:
	return super.can_interact(actor) and entry != null


func get_prompt(_actor: Node) -> String:
	return "Read the inscription" if not _read else "Read it again"


## Whether it has been read this run.
func is_read() -> bool:
	return _read


func _on_interact(actor: Node) -> void:
	var first: bool = not _read
	_read = true
	prompt = get_prompt(actor)
	if actor != null and actor.has_method(&"tell"):
		actor.call(&"tell", "%s: %s" % [entry.title, entry.text])
	if first and RunState.carried != null and not RunState.carried.discoveries.has(entry.id):
		RunState.carried.discoveries.append(entry.id)
	_visual.queue_redraw()


func _on_visual_draw() -> void:
	FixtureArt.draw(_visual, &"inscription")
