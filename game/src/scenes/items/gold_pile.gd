class_name GoldPile
extends Interactable
## Gold lying on the floor: tipped out of a body or an urn, or left in a corner.
##
## Playtesting found piles of what looked like gold that could not be picked up:
## they were candles. This is the real thing. Its name is written over it as
## "Gold (34)" when the player is near, like any loot, and the interact key puts
## it in the run's purse, where it is carried like everything else in the bag:
## banked at the gate and gone with a death.
##
## Concealed like loot, so a pile in an unlit room is found rather than spotted,
## and its name is never written over darkness.

## The colour a pile's name is written in.
const LABEL_COLOUR: Color = Color(0.93, 0.78, 0.38, 1.0)

## How much is in it.
var amount: int = 0

## Which of the floor's declared sources this pile is, when the server decides how much it
## holds; -1 offline. Online its amount is unknown until taken, and the label says so.
var server_index: int = -1

var _taken: bool = false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	add_to_group(FloorLabels.GROUP)
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


## Puts [param gold] on the floor here. Call before or after adding to the tree.
func setup(gold: int) -> void:
	amount = maxi(1, gold)
	prompt = get_prompt(null)


func can_interact(actor: Node) -> bool:
	return not _taken and amount > 0 and super.can_interact(actor)


func get_prompt(_actor: Node) -> String:
	if server_index >= 0:
		return "Take the gold"
	return "Take %d gold" % amount


## What is written over it.
func get_label() -> String:
	if _taken:
		return ""
	return "Gold" if server_index >= 0 else "Gold (%d)" % amount


func get_label_colour() -> Color:
	return LABEL_COLOUR


## How far above its origin the art reaches, so the name sits just over it.
func label_top() -> float:
	return FixturePainter.OFFSETS.get(&"gold", Vector2.ZERO).y


## Puts the gold in the run's purse.
func _on_interact(actor: Node) -> void:
	if RunState.carried == null:
		return
	_taken = true
	if server_index >= 0 and Online.is_online():
		var answer: Dictionary = await Online.claim(server_index)
		if not bool(answer.get("ok", false)):
			_taken = false
			return
		amount = int(answer.get("gold", 0))
	RunState.carried.gold += amount
	if actor != null and actor.has_method("tell"):
		actor.call("tell", "Took %d gold." % amount)
	Log.info("GoldPile", "%d gold taken" % amount)
	# Removed rather than hidden, like any taken item: it would otherwise stay in
	# the interaction search.
	queue_free()


func _on_visual_draw() -> void:
	FixtureArt.draw(_visual, &"gold")
