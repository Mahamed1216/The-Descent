class_name ItemTooltip
extends Control
## An item's description in a box beside it: what it is, which part of the body it
## is for, and what it does.
##
## Shown for the item under the pointer, and for the item in hand once one has been
## picked up, so clicking an item to move it is also how to read it. The words come
## from [ItemDescription]; this only lays them out and colours them.
##
## Drawn in the painted font on a dark plate framed in the item's rarity colour, the
## same material as the rest of the pack.

## The widest a line of the description may be, in pixels, before it wraps.
const TEXT_WIDTH: int = 288

## Room between the frame and the words.
const PAD: Vector2 = Vector2(10.0, 8.0)

## How far the box stands off the thing it describes.
const GAP: float = 12.0

## How close the box may come to the edge of the screen.
const MARGIN: float = 8.0

const COLOUR_PLATE: Color = Color(0.04, 0.035, 0.05, 0.94)
const COLOUR_KIND: Color = Color(0.62, 0.60, 0.56, 1.0)
const COLOUR_STAT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_GOOD: Color = Color(0.55, 0.80, 0.47, 1.0)
const COLOUR_BAD: Color = Color(0.88, 0.52, 0.30, 1.0)
const COLOUR_FLAVOUR: Color = Color(0.58, 0.53, 0.46, 1.0)

var _item: ItemInstance = null
var _texts: PackedStringArray = PackedStringArray()
var _colours: Array[Color] = []
var _box: Rect2 = Rect2()
var _candidate: ItemInstance = null
var _current: ItemInstance = null
var _compare_texts: PackedStringArray = PackedStringArray()
var _compare_colours: Array[Color] = []
var _compare_box: Rect2 = Rect2()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Describes [param item] beside [param anchor], which is in this control's own
## coordinates. [param sets] names the set a piece belongs to.
func show_item(item: ItemInstance, anchor: Rect2, sets: Array[ArmourSet] = []) -> void:
	if item == null:
		clear()
		return
	if item != _item:
		_item = item
		_layout(ItemDescription.describe(item, sets))
		clear_comparison()
	_place(anchor)
	if _candidate != null:
		_place_comparison()
	queue_redraw()


## Shows, beside the item described, what changes if [param candidate] takes [param current]'s
## place: each number as it is and as it would be, coloured by whether the change helps, then the
## abilities and natures gained and lost. [param heading] and the name of [param named] head it.
## Nothing for two items that do not go on the same part of the body. Call after
## [method show_item].
func show_comparison(
	current: ItemInstance, candidate: ItemInstance, heading: String, named: ItemInstance
) -> void:
	if _item == null or not ItemComparison.comparable(current, candidate):
		clear_comparison()
		return
	if current == _current and candidate == _candidate and not _compare_texts.is_empty():
		_place_comparison()
		return
	_current = current
	_candidate = candidate
	_compare_texts = PackedStringArray()
	_compare_colours.clear()
	_add_compare_line(heading, COLOUR_KIND)
	_add_compare_line(named.get_display_name(), ItemRarity.colour_for(named.rarity))
	for row in ItemComparison.compare(current, candidate):
		_add_compare_line(row.text(), _colour_of(row.tone()))
	_place_comparison()
	queue_redraw()


## Hides the comparison, leaving the item's own box.
func clear_comparison() -> void:
	if _candidate == null:
		return
	_candidate = null
	_current = null
	_compare_texts = PackedStringArray()
	_compare_colours.clear()
	queue_redraw()


## The comparison's printed lines, for tests.
func get_comparison_lines() -> PackedStringArray:
	return _compare_texts


## Where the comparison is drawn, for tests.
func get_comparison_box() -> Rect2:
	return _compare_box


## Hides the box.
func clear() -> void:
	clear_comparison()
	if _item == null:
		return
	_item = null
	_texts = PackedStringArray()
	_colours.clear()
	queue_redraw()


## The item being described, or [code]null[/code].
func get_item() -> ItemInstance:
	return _item


## Every printed line, after wrapping, for tests.
func get_lines() -> PackedStringArray:
	return _texts


## Where the box is drawn, for tests.
func get_box() -> Rect2:
	return _box


func _layout(lines: Array[ItemDescription.Line]) -> void:
	_texts = PackedStringArray()
	_colours.clear()
	for line in lines:
		var colour: Color = _colour_of(line.tone)
		for row in PixelText.wrap(line.text, TEXT_WIDTH):
			_texts.append(row)
			_colours.append(colour)


func _add_compare_line(text: String, colour: Color) -> void:
	for row in PixelText.wrap(text, TEXT_WIDTH):
		_compare_texts.append(row)
		_compare_colours.append(colour)


## Beside the item's box, on whichever side has room.
func _place_comparison() -> void:
	var widest: int = 0
	for text in _compare_texts:
		widest = maxi(widest, PixelText.width_of(text))
	var box_size: Vector2 = (
		Vector2(float(widest), float(_compare_texts.size() * GlyphPainter.LINE_HEIGHT)) + PAD * 2.0
	)
	var left: float = _box.end.x + GAP * 0.5
	if left + box_size.x > size.x - MARGIN:
		left = _box.position.x - GAP * 0.5 - box_size.x
	left = clampf(left, MARGIN, maxf(MARGIN, size.x - MARGIN - box_size.x))
	var top: float = clampf(_box.position.y, MARGIN, maxf(MARGIN, size.y - MARGIN - box_size.y))
	_compare_box = Rect2(Vector2(left, top).floor(), box_size)


func _colour_of(tone: ItemDescription.Tone) -> Color:
	match tone:
		ItemDescription.Tone.NAME:
			return ItemRarity.colour_for(_item.rarity)
		ItemDescription.Tone.KIND:
			return COLOUR_KIND
		ItemDescription.Tone.GOOD:
			return COLOUR_GOOD
		ItemDescription.Tone.BAD:
			return COLOUR_BAD
		ItemDescription.Tone.FLAVOUR:
			return COLOUR_FLAVOUR
	return COLOUR_STAT


## Beside the anchor on whichever side has room, and never off the screen.
func _place(anchor: Rect2) -> void:
	var widest: int = 0
	for text in _texts:
		widest = maxi(widest, PixelText.width_of(text))
	var box_size: Vector2 = (
		Vector2(float(widest), float(_texts.size() * GlyphPainter.LINE_HEIGHT)) + PAD * 2.0
	)

	var left: float = anchor.end.x + GAP
	if left + box_size.x > size.x - MARGIN:
		left = anchor.position.x - GAP - box_size.x
	left = clampf(left, MARGIN, maxf(MARGIN, size.x - MARGIN - box_size.x))
	var top: float = clampf(anchor.position.y, MARGIN, maxf(MARGIN, size.y - MARGIN - box_size.y))
	_box = Rect2(Vector2(left, top).floor(), box_size)


func _draw() -> void:
	if _item == null or _texts.is_empty():
		return
	draw_rect(_box, COLOUR_PLATE, true)
	draw_rect(_box, ItemRarity.colour_for(_item.rarity), false, 2.0)
	var pen: Vector2 = _box.position + PAD
	for index in _texts.size():
		PixelText.draw(self, _texts[index], pen, _colours[index])
		pen.y += float(GlyphPainter.LINE_HEIGHT)
	if _candidate == null or _compare_texts.is_empty():
		return
	draw_rect(_compare_box, COLOUR_PLATE, true)
	draw_rect(_compare_box, ItemRarity.colour_for(_candidate.rarity), false, 2.0)
	pen = _compare_box.position + PAD
	for index in _compare_texts.size():
		PixelText.draw(self, _compare_texts[index], pen, _compare_colours[index])
		pen.y += float(GlyphPainter.LINE_HEIGHT)
