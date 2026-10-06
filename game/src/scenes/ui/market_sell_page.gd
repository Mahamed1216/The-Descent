class_name MarketSellPage
extends RefCounted
## The Night Market's page for selling: the stash, the rarest first, and the form for the item
## chosen from it, with what a sale would pay and what others like it ask now. Decision 0043.
##
## Drawn onto the market's screen, which hands it the clicks, the wheel and the keys while it is
## the page in front. The server checks every term again and takes the item only if it agrees.

## Something to tell the player, on the market's message line.
signal said(text: String, colour: Color)
## Something on the page changed, and it wants drawing again.
signal changed
## An item went on the market, so the stash and the page are the server's to read again.
signal listed

## What typing goes into: nothing, or one of the form's prices.
enum Typing { NONE, PRICE, START_BID, BUY_NOW }

const FIELD_NAMES: Dictionary = {
	Typing.PRICE: "Price",
	Typing.START_BID: "Opening bid",
	Typing.BUY_NOW: "Buy now",
}

## Where the stash's rows start, under its heading.
const ROWS_AT: float = 98.0
## The form's chips and fields, with their names in the column to their left.
const FORMAT_CHIPS: Array[Rect2] = [
	Rect2(715.0, 132.0, 76.0, 18.0),
	Rect2(797.0, 132.0, 94.0, 18.0),
]
const FIELDS: Array[Rect2] = [
	Rect2(715.0, 156.0, 215.0, 18.0),
	Rect2(715.0, 180.0, 215.0, 18.0),
]
const LASTS: Array[Rect2] = [
	Rect2(715.0, 204.0, 54.0, 18.0),
	Rect2(775.0, 204.0, 54.0, 18.0),
	Rect2(835.0, 204.0, 54.0, 18.0),
]
const WORDS_AT: float = 236.0

## Whether the market is open: signed in to the vault.
var trading: bool = false

var _form: MarketSellForm = MarketSellForm.new()
var _busy: bool = false
## The stash, the rarest first.
var _items: Array[ItemInstance] = []
## What is for sale now like the item chosen, and whether the server has said.
var _alike: Array[MarketListing] = []
var _alike_known: bool = false
## What its kind has sold for lately, once the server has said.
var _prices: MarketPrices = null
var _typing: Typing = Typing.NONE
## Whether the next digit typed replaces the field rather than going on its end.
var _fresh: bool = false
var _scroll: int = 0


func get_form() -> MarketSellForm:
	return _form


func is_typing() -> bool:
	return _typing != Typing.NONE


## Reads [param stash] again, the rarest first. The item chosen to sell is found again by its id,
## since reading the stash from the server makes every item anew; if it is gone, so is the choice.
func rebuild(stash: InventoryGrid) -> void:
	_items.clear()
	for placement in stash.get_placements():
		if placement.item != null:
			_items.append(placement.item)
	_items.sort_custom(_rarer_first)
	_scroll = clampi(_scroll, 0, maxi(0, _items.size() - MarketPainter.visible_rows(ROWS_AT)))
	if _form.item != null:
		var kept: ItemInstance = null
		for item in _items:
			if item == _form.item or (item.item_id != "" and item.item_id == _form.item.item_id):
				kept = item
		_form.item = kept
	changed.emit()


## Chooses [param item] to sell, and looks for others like it for sale.
func choose(item: ItemInstance) -> void:
	_form.item = item
	_typing = Typing.NONE
	_alike.clear()
	_alike_known = false
	_prices = null
	changed.emit()
	if not trading or item == null:
		return
	var found: Array[MarketListing] = await MarketApi.browse(
		{"q": item.definition.display_name, "sort": "price_low", "limit": 20}
	)
	if _form.item != item:
		return
	for listing in found:
		if listing.item.definition.id == item.definition.id and listing.item.rarity == item.rarity:
			_alike.append(listing)
	_alike_known = true
	changed.emit()
	var sold: MarketPrices = await MarketApi.prices(item.definition.id, item.rarity)
	if _form.item == item:
		_prices = sold
		changed.emit()


## Lists the chosen item on the form's terms.
func list_for_sale() -> void:
	var problem: String = _form.refusal()
	if problem != "":
		said.emit(problem, MarketPainter.COLOUR_WARNING)
		return
	if not trading:
		said.emit(MarketApi.CLOSED, MarketPainter.COLOUR_WARNING)
		return
	if _busy:
		return
	var item: ItemInstance = _form.item
	_busy = true
	var answer: Dictionary = await MarketApi.list_item(_form)
	_busy = false
	if not answer["ok"]:
		said.emit(answer["words"], MarketPainter.COLOUR_WARNING)
		return
	AudioService.play(&"ui_accept")
	said.emit("%s is on the market." % item.get_display_name(), MarketPainter.COLOUR_GOOD)
	_form.item = null
	_alike.clear()
	listed.emit()


func click(at: Vector2) -> void:
	if is_typing():
		stop_typing()
	var row: int = MarketPainter.row_at(ROWS_AT, at)
	if row >= 0 and row + _scroll < _items.size():
		choose(_items[row + _scroll])
		return
	if _form.item == null:
		return
	for index in FORMAT_CHIPS.size():
		if FORMAT_CHIPS[index].has_point(at):
			_form.auction = index == 1
	for index in LASTS.size():
		if LASTS[index].has_point(at):
			_form.hours = MarketListing.DURATIONS[index]
	var fields: Array[Typing] = _fields()
	for index in fields.size():
		if FIELDS[index].has_point(at):
			_press(FIELDS[index], at, fields[index])
	if MarketPainter.ACTION.has_point(at):
		list_for_sale()
	changed.emit()


## The wheel over a field steps it, and over the stash scrolls it.
func wheel(at: Vector2, up: bool) -> void:
	if _form.item != null:
		var fields: Array[Typing] = _fields()
		for index in fields.size():
			if FIELDS[index].has_point(at):
				_form.step(_field_of(fields[index]), up)
				changed.emit()
				return
	if MarketPainter.LIST.has_point(at):
		var most: int = maxi(0, _items.size() - MarketPainter.visible_rows(ROWS_AT))
		_scroll = clampi(_scroll + (-1 if up else 1), 0, most)
		changed.emit()


## A key while a price is being typed: Enter or Escape stops, Backspace takes off the last digit,
## and a digit goes on the end.
func type_key(key: InputEventKey) -> void:
	var field: MarketSellForm.Field = _field_of(_typing)
	if key.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		stop_typing()
	elif key.keycode == KEY_BACKSPACE:
		_form.erase_digit(field)
		_fresh = false
	elif not key.echo and key.unicode != 0 and String.chr(key.unicode).is_valid_int():
		_form.type_digit(field, String.chr(key.unicode).to_int(), _fresh)
		_fresh = false
	changed.emit()


func stop_typing() -> void:
	_typing = Typing.NONE
	changed.emit()


## The item under [param at] and where it is, for its tooltip: {"item", "anchor"}, or empty.
func hovered(at: Vector2) -> Dictionary:
	var row: int = MarketPainter.row_at(ROWS_AT, at)
	if row >= 0 and row + _scroll < _items.size():
		return {"item": _items[row + _scroll], "anchor": MarketPainter.row_rect(ROWS_AT, row)}
	if MarketPainter.HEAD_ICON.has_point(at) and _form.item != null:
		return {"item": _form.item, "anchor": MarketPainter.HEAD_ICON}
	return {}


func draw(canvas: CanvasItem, hover: Vector2) -> void:
	_draw_stash(canvas, hover)
	if _form.item == null:
		MarketPainter.draw_wrapped(
			canvas,
			"Choose something from the stash to sell. Bound things never leave their owner.",
			MarketPainter.PANE.position + Vector2(0.0, 4.0),
			MarketPainter.COLOUR_FAINT
		)
		return
	MarketPainter.draw_head(canvas, _form.item)
	_label(canvas, "Sale", FORMAT_CHIPS[0])
	MarketPainter.draw_chip(canvas, FORMAT_CHIPS[0], "fixed", not _form.auction, hover)
	MarketPainter.draw_chip(canvas, FORMAT_CHIPS[1], "auction", _form.auction, hover)
	var fields: Array[Typing] = _fields()
	for index in fields.size():
		var typing: Typing = fields[index]
		var value: int = _form.value_of(_field_of(typing))
		var shown: String = MarketListing.amount_text(value)
		if typing == Typing.BUY_NOW and value == 0:
			shown = "none"
		_label(canvas, str(FIELD_NAMES[typing]), FIELDS[index])
		MarketPainter.draw_field(canvas, FIELDS[index], shown, _typing == typing, hover)
	_label(canvas, "Lasts", LASTS[0])
	for index in LASTS.size():
		var hours: int = MarketListing.DURATIONS[index]
		MarketPainter.draw_chip(canvas, LASTS[index], "%dh" % hours, _form.hours == hours, hover)
	var left: float = MarketPainter.PANE.position.x
	var y: float = MarketPainter.draw_wrapped(
		canvas, _form.proceeds_words(), Vector2(left, WORDS_AT), MarketPainter.COLOUR_COIN
	)
	y = MarketPainter.draw_wrapped(
		canvas, _alike_words(), Vector2(left, y + 8.0), MarketPainter.COLOUR_FAINT
	)
	MarketPainter.draw_wrapped(
		canvas, _prices_words(), Vector2(left, y + 4.0), MarketPainter.COLOUR_FAINT
	)
	var words: String = (
		"LIST AT AUCTION"
		if _form.auction
		else "LIST FOR %s" % MarketListing.amount_text(_form.price)
	)
	var ready_to_list: bool = _form.refusal() == "" and not _busy
	MarketPainter.draw_button(canvas, MarketPainter.ACTION, words, ready_to_list, hover)


func _draw_stash(canvas: CanvasItem, hover: Vector2) -> void:
	var list: Rect2 = MarketPainter.LIST
	PixelText.draw(canvas, "YOUR STASH", list.position, MarketPainter.COLOUR_TEXT)
	PixelText.draw_right(
		canvas,
		"choose what to sell",
		Vector2(list.end.x, list.position.y),
		MarketPainter.COLOUR_FAINT
	)
	if _items.is_empty():
		PixelText.draw(
			canvas,
			"The stash is empty.",
			Vector2(list.position.x + 6.0, ROWS_AT + 4.0),
			MarketPainter.COLOUR_FAINT
		)
		return
	for slot in mini(_items.size() - _scroll, MarketPainter.visible_rows(ROWS_AT)):
		var item: ItemInstance = _items[slot + _scroll]
		var rect: Rect2 = MarketPainter.row_rect(ROWS_AT, slot)
		MarketPainter.draw_row(canvas, rect, item == _form.item, hover)
		MarketPainter.draw_item_line(canvas, rect, item, 22)
		var note: String = ""
		if item.bound:
			note = "bound"
		elif item.definition.is_wearable():
			note = ItemRarity.to_name(item.rarity)
		PixelText.draw_right(
			canvas,
			note,
			Vector2(rect.end.x - 6.0, rect.position.y + 3.0),
			MarketPainter.COLOUR_FAINT
		)


## A field's name, in the column to the left of [param rect].
static func _label(canvas: CanvasItem, text: String, rect: Rect2) -> void:
	PixelText.draw(
		canvas,
		text,
		Vector2(MarketPainter.PANE.position.x, rect.position.y + 1.0),
		MarketPainter.COLOUR_FAINT
	)


## What its kind has sold for lately, and how the price set compares.
func _prices_words() -> String:
	if not trading or _prices == null:
		return ""
	if _prices.is_empty():
		return "None like it sold in the last %d days." % _prices.days
	var asking: int = _form.start_bid if _form.auction else _form.price
	return (
		"Sold in %d days: %d, median %s, %s. Yours is %s."
		% [
			_prices.days,
			_prices.sold,
			MarketListing.amount_text(_prices.median),
			_prices.range_text(),
			_prices.compare(asking),
		]
	)


func _alike_words() -> String:
	if not trading:
		return ""
	if not _alike_known:
		return "Looking for others like it..."
	if _alike.is_empty():
		return "None like it is for sale now."
	return (
		"%d like it for sale now, the cheapest at %s."
		% [_alike.size(), MarketListing.amount_text(_alike[0].asking())]
	)


## A field's left end steps it down and its right end up; between them, it takes typing.
func _press(rect: Rect2, at: Vector2, typing: Typing) -> void:
	var end: int = MarketPainter.field_end(rect, at)
	if end != 0:
		_form.step(_field_of(typing), end > 0)
		return
	_typing = typing
	_fresh = true


## The form's fields: the price alone, or an auction's opening bid and buy-now.
func _fields() -> Array[Typing]:
	if _form.auction:
		return [Typing.START_BID, Typing.BUY_NOW]
	return [Typing.PRICE]


static func _field_of(typing: Typing) -> MarketSellForm.Field:
	match typing:
		Typing.START_BID:
			return MarketSellForm.Field.START_BID
		Typing.BUY_NOW:
			return MarketSellForm.Field.BUY_NOW
	return MarketSellForm.Field.PRICE


static func _rarer_first(a: ItemInstance, b: ItemInstance) -> bool:
	if a.rarity != b.rarity:
		return a.rarity > b.rarity
	return a.get_display_name() < b.get_display_name()
