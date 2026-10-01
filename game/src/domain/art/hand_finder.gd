class_name HandFinder
extends RefCounted
## Finds a character's hands in its own frames, so a carried light can be put in one.
##
## A light drawn at one fixed point beside a character floats: the arms swing as the
## figure walks, and a torch that stays where the hand was on average is next to
## the hand rather than in it. Where the hand is, frame by frame, is already in the
## sheet, and it is easy to see. The delvers wear dark leather, cloth and iron, their
## faces are under hoods, and their hands are bare, so between the shoulders and the
## knees the only warm, bright pixels in the figure are hands.
##
## Read from the sheet rather than recorded beside it, like everything else about a
## sheet: a character redrawn tomorrow has its hands found where they now are.

## How bright a pixel has to be to be skin, as a value from 0 to 1. The warm browns
## of the leather and the hood share the hands' hue; only the hands are this bright.
const MIN_VALUE: float = 0.72

## How strongly coloured it has to be. Grey highlights on iron are bright and are
## not skin.
const MIN_SATURATION: float = 0.15

## The hues skin is painted in, in degrees: from reddish tan to yellow.
const HUE_RANGE: Vector2 = Vector2(12.0, 52.0)

## Where hands hang, as fractions of the figure's height measured from the top of
## the head. Above this is the face, seen side on; below it the knees.
const BAND: Vector2 = Vector2(0.35, 0.78)

## The fewest pixels a hand can be. A lone bright pixel is a glint on a buckle.
const MIN_PIXELS: int = 3


## One hand in one frame.
class Hand:
	extends RefCounted

	## The middle of the hand, in the frame's own pixels.
	var grip: Vector2
	## Every pixel the hand covers, in the frame's own pixels.
	var bounds: Rect2i
	## How many pixels it is.
	var size: int

	func _init(at: Vector2 = Vector2.ZERO, area: Rect2i = Rect2i(), pixels: int = 0) -> void:
		grip = at
		bounds = area
		size = pixels


## Whether [param colour] is painted skin.
static func is_skin(colour: Color) -> bool:
	if colour.a < 0.5 or colour.v <= MIN_VALUE or colour.s <= MIN_SATURATION:
		return false
	var hue: float = colour.h * 360.0
	return hue >= HUE_RANGE.x and hue <= HUE_RANGE.y


## Every hand in the frame occupying [param cell] of [param sheet], in the frame's own
## pixels, largest first.
static func hands_in(sheet: Image, cell: Rect2i) -> Array[Hand]:
	var hands: Array[Hand] = []
	var painted: Vector2i = _painted_rows(sheet, cell)
	if painted.y <= painted.x:
		return hands

	var height: float = float(painted.y - painted.x)
	var first: int = painted.x + floori(height * BAND.x)
	var last: int = painted.x + ceili(height * BAND.y)
	var skin: Dictionary = {}
	for y in range(first, last + 1):
		for x in cell.size.x:
			if is_skin(sheet.get_pixel(cell.position.x + x, cell.position.y + y)):
				skin[Vector2i(x, y)] = true

	# Grouped by touch, corners included, one hand at a time.
	while not skin.is_empty():
		var start: Vector2i = skin.keys()[0]
		var pending: Array[Vector2i] = [start]
		skin.erase(start)
		var total: Vector2 = Vector2.ZERO
		var area: Rect2i = Rect2i(start, Vector2i.ONE)
		var count: int = 0
		while not pending.is_empty():
			var pixel: Vector2i = pending.pop_back()
			total += Vector2(pixel) + Vector2(0.5, 0.5)
			area = area.expand(pixel).expand(pixel + Vector2i.ONE)
			count += 1
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var beside: Vector2i = pixel + Vector2i(dx, dy)
					if skin.has(beside):
						skin.erase(beside)
						pending.append(beside)
		if count >= MIN_PIXELS:
			hands.append(Hand.new(total / float(count), area, count))

	hands.sort_custom(func(a: Hand, b: Hand) -> bool: return a.size > b.size)
	return hands


## The hand a light is carried in, for a frame drawn facing [param facing], or
## [code]null[/code] when none was found.
##
## The same hand every time: the character's left, leaving the right for the blade.
## Facing the viewer that is the hand on the right of the screen, and facing away it
## is the one on the left. Side on, only the hand nearer the viewer shows clearly, and
## it is the one out in front that a torch would be carried in.
static func light_hand(hands: Array[Hand], facing: StringName) -> Hand:
	if hands.is_empty():
		return null
	var chosen: Hand = hands[0]
	for hand in hands:
		match facing:
			&"north":
				if hand.grip.x < chosen.grip.x:
					chosen = hand
			_:
				if hand.grip.x > chosen.grip.x:
					chosen = hand
	return chosen


## The first and last rows of [param cell] with anything painted in them, relative
## to the cell. Equal when nothing is.
static func _painted_rows(sheet: Image, cell: Rect2i) -> Vector2i:
	var top: int = -1
	var bottom: int = -1
	for y in cell.size.y:
		for x in cell.size.x:
			if sheet.get_pixel(cell.position.x + x, cell.position.y + y).a >= 0.5:
				if top < 0:
					top = y
				bottom = y
				break
	if top < 0:
		return Vector2i.ZERO
	return Vector2i(top, bottom)
