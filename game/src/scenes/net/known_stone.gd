class_name KnownStone
extends Node2D
## The floor's walls and pits as a player's machine knows them online (decision 0053): collision,
## so the player's own steps can be run ahead of the server, and sight lines, so the darkness on
## their screen is worked out as offline, both built from the tiles the server has shown.
##
## Built a piece at a time, a room's cell across, and a piece built again whenever new tiles of it
## are shown. What has not been shown is not there to walk into or to see past: the server
## decides where a player really is, and walking into an unseen wall is only corrected late.

## Emitted when a piece's known stone is built again, for whatever draws it.
signal piece_built(piece: Vector2i, shape: FloorShape)

## The least time between building pieces again, in seconds. A player walking into new ground is
## shown a few tiles on nearly every word from the server, and building a piece's collision and
## its stone a dozen times a second would cost more than every frame can spare.
const BUILD_EVERY: float = 0.2

var ground: KnownGround = KnownGround.new()

## The node holding each built piece, by piece.
var _pieces: Dictionary = {}
## Pieces shown new tiles and not yet built again.
var _waiting: Array[Vector2i] = []
var _since_built: float = BUILD_EVERY
var _controller: VisibilityController = null
## The floor known so far, in world pixels.
var _bounds: Rect2 = Rect2()


func _ready() -> void:
	_controller = VisibilityController.find(self)


## Takes in tiles the server showed. Every piece they change is built again soon: at once if none
## was built lately, or with the next pieces otherwise.
func learn(tiles: PackedInt32Array, kinds: PackedByteArray) -> void:
	for piece in ground.learn(tiles, kinds):
		if not _waiting.has(piece):
			_waiting.append(piece)
	if _since_built >= BUILD_EVERY:
		build_waiting()


## Builds now every piece waiting to be built.
func build_waiting() -> void:
	_since_built = 0.0
	for piece in _waiting:
		_build(piece)
	_waiting.clear()


func _process(delta: float) -> void:
	_since_built += delta
	if not _waiting.is_empty() and _since_built >= BUILD_EVERY:
		build_waiting()


## The floor known so far, in world pixels.
func known_bounds() -> Rect2:
	return _bounds


## Forgets the floor, as on going down to the next (decision 0055).
func clear() -> void:
	for piece: Vector2i in _pieces.keys():
		var holder: Node2D = _pieces[piece]
		var walls: Node = holder.get_node_or_null("Walls")
		if walls != null and _controller != null:
			_controller.clear_blocker(walls)
		holder.queue_free()
	_pieces.clear()
	_waiting.clear()
	_bounds = Rect2()
	ground = KnownGround.new()


func _build(piece: Vector2i) -> void:
	var shape: FloorShape = ground.shape_of_piece(piece)
	var old: Node2D = _pieces.get(piece, null)
	if old != null:
		var walls: Node = old.get_node_or_null("Walls")
		if walls != null and _controller != null:
			_controller.clear_blocker(walls)
		old.queue_free()
	var holder: Node2D = Node2D.new()
	holder.name = "Piece%d_%d" % [piece.x, piece.y]
	add_child(holder)
	_pieces[piece] = holder
	if not shape.walls.is_empty():
		WallGeometry.build(holder, shape.walls, _controller)
	if not shape.pits.is_empty():
		# A pit stops a body and never sight, as offline.
		var pits: StaticBody2D = StaticBody2D.new()
		pits.name = "Pits"
		pits.collision_layer = WallGeometry.WORLD_LAYER
		pits.collision_mask = 0
		for rect in shape.pits:
			var box: CollisionShape2D = CollisionShape2D.new()
			var square: RectangleShape2D = RectangleShape2D.new()
			square.size = rect.size
			box.shape = square
			box.position = rect.get_center()
			pits.add_child(box)
		holder.add_child(pits)
	var extent: Rect2 = shape.get_bounds()
	if extent.has_area():
		_bounds = extent if not _bounds.has_area() else _bounds.merge(extent)
	piece_built.emit(piece, shape)
