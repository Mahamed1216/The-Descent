class_name MapScreen
extends Control
## The map: the parts of this floor the player has seen, and nothing else.
##
## Starts blank and fills in as rooms are lit and looked at. It is drawn from a
## [FloorMap], which knows where the walls are, and the [ExploredMap] of cells the
## player has seen, which knows nothing else, so the map can hold no creature, no
## loot and no trap: there is nowhere in either for one to be. The design bible
## says no perfect minimap exists, and this is not one. It is what the delver
## remembers, and a room they crossed in the dark is not on it.
##
## The doors, the way out and the stairs down are marked once the ground beside
## them has been seen, because they are architecture: seen once, they are known.
## Where the player stands is marked because a body knows where it is.
##
## Opening it does not stop the floor. Reading a map in a catacomb is a risk like
## any other, taken with whatever is in the room still moving.

## Room left round the map, in pixels, for its title and its hint.
const MARGIN: Vector2 = Vector2(48.0, 56.0)

## Largest and smallest pixels to a tile. A floor barely begun is drawn large, and a
## whole floor still fits.
const MAX_SCALE: int = 8
const MIN_SCALE: int = 1

## Tiles of empty border kept round what is known, so the map does not end at the
## edge of the last wall seen.
const BORDER: int = 3

## How far from a door, in tiles, seen ground has to be for the door to be marked.
## A doorway runs through two walls of two tiles each, and its middle is two tiles
## from the ground on either side.
const DOOR_REACH: int = 3

const COLOUR_BACKDROP: Color = Color(0.02, 0.02, 0.03, 0.93)
const COLOUR_FLOOR: Color = Color(0.33, 0.29, 0.25, 1.0)
const COLOUR_WALL: Color = Color(0.76, 0.67, 0.53, 1.0)
const COLOUR_PIT: Color = Color(0.09, 0.08, 0.10, 1.0)
const COLOUR_DOOR: Color = Color(0.84, 0.52, 0.25, 1.0)
const COLOUR_EXIT: Color = Color(0.45, 0.85, 0.80, 1.0)
const COLOUR_STAIRS: Color = Color(0.88, 0.80, 0.52, 1.0)
const COLOUR_PLAYER: Color = Color(1.0, 0.88, 0.48, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)


## Something on the floor worth marking once it has been seen.
class Landmark:
	extends RefCounted

	## Where it is, in world pixels.
	var position: Vector2
	## &"door_h", &"door_v", &"exit" or &"stairs".
	var kind: StringName

	func _init(at: Vector2 = Vector2.ZERO, what: StringName = &"") -> void:
		position = at
		kind = what


var _map: FloorMap = null
var _explored: ExploredMap = null
var _player: Node2D = null
var _landmarks: Array[Landmark] = []
var _known: Dictionary = {}
var _read: int = 0
var _known_bounds: Rect2i = Rect2i()
var _image: Image = null
var _texture: ImageTexture = null
var _stale: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false


## Binds the floor this maps, the memory it is drawn from and the player it marks.
func bind(map: FloorMap, explored: ExploredMap, player: Node2D) -> void:
	_map = map
	_explored = explored
	_player = player
	_known.clear()
	_read = 0
	_known_bounds = Rect2i()
	var bounds: Rect2i = map.get_bounds()
	_image = Image.create_empty(
		maxi(1, bounds.size.x), maxi(1, bounds.size.y), false, Image.FORMAT_RGBA8
	)
	_texture = ImageTexture.create_from_image(_image)
	_catch_up()


## Marks [param kind] at [param world_position] once the ground by it is seen.
func add_landmark(world_position: Vector2, kind: StringName) -> void:
	_landmarks.append(Landmark.new(world_position, kind))


func is_open() -> bool:
	return visible


func set_open(open: bool) -> void:
	if open == visible or (open and _map == null):
		return
	visible = open
	if open:
		_catch_up()
		queue_redraw()


func toggle() -> void:
	set_open(not visible)


## Every tile the map would draw, and what it is. For tests.
func known_tiles() -> Dictionary:
	_catch_up()
	return _known


## The landmarks the map would mark. For tests.
func shown_landmarks() -> Array[Landmark]:
	var shown: Array[Landmark] = []
	for landmark in _landmarks:
		if _is_known(landmark):
			shown.append(landmark)
	return shown


func _unhandled_input(event: InputEvent) -> void:
	# The pack hides the hud the map is drawn on. M pressed behind it would open a
	# map nobody can see, which then appears the moment the pack is shut.
	var layer: CanvasLayer = get_canvas_layer_node()
	if layer != null and not layer.visible:
		return
	if event.is_action_pressed("map"):
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("pause"):
		set_open(false)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_catch_up()
	if visible:
		queue_redraw()


## Takes in whatever has been seen since the map last looked.
##
## A step reveals a tile or two, so only those are worked out and painted rather
## than the floor being redrawn from nothing every frame.
func _catch_up() -> void:
	if _map == null or _explored == null:
		return
	var fresh: Array[Vector2i] = _explored.cells_since(_read)
	_read = _explored.get_explored_count()
	if fresh.is_empty():
		return

	var added: Array[Vector2i] = _map.remember_cells(fresh, _explored.get_cell_size(), _known)
	var origin: Vector2i = _map.get_bounds().position
	for tile in added:
		_image.set_pixelv(tile - origin, _colour_of(_known[tile]))
		var one: Rect2i = Rect2i(tile, Vector2i.ONE)
		_known_bounds = one if _known_bounds.size == Vector2i.ZERO else _known_bounds.merge(one)
	_stale = _stale or not added.is_empty()


func _colour_of(kind: int) -> Color:
	match kind:
		FloorMap.Kind.WALL:
			return COLOUR_WALL
		FloorMap.Kind.PIT:
			return COLOUR_PIT
	return COLOUR_FLOOR


func _is_known(landmark: Landmark) -> bool:
	var at: Vector2i = _map.tile_at(landmark.position)
	var reach: int = DOOR_REACH if landmark.kind.begins_with("door") else 1
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var kind: int = _known.get(at + Vector2i(dx, dy), FloorMap.Kind.NONE)
			if kind == FloorMap.Kind.FLOOR or kind == FloorMap.Kind.PIT:
				return true
	return false


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOUR_BACKDROP, true)
	# Centred at the top and kept to the right at the bottom, clear of the depth in
	# the top left corner and the meters in the bottom left, which the hud draws
	# over the map so they stay in view while it is open.
	var title: String = "MAP"
	PixelText.draw(
		self,
		title,
		Vector2(floorf((size.x - float(PixelText.width_of(title))) * 0.5), MARGIN.y - 36.0),
		COLOUR_TEXT
	)
	PixelText.draw_right(
		self, "M close", Vector2(size.x - MARGIN.x, size.y - MARGIN.y + 20.0), COLOUR_FAINT
	)
	if _map == null or _known_bounds.size == Vector2i.ZERO:
		return

	if _stale:
		_texture.update(_image)
		_stale = false

	var shown: Rect2i = _known_bounds.grow(BORDER).intersection(_map.get_bounds())
	var room: Vector2 = size - MARGIN * 2.0
	var scale: int = clampi(
		floori(minf(room.x / float(shown.size.x), room.y / float(shown.size.y))),
		MIN_SCALE,
		MAX_SCALE
	)
	var drawn: Vector2 = Vector2(shown.size * scale)
	var corner: Vector2 = (MARGIN + (room - drawn) * 0.5).floor()
	var origin: Vector2i = _map.get_bounds().position
	draw_texture_rect_region(
		_texture, Rect2(corner, drawn), Rect2(Vector2(shown.position - origin), Vector2(shown.size))
	)

	var tile: float = float(_map.get_tile_size())
	var to_map: Callable = func(world: Vector2) -> Vector2:
		return corner + (world / tile - Vector2(shown.position)) * float(scale)

	for landmark in shown_landmarks():
		_draw_landmark(landmark, to_map.call(landmark.position), float(scale))

	if _player != null:
		var at: Vector2 = to_map.call(_player.global_position)
		var dot: float = maxf(4.0, float(scale) * 1.5)
		draw_rect(Rect2(at - Vector2(dot, dot) * 0.5, Vector2(dot, dot)).grow(1.0), Color.BLACK)
		draw_rect(Rect2(at - Vector2(dot, dot) * 0.5, Vector2(dot, dot)), COLOUR_PLAYER)


func _draw_landmark(landmark: Landmark, at: Vector2, scale: float) -> void:
	match landmark.kind:
		&"door_h":
			draw_rect(
				Rect2(at - Vector2(scale * 2.0, scale * 0.5), Vector2(scale * 4.0, scale)),
				COLOUR_DOOR
			)
		&"door_v":
			draw_rect(
				Rect2(at - Vector2(scale * 0.5, scale * 2.0), Vector2(scale, scale * 4.0)),
				COLOUR_DOOR
			)
		&"exit":
			var half: float = maxf(4.0, scale * 1.5)
			draw_rect(
				Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0), COLOUR_EXIT, false, 2.0
			)
			draw_rect(Rect2(at - Vector2(half, half) * 0.5, Vector2(half, half)), COLOUR_EXIT)
		&"stairs":
			var step: float = maxf(2.0, scale * 0.75)
			for index in 3:
				draw_rect(
					Rect2(
						at + Vector2(-step * 2.0, step * (float(index) - 1.5)),
						Vector2(step * 4.0 - float(index) * step, step * 0.8)
					),
					COLOUR_STAIRS
				)
