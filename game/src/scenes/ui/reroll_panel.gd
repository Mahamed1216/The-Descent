class_name RerollPanel
extends Control
## The re-roll bench: the item in hand as it is, how many re-rolls it has left and what the next
## costs, and after a re-roll, how it was beside how it is now.
##
## Draws and forwards and decides nothing; the camp pays and the server, or offline [Reroll],
## draws the new affixes. Opened over the camp with gear in hand, closed by Escape, a right
## click or the same key again. A re-roll spends coin and cannot be undone, so it takes two
## clicks: the first says what it will cost.

## Emitted when a re-roll is chosen and confirmed for the item in hand.
signal reroll_chosen
## Emitted when the bench is closed.
signal closed

## Opaque: at even 0.98 the camp's brightest words showed through the bench.
const COLOUR_PANEL: Color = Color(0.07, 0.065, 0.085, 1.0)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.30, 1.0)
const COLOUR_ROW: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_ROW_HOVER: Color = Color(0.2, 0.19, 0.23, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_GOOD: Color = Color(0.55, 0.85, 0.50, 1.0)
const COLOUR_WORSE: Color = Color(0.88, 0.52, 0.30, 1.0)
const COLOUR_COIN: Color = Color(0.80, 0.86, 0.95, 1.0)

## The button, and the two columns: the item as it is (or was), and as it came out.
const BUTTON: Rect2 = Rect2(12.0, 262.0, 536.0, 26.0)
const LEFT_COLUMN: float = 12.0
const RIGHT_COLUMN: float = 288.0
## Below the three lines of explanation, with a gap.
const COLUMNS_AT: float = 110.0
const LINE: float = 18.0
## The most affixes a column lists; no band rolls more.
const MOST_AFFIXES: int = 5

var _item: ItemInstance = null
var _armed: bool = false
var _hover: Vector2 = Vector2(-1.0, -1.0)
## The item as it was before the last re-roll, while its result is shown: quality, affixes,
## value. Empty before any re-roll.
var _before: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## Opens the bench for [param item].
func open(item: ItemInstance) -> void:
	_item = item
	_armed = false
	_before = {}
	visible = true
	queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	_armed = false
	closed.emit()


func is_open() -> bool:
	return visible


## Whether the next click on the button makes the re-roll.
func is_armed() -> bool:
	return _armed


## Shows the item beside how it was before the re-roll just made: [param quality],
## [param affixes] and [param value] are what it had.
func show_result(quality: float, affixes: Array[AffixDefinition], value: int) -> void:
	_before = {"quality": quality, "affixes": affixes.duplicate(), "value": value}
	_armed = false
	queue_redraw()


## Presses the button: the first press arms it, the second chooses the re-roll. Whether it chose.
func press() -> bool:
	if not Reroll.can_reroll(_item):
		return false
	if not _armed:
		_armed = true
		queue_redraw()
		return false
	_armed = false
	reroll_chosen.emit()
	queue_redraw()
	return true


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_hover = motion.position
		queue_redraw()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	accept_event()
	if click.button_index == MOUSE_BUTTON_RIGHT:
		close()
	elif click.button_index == MOUSE_BUTTON_LEFT:
		if BUTTON.has_point(click.position):
			press()
		else:
			# Any other click disarms: only two presses with nothing between make a re-roll.
			_armed = false
			queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("reroll_item"):
		get_viewport().set_input_as_handled()
		close()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOUR_PANEL, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOUR_FRAME, false, 2.0)
	if _item == null:
		return
	PixelText.draw(self, "RE-ROLL", Vector2(12.0, 8.0), COLOUR_TEXT)
	var left: int = Reroll.remaining(_item)
	PixelText.draw_right(
		self,
		"none left" if left == 0 else "%d of %d left" % [left, Reroll.MAX_REROLLS],
		Vector2(size.x - 12.0, 8.0),
		COLOUR_FAINT if left == 0 else COLOUR_COIN
	)
	PixelText.draw(
		self,
		_fit(_item.get_display_name(), 44),
		Vector2(12.0, 28.0),
		ItemRarity.colour_for(_item.rarity)
	)
	var lines: PackedStringArray = (
		PixelText
		. wrap(
			(
				"Keeps its base, rarity and wear. Draws its affixes and its quality again: twice an item,"
				+ " ever, and the second costs more."
			),
			int(size.x) - 24
		)
	)
	PixelText.draw_lines(self, lines, Vector2(12.0, 50.0), COLOUR_FAINT)
	if _before.is_empty():
		_draw_column(
			LEFT_COLUMN, "AS IT IS", _item.quality, _item.affixes, ItemValue.market_value(_item)
		)
	else:
		_draw_column(
			LEFT_COLUMN,
			"BEFORE",
			float(_before["quality"]),
			_before["affixes"],
			int(_before["value"])
		)
		_draw_column(
			RIGHT_COLUMN, "AFTER", _item.quality, _item.affixes, ItemValue.market_value(_item)
		)
	_draw_button()
	PixelText.draw(self, "LMB choose   RMB or X close", Vector2(12.0, 298.0), COLOUR_FAINT)


func _draw_column(x: float, heading: String, quality: float, affixes: Array, value: int) -> void:
	var y: float = COLUMNS_AT
	PixelText.draw(self, heading, Vector2(x, y), COLOUR_TEXT)
	y += LINE + 2.0
	var ink: Color = COLOUR_FAINT
	var worse: bool = false
	if heading == "AFTER" and not _before.is_empty():
		worse = value < int(_before["value"])
		ink = COLOUR_WORSE if worse else COLOUR_GOOD
	PixelText.draw(self, "quality %d%%" % roundi(quality * 100.0), Vector2(x, y), ink)
	y += LINE
	PixelText.draw(self, "worth %d" % value, Vector2(x, y), ink)
	y += LINE + 2.0
	if affixes.is_empty():
		PixelText.draw(self, "no affixes", Vector2(x, y), COLOUR_FAINT)
		return
	for index in mini(affixes.size(), MOST_AFFIXES):
		var affix: AffixDefinition = affixes[index] as AffixDefinition
		if affix != null:
			PixelText.draw(self, _fit(affix.display_name, 21), Vector2(x, y), COLOUR_GOOD)
			y += LINE


func _draw_button() -> void:
	var ready_to_press: bool = Reroll.can_reroll(_item)
	var price: String = MarketListing.amount_text(Reroll.price(_item))
	var words: String = "NO RE-ROLLS LEFT"
	if ready_to_press:
		words = ("CLICK AGAIN TO PAY %s COIN" % price if _armed else "RE-ROLL FOR %s COIN" % price)
	draw_rect(BUTTON, COLOUR_ROW_HOVER if BUTTON.has_point(_hover) else COLOUR_ROW, true)
	draw_rect(BUTTON, COLOUR_FRAME if ready_to_press else COLOUR_FAINT, false, 2.0)
	PixelText.draw(
		self,
		words,
		BUTTON.position + Vector2(10.0, 5.0),
		COLOUR_TEXT if ready_to_press else COLOUR_FAINT
	)


static func _fit(text: String, most: int) -> String:
	return text if text.length() <= most else text.substr(0, most - 1) + "."
