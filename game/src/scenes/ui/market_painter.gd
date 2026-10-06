class_name MarketPainter
extends RefCounted
## How the Night Market is drawn: its colours, the list down its left and the pane on its right,
## and the rows, chips, fields and buttons its pages are made of, written in the painted font onto
## whichever canvas is drawing. Decision 0043.

const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.52, 0.30, 1.0)
const COLOUR_GOOD: Color = Color(0.55, 0.85, 0.50, 1.0)
const COLOUR_ROW: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_ROW_HOVER: Color = Color(0.2, 0.19, 0.23, 1.0)
const COLOUR_ROW_CHOSEN: Color = Color(0.24, 0.2, 0.14, 1.0)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.30, 1.0)
const COLOUR_COIN: Color = Color(0.80, 0.86, 0.95, 1.0)

## The list on the left and the pane on the right, under the tabs.
const LIST: Rect2 = Rect2(30.0, 76.0, 530.0, 384.0)
const PANE: Rect2 = Rect2(575.0, 76.0, 355.0, 384.0)
const ICON_ROW: float = 24.0
const ROW: float = 20.0
## The item at the head of the pane, whose picture shows its tooltip.
const HEAD_ICON: Rect2 = Rect2(575.0, 76.0, 44.0, 44.0)
## The button at the foot of the pane.
const ACTION: Rect2 = Rect2(575.0, 428.0, 355.0, 30.0)
## How wide the ends of a field are that step it down and up.
const STEP_END: float = 24.0


## Row [param slot] of the list, counting from [param top].
static func row_rect(top: float, slot: int) -> Rect2:
	return Rect2(
		Vector2(LIST.position.x, top + float(slot) * ICON_ROW), Vector2(LIST.size.x, ICON_ROW - 2.0)
	)


## Which row of the list [param at] is on, counting from [param top], or -1.
static func row_at(top: float, at: Vector2) -> int:
	if at.x < LIST.position.x or at.x >= LIST.end.x or at.y < top or at.y >= LIST.end.y:
		return -1
	return int((at.y - top) / ICON_ROW)


## How many rows the list shows from [param top].
static func visible_rows(top: float) -> int:
	return int((LIST.end.y - top) / ICON_ROW)


## Which end of a field [param at] is on: minus one for the left, which steps it down, one for
## the right, which steps it up, and nought between, which types into it.
static func field_end(rect: Rect2, at: Vector2) -> int:
	if at.x < rect.position.x + STEP_END:
		return -1
	return 1 if at.x > rect.end.x - STEP_END else 0


static func fit(text: String, most: int) -> String:
	return text if text.length() <= most else text.substr(0, most - 1) + "."


static func draw_row(canvas: CanvasItem, rect: Rect2, chosen: bool, hover: Vector2) -> void:
	var fill: Color = COLOUR_ROW_HOVER if rect.has_point(hover) else COLOUR_ROW
	canvas.draw_rect(rect, COLOUR_ROW_CHOSEN if chosen else fill)


static func draw_chip(
	canvas: CanvasItem, rect: Rect2, text: String, chosen: bool, hover: Vector2
) -> void:
	draw_row(canvas, rect, chosen, hover)
	var ink: Color = COLOUR_TEXT if chosen else COLOUR_FAINT
	PixelText.draw(canvas, text, rect.position + Vector2(6.0, 1.0), ink)


## A number to set: it steps down at its left end and up at its right, and takes typing between.
static func draw_field(
	canvas: CanvasItem, rect: Rect2, text: String, typing: bool, hover: Vector2
) -> void:
	draw_row(canvas, rect, false, hover)
	if typing:
		canvas.draw_rect(rect, COLOUR_FRAME, false, 1.0)
	var y: float = rect.position.y + floorf((rect.size.y - 16.0) * 0.5)
	PixelText.draw(canvas, "<", Vector2(rect.position.x + 7.0, y), COLOUR_FAINT)
	PixelText.draw_right(canvas, ">", Vector2(rect.end.x - 7.0, y), COLOUR_FAINT)
	var x: float = rect.get_center().x - float(PixelText.width_of(text)) * 0.5
	PixelText.draw(canvas, text + ("_" if typing else ""), Vector2(x, y), COLOUR_COIN)


static func draw_button(
	canvas: CanvasItem, rect: Rect2, text: String, ready_to_press: bool, hover: Vector2
) -> void:
	canvas.draw_rect(rect, COLOUR_ROW_HOVER if rect.has_point(hover) else COLOUR_ROW)
	canvas.draw_rect(rect, COLOUR_FRAME if ready_to_press else COLOUR_FAINT, false, 2.0)
	var at: Vector2 = rect.position + Vector2(10.0, floorf((rect.size.y - 16.0) * 0.5))
	PixelText.draw(canvas, text, at, COLOUR_TEXT if ready_to_press else COLOUR_FAINT)


## An item's picture in [param box]: shrunk to fit, or grown by whole pixels, so pixel art stays
## square; in its dye's colour, when it has one.
static func draw_icon(canvas: CanvasItem, item: ItemInstance, box: Rect2) -> void:
	var id: StringName = item.definition.id
	var icon: Vector2 = Vector2(ItemPainter.region_of(ItemLooks.resolve(id)).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return
	var scale: float = minf(box.size.x / icon.x, box.size.y / icon.y)
	if scale >= 1.0:
		scale = floorf(scale)
	var drawn: Vector2 = (icon * scale).floor()
	var placed: Rect2 = Rect2(box.position + (box.size - drawn) * 0.5, drawn)
	ItemArt.draw(canvas, id, placed, DyeBook.tint_of(item))


## A row's item: its picture and its name, in its rarity's colour, cut to [param most] letters.
static func draw_item_line(canvas: CanvasItem, rect: Rect2, item: ItemInstance, most: int) -> void:
	draw_icon(canvas, item, Rect2(rect.position + Vector2(1.0, 0.0), Vector2(22.0, 22.0)))
	PixelText.draw(
		canvas,
		fit(item.get_display_name(), most),
		rect.position + Vector2(28.0, 3.0),
		ItemRarity.colour_for(item.rarity)
	)


## The item at the head of the pane: its picture, its name, and what it is.
static func draw_head(canvas: CanvasItem, item: ItemInstance) -> void:
	draw_icon(canvas, item, HEAD_ICON)
	PixelText.draw(
		canvas,
		fit(item.get_display_name(), 23),
		PANE.position + Vector2(52.0, 4.0),
		ItemRarity.colour_for(item.rarity)
	)
	var about: PackedStringArray = PackedStringArray()
	if item.definition.is_wearable():
		about.append(ItemRarity.to_name(item.rarity))
	if item.serial > 0:
		about.append("copy %d" % item.serial)
	if item.bound:
		about.append("bound")
	PixelText.draw(canvas, ", ".join(about), PANE.position + Vector2(52.0, 24.0), COLOUR_FAINT)


## The latest sales as bars, oldest on the left, scaled to the dearest of them and
## [param asking], with [param asking] drawn across them, so a buyer sees at a glance whether a
## price is dear.
static func draw_sales(canvas: CanvasItem, rect: Rect2, prices: Array[int], asking: int) -> void:
	canvas.draw_rect(rect, COLOUR_ROW)
	var top: int = maxi(asking, 0)
	for price in prices:
		top = maxi(top, price)
	if prices.is_empty() or top <= 0:
		return
	var inner: Rect2 = rect.grow(-2.0)
	var width: float = floorf(minf(24.0, inner.size.x / float(prices.size())))
	var bar_ink: Color = Color(COLOUR_COIN, 0.7)
	for index in prices.size():
		var height: float = maxf(1.0, floorf(inner.size.y * float(prices[index]) / float(top)))
		var left: float = inner.position.x + float(index) * width
		var bar: Rect2 = Rect2(left, inner.end.y - height, maxf(1.0, width - 2.0), height)
		canvas.draw_rect(bar, bar_ink)
	if asking > 0:
		var y: float = floorf(inner.end.y - inner.size.y * float(asking) / float(top)) + 0.5
		canvas.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), COLOUR_GOOD, 1.0)


## Writes [param text] wrapped to the pane's width from [param at]. Where it ended.
static func draw_wrapped(canvas: CanvasItem, text: String, at: Vector2, colour: Color) -> float:
	var lines: PackedStringArray = PixelText.wrap(text, int(PANE.size.x) - 6)
	PixelText.draw_lines(canvas, lines, at, colour)
	return at.y + float(lines.size() * 18)
