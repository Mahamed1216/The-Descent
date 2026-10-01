class_name CardRecord
extends RefCounted
## What each canvas in the world drew the last time it drew, so the 3D view can stand the
## same pictures up as cards.
##
## Fixtures, items and the fingers round a torch's handle are all drawn through a couple of
## helpers ([FixtureArt], [ItemArt]), which note each picture here as they draw it. The 3D
## view then shows exactly what the 2D world would have shown, from the same decisions:
## a flame only while its fire burns, an urn spent once searched, a crate broken open. None
## of that has to be taught to the 3D view a second time.
##
## Nothing is kept unless a 3D view has switched recording on.


## One picture a canvas drew: part of a texture, where it went in the canvas's own pixels,
## the tint it was drawn with, and whether it is drawn smoothly whatever the canvas's own
## filter, as a piece of a detailed character sheet is. A rect of negative width was drawn
## mirrored.
class Layer:
	extends RefCounted

	var texture: Texture2D = null
	var rect: Rect2 = Rect2()
	var region: Rect2 = Rect2()
	var tint: Color = Color.WHITE
	var smooth: bool = false

	func _init(
		picture: Texture2D,
		place: Rect2,
		source: Rect2,
		colour: Color = Color.WHITE,
		drawn_smoothly: bool = false
	) -> void:
		texture = picture
		rect = place
		region = source
		tint = colour
		smooth = drawn_smoothly


## Whether pictures are being noted at all.
static var recording: bool = false

## Every canvas's pictures from its latest drawing, by instance id, and the frame each set
## was noted in.
static var _layers: Dictionary = {}
static var _noted: Dictionary = {}

## The frame each watched canvas last drew in, whether or not it drew anything noted.
static var _drawn: Dictionary = {}


## Notes that [param canvas] drew [param source] of [param texture] into [param place],
## smoothly when [param smooth]. The first note of a frame replaces whatever the canvas
## drew before.
static func note(
	canvas: CanvasItem,
	texture: Texture2D,
	place: Rect2,
	source: Rect2,
	tint: Color,
	smooth: bool = false
) -> void:
	if not recording or canvas == null:
		return
	var id: int = canvas.get_instance_id()
	var frame: int = Engine.get_process_frames()
	if _noted.get(id, -1) != frame:
		_noted[id] = frame
		_layers[id] = []
	(_layers[id] as Array).append(Layer.new(texture, place, source, tint, smooth))


## Starts telling apart a drawing of nothing from no drawing at all, for [param canvas].
static func watch(canvas: CanvasItem) -> void:
	var id: int = canvas.get_instance_id()
	if _drawn.has(id):
		return
	_drawn[id] = -1
	canvas.draw.connect(func() -> void: _drawn[id] = Engine.get_process_frames())


## Whether [param canvas] has ever had a picture noted.
static func has_layers(canvas: CanvasItem) -> bool:
	return _layers.has(canvas.get_instance_id())


## The pictures [param canvas] drew the last time it drew: none if its latest drawing
## noted nothing.
static func layers_of(canvas: CanvasItem) -> Array:
	var id: int = canvas.get_instance_id()
	if not _layers.has(id):
		return []
	if _drawn.has(id) and int(_drawn[id]) > int(_noted.get(id, -1)):
		return []
	return _layers[id]


## Forgets everything, for a floor that is going away.
static func clear() -> void:
	_layers.clear()
	_noted.clear()
	_drawn.clear()
