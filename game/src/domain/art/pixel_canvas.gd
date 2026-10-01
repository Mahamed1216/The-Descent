class_name PixelCanvas
extends RefCounted
## The brush the painters draw with.
##
## Every shipped pixel is painted by code, and every painter wants the same few
## strokes: a block lit from the upper left, a line, a sagging strand, an ellipse,
## and the outline pass that makes a shape read as pixel art rather than as a flat
## patch of colour. They live here so a tile, a prop and a door are all drawn with
## the same hand.
##
## Everything clips to the image, so a stroke that runs off the edge of a region is
## cut rather than throwing.


## A block with a lit top edge and left edge, a shadowed right edge and a dark foot.
static func box(canvas: Image, rect: Rect2i, light: Color, body: Color, dark: Color) -> void:
	fill(canvas, rect, body)
	fill(canvas, Rect2i(rect.position, Vector2i(rect.size.x, 1)), light)
	fill(canvas, Rect2i(rect.position, Vector2i(1, rect.size.y)), light)
	fill(canvas, Rect2i(rect.end.x - 1, rect.position.y + 1, 1, rect.size.y - 1), dark)
	fill(canvas, Rect2i(rect.position.x + 1, rect.end.y - 1, rect.size.x - 1, 1), dark)


## A one pixel line, stepped along whichever axis it covers the most of, which is
## what keeps a web strand reading as a line rather than a staircase.
static func line(canvas: Image, from: Vector2i, to: Vector2i, colour: Color) -> void:
	var span: Vector2i = to - from
	var steps: int = maxi(absi(span.x), absi(span.y))
	if steps == 0:
		px(canvas, from.x, from.y, colour)
		return
	for step in steps + 1:
		var point: Vector2 = Vector2(from) + Vector2(span) * (float(step) / float(steps))
		px(canvas, roundi(point.x), roundi(point.y), colour)


## A line that bows by [param sag] at its middle, for strands that hang.
static func curve(canvas: Image, from: Vector2i, to: Vector2i, sag: Vector2, colour: Color) -> void:
	var middle: Vector2 = Vector2(from + to) * 0.5 + sag
	var steps: int = maxi(absi(to.x - from.x), absi(to.y - from.y)) + 1
	for step in steps + 1:
		var t: float = float(step) / float(steps)
		var point: Vector2 = Vector2(from).lerp(middle, t).lerp(middle.lerp(Vector2(to), t), t)
		px(canvas, roundi(point.x), roundi(point.y), colour)


## A filled ellipse, for the things in a dungeon that are not built square.
static func ellipse(canvas: Image, centre: Vector2i, radii: Vector2i, colour: Color) -> void:
	for y in range(-radii.y, radii.y + 1):
		for x in range(-radii.x, radii.x + 1):
			var unit: Vector2 = Vector2(
				float(x) / float(maxi(radii.x, 1)), float(y) / float(maxi(radii.y, 1))
			)
			if unit.length_squared() <= 1.0:
				px(canvas, centre.x + x, centre.y + y, colour)


static func fill(canvas: Image, rect: Rect2i, colour: Color) -> void:
	# A rectangle with no width or height fills nothing, and asking the engine to
	# intersect one prints an error for every such step of a narrowing shape.
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	var clipped: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, canvas.get_size()))
	if clipped.has_area():
		canvas.fill_rect(clipped, colour)


static func px(canvas: Image, x: int, y: int, colour: Color) -> void:
	if x >= 0 and y >= 0 and x < canvas.get_width() and y < canvas.get_height():
		canvas.set_pixel(x, y, colour)


## Every clear pixel touching the body along an edge becomes [param ink].
static func outline(canvas: Image, ink: Color) -> void:
	var size: Vector2i = canvas.get_size()
	var edges: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			if canvas.get_pixel(x, y).a > 0.0:
				continue
			for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var near: Vector2i = Vector2i(x, y) + offset
				if near.x < 0 or near.y < 0 or near.x >= size.x or near.y >= size.y:
					continue
				var colour: Color = canvas.get_pixelv(near)
				if colour.a > 0.0 and colour != ink:
					edges.append(Vector2i(x, y))
					break
	for edge in edges:
		canvas.set_pixelv(edge, ink)
