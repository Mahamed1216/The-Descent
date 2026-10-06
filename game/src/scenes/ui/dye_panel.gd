class_name DyePanel
extends Control
## The dyer's tray: every dye, its colour and its price, and washing a dye out. Decision 0040.
##
## Draws and forwards and decides nothing; the hub pays and colours the item. Opened over the
## camp with an item in hand, closed by choosing, by Escape, or by the same key again.

## Emitted when a dye is chosen for the item in hand.
signal dye_chosen(dye: DyeDefinition)
## Emitted when washing the item's dye out is chosen.
signal wash_chosen
## Emitted when the tray is closed without a choice.
signal closed

const ROW: float = 20.0
const TOP: float = 46.0
## Opaque: at 0.97 the camp's brightest words showed through the tray.
const COLOUR_PANEL: Color = Color(0.07, 0.065, 0.085, 1.0)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.30, 1.0)
const COLOUR_ROW: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_ROW_HOVER: Color = Color(0.2, 0.19, 0.23, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_COIN: Color = Color(0.80, 0.86, 0.95, 1.0)

var _book: DyeBook = null
var _item: ItemInstance = null
var _hovered: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## Opens the tray for [param item].
func open(item: ItemInstance, book: DyeBook) -> void:
	_item = item
	_book = book
	_hovered = -1
	visible = true
	queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


## Where row [param index] is: the dyes in order, then the wash.
func row_rect(index: int) -> Rect2:
	return Rect2(12.0, TOP + float(index) * ROW, size.x - 24.0, ROW - 2.0)


## The row under [param point], or -1.
func row_at(point: Vector2) -> int:
	var count: int = _rows()
	for index in count:
		if row_rect(index).has_point(point):
			return index
	return -1


func _rows() -> int:
	return 0 if _book == null else _book.dyes.size() + 1


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_hovered = row_at(motion.position)
		queue_redraw()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	accept_event()
	if click.button_index == MOUSE_BUTTON_RIGHT:
		close()
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	var index: int = row_at(click.position)
	if index < 0:
		return
	if index == _book.dyes.size():
		wash_chosen.emit()
	else:
		dye_chosen.emit(_book.dyes[index])
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("dye_item"):
		get_viewport().set_input_as_handled()
		close()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOUR_PANEL, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOUR_FRAME, false, 2.0)
	if _book == null or _item == null:
		return
	PixelText.draw(self, "THE DYER", Vector2(12.0, 8.0), COLOUR_TEXT)
	PixelText.draw(self, _fit(_item.get_display_name(), 22), Vector2(12.0, 24.0), COLOUR_FAINT)
	for index in _book.dyes.size():
		var dye: DyeDefinition = _book.dyes[index]
		var row: Rect2 = row_rect(index)
		draw_rect(row, COLOUR_ROW_HOVER if index == _hovered else COLOUR_ROW, true)
		draw_rect(
			Rect2(row.position + Vector2(4.0, 3.0), Vector2(12.0, 12.0)), dye.colour.clamp(), true
		)
		var ink: Color = ItemRarity.COLOURS[clampi(dye.rarity, 0, ItemRarity.COLOURS.size() - 1)]
		var worn: bool = _item.dye == dye.id
		PixelText.draw(
			self, dye.display_name, row.position + Vector2(22.0, 1.0), COLOUR_FAINT if worn else ink
		)
		PixelText.draw_right(
			self,
			"worn" if worn else "%d coin" % dye.price,
			Vector2(row.end.x - 4.0, row.position.y + 1.0),
			COLOUR_FAINT if worn else COLOUR_COIN
		)
	var wash: Rect2 = row_rect(_book.dyes.size())
	var washing: int = _book.dyes.size()
	draw_rect(wash, COLOUR_ROW_HOVER if washing == _hovered else COLOUR_ROW, true)
	PixelText.draw(self, "Wash it out", wash.position + Vector2(22.0, 1.0), COLOUR_TEXT)
	PixelText.draw_right(
		self, "free", Vector2(wash.end.x - 4.0, wash.position.y + 1.0), COLOUR_FAINT
	)


static func _fit(text: String, most: int) -> String:
	return text if text.length() <= most else text.substr(0, most - 1) + "."
