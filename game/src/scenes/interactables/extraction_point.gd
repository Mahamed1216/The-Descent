class_name ExtractionPoint
extends Interactable
## The way out of a floor.
##
## The design bible makes extraction the moment a run's value becomes real: loot
## is only yours once you are through the gate. Phase 6 adds the rules that make
## that tense, such as gates that open periodically, need an item, or take only
## one player. Phase 3 delivers the reachable gate itself.
##
## Deliberately NOT concealed. An extraction point is architecture, not
## information: the design bible says players do not automatically know where
## extraction is, and they do not, because it is only visible once they have
## light and line of sight to it like any other wall.

## Emitted when a run is extracted through this gate.
signal extracted(actor: Node)

const SIZE: Vector2 = Vector2(112.0, 144.0)

## Whether the gate is usable. Phase 6 drives this from an extraction rule.
@export var open: bool = true

## Whether this gate has already taken someone out.
##
## A gate that answers twice is how a run gets extracted twice, and the roadmap
## makes "duplicate extraction cannot duplicate items" a Phase 6 acceptance
## criterion. [method RunState.end_run] already ignores the second call, but the
## signal is what the stash will hang on, so the gate refuses rather than
## relying on everything downstream being idempotent.
var _used: bool = false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


## Whether this gate has been used.
func is_used() -> bool:
	return _used


func can_interact(actor: Node) -> bool:
	return open and not _used and super.can_interact(actor)


func _on_interact(actor: Node) -> void:
	_used = true
	Log.info("Extraction", "run extracted on floor %d" % RunState.floor_number)
	RunState.end_run(true)
	extracted.emit(actor)


## The arch, and the light standing in it only while the gate is open. A veil on a
## spent gate would say a way out is there when it is not.
func drawn_fixtures() -> Array[StringName]:
	var drawn: Array[StringName] = [&"portal"]
	if open:
		drawn.append(&"portal_veil")
	return drawn


func _on_visual_draw() -> void:
	for kind in drawn_fixtures():
		FixtureArt.draw(_visual, kind)
