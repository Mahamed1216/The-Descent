class_name GroundItem
extends Interactable
## An item lying on the floor, waiting to be picked up.
##
## The single way an item enters a bag. Corpses and urns do not hand loot over
## directly; they scatter it here, so there is one code path where inventory
## space is enforced and one place where a refusal has to be explained.
##
## Carries a [Concealable] like anything else worth knowing about: loot in an
## unlit room has to be found rather than spotted across a black screen. That is
## also why the glyph is drawn in the rarity colour only once it can be seen at
## all — the information is the reward for having looked.
##
## Held rather than exported, because an [ItemInstance] is a rolled result rather
## than authored content. Nothing in the editor can place one.

## Emitted when the item is taken. The node frees itself immediately after.
signal taken(actor: Node, item: ItemInstance)
## Emitted when a pick up is refused for want of space.
signal refused(actor: Node)

const GLYPH_SIZE: Vector2 = Vector2(28.0, 28.0)

var _item: ItemInstance = null
var _taken: bool = false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_refresh()


## Puts [param instance] on the floor. Call before or after adding to the tree.
func setup(instance: ItemInstance) -> void:
	_item = instance
	if is_node_ready():
		_refresh()


## What is lying here, or [code]null[/code] once taken.
func get_item() -> ItemInstance:
	return _item


func can_interact(actor: Node) -> bool:
	return not _taken and _item != null and super.can_interact(actor)


## Tries to give the item to [param actor]'s bag.
##
## A full bag refuses rather than destroying the item, and the prompt says so.
## Being over capacity is not a refusal: weight slows an actor down, it does not
## stop them picking something up, and whether to carry it out is their decision.
func _on_interact(actor: Node) -> void:
	var equipment: Equipment = _find_equipment(actor)
	if equipment == null or not equipment.try_pick_up(_item):
		prompt = "Bag full"
		Log.info("GroundItem", "%s refused: no room" % _item.get_display_name())
		refused.emit(actor)
		return

	var taken_item: ItemInstance = _item
	_taken = true
	_item = null
	taken.emit(actor, taken_item)
	# Removed rather than hidden: a taken item is gone from the world, and
	# leaving it in the tree would keep it in the interaction search.
	queue_free()


func _find_equipment(actor: Node) -> Equipment:
	if actor == null:
		return null
	return actor.get_node_or_null("Equipment") as Equipment


func _refresh() -> void:
	prompt = "Take" if _item == null else "Take %s" % _item.get_display_name()
	_visual.queue_redraw()


func _on_visual_draw() -> void:
	if _item == null:
		return

	# A tied bundle, in the colour of what is in it: rarity is readable on the
	# floor, so deciding whether a detour is worth the noise does not require
	# picking the thing up first.
	FixtureArt.draw(_visual, &"drop", ItemRarity.colour_for(_item.rarity))
