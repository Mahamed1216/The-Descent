class_name PaperDoll
extends Control
## The body a delver's gear is worn on: a box for every slot, laid out in the shape of
## the person wearing them, in the manner of Diablo's character screen.
##
## What is worn is drawn in its box at its own size, with its rarity behind it as the pack
## draws it, and an empty box holds a faint shape of what belongs there, so the doll shows
## at a glance what is missing. It turns a point into a slot for the screen to act on;
## what a slot will take is [Loadout]'s to decide.

## Emitted when a slot's box is clicked.
signal slot_pressed(slot: int)
## Emitted when the pointer moves onto another slot, or off them all.
signal hovered_slot_changed(slot: int)

## A point over no slot.
const NO_SLOT: int = -1

## Each slot's box, in pixels from the doll's corner: the head at the top and the feet at
## the bottom, the weapon and the off hand either side of the body, and each box the size
## of the largest thing that goes in it.
const BOXES: Dictionary = {
	ItemSlot.Slot.BACK: Rect2(0, 0, 44, 44),
	ItemSlot.Slot.HEAD: Rect2(60, 0, 44, 44),
	ItemSlot.Slot.ACCESSORY: Rect2(120, 0, 44, 44),
	ItemSlot.Slot.WEAPON: Rect2(0, 56, 44, 88),
	ItemSlot.Slot.CHEST: Rect2(60, 56, 44, 66),
	ItemSlot.Slot.OFFHAND: Rect2(120, 56, 44, 88),
	ItemSlot.Slot.LEGS: Rect2(60, 134, 44, 44),
	ItemSlot.Slot.HANDS: Rect2(0, 156, 44, 44),
	ItemSlot.Slot.LIGHT: Rect2(120, 156, 44, 44),
	ItemSlot.Slot.FEET: Rect2(60, 190, 44, 44),
}

## What an empty box shows faintly, so it is plain what goes there.
const GHOSTS: Dictionary = {
	ItemSlot.Slot.BACK: &"knight_mantle",
	ItemSlot.Slot.HEAD: &"knight_helm",
	ItemSlot.Slot.ACCESSORY: &"pallid_seal",
	ItemSlot.Slot.WEAPON: &"iron_sword",
	ItemSlot.Slot.CHEST: &"knight_cuirass",
	ItemSlot.Slot.OFFHAND: &"bone_buckler",
	ItemSlot.Slot.LEGS: &"knight_greaves",
	ItemSlot.Slot.HANDS: &"knight_gauntlets",
	ItemSlot.Slot.LIGHT: &"bone_lantern",
	ItemSlot.Slot.FEET: &"knight_sabatons",
}

## What each slot is called under the doll while the pointer is over it, by
## [enum ItemSlot.Slot]. The boxes carry no words: at this size a name would not fit in
## one, and the faint shape in an empty box says most of it.
const TITLES: Array[String] = [
	"Weapon", "Off hand", "Head", "Chest", "Hands", "Legs", "Feet", "Back", "Accessory", "Light"
]

const COLOUR_BOX: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_FRAME: Color = Color(0.26, 0.24, 0.28, 1.0)
const COLOUR_GHOST: Color = Color(0.3, 0.29, 0.34, 0.5)
const COLOUR_ITEM_EDGE: Color = Color(0.05, 0.04, 0.06, 1.0)
const COLOUR_RARITY_ALPHA: float = 0.5
const COLOUR_HOVER: Color = Color(0.92, 0.9, 0.86, 0.22)
const COLOUR_FITS: Color = Color(0.45, 0.78, 0.45, 0.45)
const COLOUR_BLOCKED: Color = Color(0.86, 0.3, 0.28, 0.45)

var _loadout: Loadout = null
var _cursor: InventoryCursor = null
var _hovered: int = NO_SLOT


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = doll_size()
	size = custom_minimum_size


## Binds what is worn and the hand acting on it.
func setup(loadout: Loadout, cursor: InventoryCursor) -> void:
	_loadout = loadout
	_cursor = cursor
	queue_redraw()


## How much room the whole doll takes.
static func doll_size() -> Vector2:
	var whole: Rect2 = Rect2()
	for slot: int in BOXES:
		whole = whole.merge(BOXES[slot])
	return whole.size


## Where [param slot]'s box is, in the doll's own pixels.
func slot_rect(slot: int) -> Rect2:
	return BOXES.get(slot, Rect2())


## The slot whose box holds [param local], or [constant NO_SLOT].
func slot_at(local: Vector2) -> int:
	for slot: int in BOXES:
		if (BOXES[slot] as Rect2).has_point(local):
			return slot
	return NO_SLOT


## The slot under the pointer, or [constant NO_SLOT].
func get_hovered_slot() -> int:
	return _hovered


## What [param slot] is called, or nothing for no slot.
static func title_of(slot: int) -> String:
	return TITLES[slot] if slot >= 0 and slot < TITLES.size() else ""


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_set_hovered(slot_at(motion.position))
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var slot: int = slot_at(click.position)
	if slot != NO_SLOT:
		accept_event()
		slot_pressed.emit(slot)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_set_hovered(NO_SLOT)


func _set_hovered(slot: int) -> void:
	if slot == _hovered:
		return
	_hovered = slot
	hovered_slot_changed.emit(slot)
	queue_redraw()


func _draw() -> void:
	for slot: int in BOXES:
		var box: Rect2 = BOXES[slot]
		draw_rect(box, COLOUR_BOX, true)
		draw_rect(box, COLOUR_FRAME, false, 1.0)
		var worn: ItemInstance = null if _loadout == null else _loadout.get_item(slot)
		if worn != null and worn.definition != null:
			_draw_worn(worn, box)
		else:
			_draw_icon(GHOSTS.get(slot, &""), box, COLOUR_GHOST)
		_draw_hover(slot, box)


## A worn item: its rarity behind it where its icon sits, and its icon.
func _draw_worn(worn: ItemInstance, box: Rect2) -> void:
	var area: Rect2 = _icon_rect(worn.definition.id, box)
	if not area.has_area():
		draw_rect(box.grow(-2.0), ItemRarity.colour_for(worn.rarity), true)
		return
	draw_rect(area.grow(1.0), COLOUR_ITEM_EDGE, true)
	var rarity: Color = ItemRarity.colour_for(worn.rarity)
	rarity.a = COLOUR_RARITY_ALPHA
	draw_rect(area, rarity, true)
	ItemArt.draw(self, worn.definition.id, area, DyeBook.tint_of(worn))


func _draw_icon(id: StringName, box: Rect2, tint: Color) -> void:
	var area: Rect2 = _icon_rect(id, box)
	if area.has_area():
		ItemArt.draw(self, id, area, tint)


## Where [param id]'s icon goes in [param box]: at its own size, which every box is made
## to hold, and in the middle of it.
static func _icon_rect(id: StringName, box: Rect2) -> Rect2:
	var icon: Vector2 = Vector2(ItemPainter.region_of(id).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return Rect2()
	var fit: float = minf(1.0, minf(box.size.x / icon.x, box.size.y / icon.y))
	var drawn: Vector2 = (icon * fit).floor()
	return Rect2((box.position + (box.size - drawn) * 0.5).floor(), drawn)


## The pointer over a box: a plain highlight, or with something in hand whether it belongs
## in this slot.
func _draw_hover(slot: int, box: Rect2) -> void:
	if slot != _hovered:
		return
	if _cursor == null or not _cursor.is_holding():
		draw_rect(box, COLOUR_HOVER, true)
		return
	var fits: bool = (
		_cursor.get_item().get_slot() == slot and Loadout.is_wearable(_cursor.get_item())
	)
	draw_rect(box, COLOUR_FITS if fits else COLOUR_BLOCKED, true)
