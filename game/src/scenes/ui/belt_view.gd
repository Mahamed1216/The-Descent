class_name BeltView
extends Control
## The belt, in the pack: a few slots, each with the key that uses it, holding the kind of
## thing that key uses.
##
## A slot holds a kind of item rather than an item: its key uses the first draught in the
## pack, or the first rope, and the slot shows how many of that kind are left, drawn dark
## when there are none. What each slot holds is the player's to choose and is kept in the
## settings, like a key binding; see [method Settings.set_belt_slot].

## Emitted when a slot is clicked.
signal slot_pressed(index: int)
## Emitted when the pointer moves onto another slot, or off them all.
signal hovered_slot_changed(index: int)

## A point over no slot.
const NO_SLOT: int = -1

## One slot, and the room between two.
const BOX: Vector2 = Vector2(30.0, 30.0)
const GAP: float = 10.0

## How far below a slot its key is written.
const KEY_DROP: float = 4.0

const COLOUR_BOX: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_FRAME: Color = Color(0.26, 0.24, 0.28, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.48, 0.46, 0.44, 1.0)
const COLOUR_DRY: Color = Color(0.45, 0.45, 0.5, 1.0)
const COLOUR_HOVER: Color = Color(0.92, 0.9, 0.86, 0.22)

var _kinds: Array[StringName] = []
var _counts: Array[int] = []
var _keys: Array[String] = []
var _hovered: int = NO_SLOT


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = belt_size()
	size = custom_minimum_size


## Shows what each slot holds, how many of each the pack has, and each slot's key.
func show_belt(kinds: Array[StringName], counts: Array[int], keys: Array[String]) -> void:
	_kinds = kinds
	_counts = counts
	_keys = keys
	queue_redraw()


## The kind in slot [param index], or nothing.
func kind_at(index: int) -> StringName:
	return _kinds[index] if index >= 0 and index < _kinds.size() else &""


## How much room the belt takes, its keys written under it included.
static func belt_size() -> Vector2:
	var slots: float = float(GameSettings.BELT_SIZE)
	return Vector2(
		slots * BOX.x + (slots - 1.0) * GAP, BOX.y + KEY_DROP + float(GlyphPainter.LINE_HEIGHT)
	)


## Where slot [param index] is, in the belt's own pixels.
func slot_rect(index: int) -> Rect2:
	return Rect2(Vector2(float(index) * (BOX.x + GAP), 0.0), BOX)


## The slot holding [param local], or [constant NO_SLOT].
func slot_at(local: Vector2) -> int:
	for index in GameSettings.BELT_SIZE:
		if slot_rect(index).has_point(local):
			return index
	return NO_SLOT


## The slot under the pointer, or [constant NO_SLOT].
func get_hovered_slot() -> int:
	return _hovered


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_set_hovered(slot_at(motion.position))
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var index: int = slot_at(click.position)
	if index != NO_SLOT:
		accept_event()
		slot_pressed.emit(index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_set_hovered(NO_SLOT)


func _set_hovered(index: int) -> void:
	if index == _hovered:
		return
	_hovered = index
	hovered_slot_changed.emit(index)
	queue_redraw()


func _draw() -> void:
	for index in GameSettings.BELT_SIZE:
		var box: Rect2 = slot_rect(index)
		draw_rect(box, COLOUR_BOX, true)
		draw_rect(box, COLOUR_FRAME, false, 1.0)
		var kind: StringName = kind_at(index)
		var count: int = _counts[index] if index < _counts.size() else 0
		if kind != &"":
			draw_slot(self, kind, count, box, COLOUR_TEXT, COLOUR_DRY)
		if index == _hovered:
			draw_rect(box, COLOUR_HOVER, true)
		var key: String = _keys[index] if index < _keys.size() else ""
		PixelText.draw(
			self,
			key,
			Vector2(
				box.get_center().x - float(PixelText.width_of(key)) * 0.5, box.end.y + KEY_DROP
			),
			COLOUR_FAINT
		)


## Draws what a belt slot holds into [param box] of [param canvas]: the kind's icon, dark
## when [param count] is nought, and the count in its corner. Shared with the hud, so the
## belt looks the same in the pack and on the floor.
static func draw_slot(
	canvas: CanvasItem, kind: StringName, count: int, box: Rect2, ink: Color, dry: Color
) -> void:
	var icon: Vector2 = Vector2(ItemPainter.region_of(kind).size)
	if icon.x > 0.0 and icon.y > 0.0:
		var room: Vector2 = box.size - Vector2(4.0, 4.0)
		var drawn: Vector2 = (icon * minf(1.0, minf(room.x / icon.x, room.y / icon.y))).floor()
		ItemArt.draw(
			canvas,
			kind,
			Rect2((box.position + (box.size - drawn) * 0.5).floor(), drawn),
			Color.WHITE if count > 0 else dry
		)
	var text: String = "%d" % count
	PixelText.draw_right(
		canvas,
		text,
		Vector2(box.end.x - 1.0, box.end.y - float(GlyphPainter.CELL.y)),
		ink if count > 0 else dry
	)
