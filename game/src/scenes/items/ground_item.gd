class_name GroundItem
extends Interactable
## An item lying on the floor, waiting to be picked up.
##
## The single way an item enters a bag. Corpses and urns do not hand loot over
## directly; they scatter it here, so there is one code path where inventory
## space is enforced and one place where a refusal has to be explained.
##
## Carries a [Concealable] like anything else worth knowing about: loot in an
## unlit room has to be found rather than spotted across a black screen. The name
## written over it on screen follows the same rule, because [FloorLabels] only
## labels an item this node is showing: the information is the reward for having
## looked.
##
## Held rather than exported, because an [ItemInstance] is a rolled result rather
## than authored content. Nothing in the editor can place one.

## Emitted when the item is taken. The node frees itself immediately after.
signal taken(actor: Node, item: ItemInstance)
## Emitted when a pick up is refused for want of space.
signal refused(actor: Node)

## Every item lying on a floor, so whatever labels them can find them.
const GROUP: StringName = &"ground_item"

## The most room an item takes on the floor, in pixels.
##
## A tile. An item is drawn as its own icon, and the icons are painted at the size
## of the pack's cells, where a sword is three cells long: at that size a sword on
## the floor would be as tall as the delver standing over it. Anything bigger is
## drawn smaller to fit, and anything smaller keeps its size, since a ring shrunk
## further is the thing nobody could see.
const FLOOR_BOX: Vector2 = Vector2(32.0, 32.0)

## How wide the shadow under an item is, against the width it is drawn at.
const SHADOW_SPREAD: float = 1.1

var _item: ItemInstance = null
var _taken: bool = false
var _shadow: ContactShadow = null

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(FloorLabels.GROUP)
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


func get_prompt(_actor: Node) -> String:
	return "Take" if _item == null else "Take %s" % _item.get_display_name()


## The name written over the item on screen.
func get_label() -> String:
	return "" if _item == null else _item.get_display_name()


## The colour that name is written in: the item's rarity, so whether a detour is
## worth the noise can be read before walking over.
func get_label_colour() -> Color:
	return ItemRarity.colour_for(ItemRarity.Tier.COMMON if _item == null else _item.rarity)


## How far above its origin the art reaches, so its name sits just over it.
func label_top() -> float:
	var art: StringName = drawn_art()
	if art == &"drop":
		return FixturePainter.OFFSETS.get(&"drop", Vector2.ZERO).y
	return floor_rect(art).position.y


## What is drawn on the floor: the item's own icon, or the tied bundle for an item
## nobody has painted yet, so a new item looks unfinished rather than invisible.
func drawn_art() -> StringName:
	if _item == null or _item.definition == null:
		return &""
	return _item.definition.id if ItemArt.has_icon(_item.definition.id) else &"drop"


## Where the icon of [param id] is drawn on the floor, around the item's origin.
##
## Fitted into [constant FLOOR_BOX] and kept to its own proportions, with its
## bottom edge on the origin, so the item sorts against the bodies around it by
## where it touches the ground.
static func floor_rect(id: StringName) -> Rect2:
	var icon: Vector2 = Vector2(ItemPainter.region_of(id).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return Rect2()
	var fit: float = minf(1.0, minf(FLOOR_BOX.x / icon.x, FLOOR_BOX.y / icon.y))
	var drawn: Vector2 = (icon * fit).round()
	return Rect2(Vector2(-floorf(drawn.x * 0.5), -drawn.y), drawn)


## Tries to give the item to [param actor]'s bag.
##
## A full bag refuses rather than destroying the item, and says so. Being over
## capacity is not a refusal: weight slows an actor down, it does not stop them
## picking something up, and whether to carry it out is their decision.
func _on_interact(actor: Node) -> void:
	var equipment: Equipment = _find_equipment(actor)
	# Named before it is taken: arrows gathered into a bundle carried hold none afterwards.
	var name_taken: String = _item.get_display_name()
	if equipment == null or not equipment.try_pick_up(_item):
		Log.info("GroundItem", "%s refused: no room" % name_taken)
		_tell(actor, "No room in the bag.")
		refused.emit(actor)
		return

	var taken_item: ItemInstance = _item
	_taken = true
	_item = null
	_tell(actor, "Took %s" % name_taken)
	taken.emit(actor, taken_item)
	# Removed rather than hidden: a taken item is gone from the world, and
	# leaving it in the tree would keep it in the interaction search.
	queue_free()


func _tell(actor: Node, text: String) -> void:
	if actor != null and actor.has_method("tell"):
		actor.call("tell", text)


func _find_equipment(actor: Node) -> Equipment:
	if actor == null:
		return null
	return actor.get_node_or_null("Equipment") as Equipment


func _refresh() -> void:
	prompt = get_prompt(null)
	var art: StringName = drawn_art()
	if art != &"" and art != &"drop":
		if _shadow == null:
			_shadow = ContactShadow.attach(self, 1.0)
		_shadow.width = maxf(12.0, floor_rect(art).size.x * SHADOW_SPREAD)
	_visual.queue_redraw()


func _on_visual_draw() -> void:
	var art: StringName = drawn_art()
	if art == &"":
		return
	if art == &"drop":
		# A tied bundle in the colour of what is in it, for an item with no icon.
		FixtureArt.draw(_visual, &"drop", ItemRarity.colour_for(_item.rarity))
		return
	ItemArt.draw(_visual, art, floor_rect(art), DyeBook.tint_of(_item))
