class_name StorePanel
extends Control
## The quartermaster: supplies for gold, and a place to sell what a run brought home.
##
## Draws and forwards and decides nothing. What a sale does is [Store]'s, what is on
## the shelf is the [StoreStock] it is given, and the hub takes the gold and moves
## the items, because only the hub knows what the player is holding.
##
## In gold, never the token: the balance in coin the hub shows is a different thing,
## and nothing on this panel touches it.

## Emitted when an offer is clicked.
signal buy_requested(offer: StoreOffer)
## Emitted when the sell box is clicked, meaning: sell whatever is in hand.
signal sell_requested

## One offer's row, tall enough for a one cell icon and a line of text.
const ROW_HEIGHT: float = 30.0

## Where the first offer starts, below the title and the purse.
const ROWS_TOP: float = 44.0

## The box a held item is sold in.
const SELL_HEIGHT: float = 40.0

const COLOUR_ROW: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_ROW_HOVER: Color = Color(0.2, 0.19, 0.23, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.52, 0.30, 1.0)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.30, 1.0)

## What is for sale.
var stock: StoreStock = null

var _gold: int = 0
var _held: ItemInstance = null
var _hovered: int = -1
var _over_sell: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## Tells the panel how much gold there is and what the player has in hand.
func show_state(gold: int, held: ItemInstance) -> void:
	_gold = gold
	_held = held
	queue_redraw()


## Where offer [param index]'s row is, in this control's pixels.
func offer_rect(index: int) -> Rect2:
	return Rect2(0.0, ROWS_TOP + float(index) * ROW_HEIGHT, size.x, ROW_HEIGHT - 2.0)


## Where the sell box is.
func sell_rect() -> Rect2:
	var count: int = 0 if stock == null else stock.offers.size()
	return Rect2(0.0, ROWS_TOP + float(count) * ROW_HEIGHT + 12.0, size.x, SELL_HEIGHT)


## The offer under [param point], or -1.
func offer_at(point: Vector2) -> int:
	if stock == null:
		return -1
	for index in stock.offers.size():
		if offer_rect(index).has_point(point):
			return index
	return -1


## The offer under the pointer, or null. For the hub's description box.
func hovered_offer() -> StoreOffer:
	if stock == null or _hovered < 0 or _hovered >= stock.offers.size():
		return null
	return stock.offers[_hovered]


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_hovered = offer_at(motion.position)
		_over_sell = sell_rect().has_point(motion.position)
		queue_redraw()
		return

	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var index: int = offer_at(click.position)
	if index >= 0:
		accept_event()
		buy_requested.emit(stock.offers[index])
	elif sell_rect().has_point(click.position):
		accept_event()
		sell_requested.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hovered = -1
		_over_sell = false
		queue_redraw()


func _draw() -> void:
	PixelText.draw(self, "QUARTERMASTER", Vector2.ZERO, COLOUR_TEXT)
	PixelText.draw(self, "%d gold" % _gold, Vector2(0.0, 20.0), GoldPile.LABEL_COLOUR)
	if stock == null:
		return

	for index in stock.offers.size():
		var offer: StoreOffer = stock.offers[index]
		if offer == null or offer.definition == null:
			continue
		var row: Rect2 = offer_rect(index)
		draw_rect(row, COLOUR_ROW_HOVER if index == _hovered else COLOUR_ROW, true)
		_draw_icon(
			offer.definition.id, Rect2(row.position + Vector2(4.0, 2.0), Vector2(24.0, 24.0))
		)
		var affordable: bool = _gold >= offer.price
		PixelText.draw(
			self,
			offer.definition.display_name,
			row.position + Vector2(34.0, 6.0),
			COLOUR_TEXT if affordable else COLOUR_FAINT
		)
		PixelText.draw_right(
			self,
			"%d" % offer.price,
			Vector2(row.end.x - 6.0, row.position.y + 6.0),
			GoldPile.LABEL_COLOUR if affordable else COLOUR_WARNING
		)

	var box: Rect2 = sell_rect()
	draw_rect(box, COLOUR_ROW_HOVER if _over_sell else COLOUR_ROW, true)
	draw_rect(box, COLOUR_FRAME, false, 2.0)
	var words: String = "SELL: drop an item here"
	var ink: Color = COLOUR_FAINT
	if _held != null:
		var price: int = Store.sell_price(_held, stock)
		words = "Sell for %d gold" % price if price > 0 else "He will not buy that"
		ink = GoldPile.LABEL_COLOUR if price > 0 else COLOUR_WARNING
	PixelText.draw(
		self,
		words,
		box.position + Vector2(10.0, floorf((SELL_HEIGHT - float(GlyphPainter.CELL.y)) * 0.5)),
		ink
	)


## An item's icon fitted into [param box], kept to its own proportions.
func _draw_icon(id: StringName, box: Rect2) -> void:
	var icon: Vector2 = Vector2(ItemPainter.region_of(id).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return
	var fit: float = minf(box.size.x / icon.x, box.size.y / icon.y)
	var drawn: Vector2 = (icon * fit).floor()
	ItemArt.draw(self, id, Rect2(box.position + (box.size - drawn) * 0.5, drawn))
