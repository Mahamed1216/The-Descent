class_name KnownGround
extends RefCounted
## The floor as one player has been shown it, tile by tile (decision 0053).
##
## Online, a client is never given a floor's seed or its plan: either would let a modified
## client draw every room it never saw. The instance server sends each tile as the player first
## sees it, and this keeps them. Everything the client builds of the floor, its collision, its
## sight lines and its 3D stone, is built from here, so a client knows exactly the architecture
## its player has seen and no more.
##
## The floor is cut into pieces a room's cell across, as the 3D stone is, so a newly seen tile
## rebuilds only its own piece. Within a piece, tiles of a kind are merged into as few
## rectangles as possible, because collision, sight and drawing all cost per rectangle.

## The kinds a tile can be, as [GroundGrid] names them.
const KINDS: Array[int] = [
	GroundGrid.Kind.FLOOR,
	GroundGrid.Kind.PIT,
	GroundGrid.Kind.BRIDGE,
	GroundGrid.Kind.WALL,
	GroundGrid.Kind.STAIRS,
]

## Edge length of a tile, in pixels.
var tile_size: int = 32

## The size of a piece, in pixels: a room's cell, as the 3D stone is cut.
var piece_size: Vector2 = Architecture.PIECE

## Tile to kind, for every tile shown so far.
var _kinds: Dictionary = {}


func _init(tile: int = 32) -> void:
	tile_size = maxi(1, tile)


## How many tiles are known.
func size() -> int:
	return _kinds.size()


## What [param tile] is, or [constant GroundGrid.Kind.NONE] while it is unknown.
func kind_at(tile: Vector2i) -> int:
	return _kinds.get(tile, GroundGrid.Kind.NONE)


## Takes in tiles: [param tiles] holds them as x, y pairs and [param kinds] what each is. Answers
## the pieces that changed, each once. A tile already known as the same kind changes nothing; a
## kind that is not one a tile can be is ignored.
func learn(tiles: PackedInt32Array, kinds: PackedByteArray) -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	var count: int = mini(int(tiles.size() / 2.0), kinds.size())
	for index in count:
		var tile: Vector2i = Vector2i(tiles[index * 2], tiles[index * 2 + 1])
		var kind: int = kinds[index]
		if not KINDS.has(kind) or _kinds.get(tile, GroundGrid.Kind.NONE) == kind:
			continue
		_kinds[tile] = kind
		var piece: Vector2i = piece_of(tile)
		if not changed.has(piece):
			changed.append(piece)
	return changed


## The piece [param tile] belongs to.
func piece_of(tile: Vector2i) -> Vector2i:
	var at: Vector2 = Vector2(tile * tile_size)
	return Vector2i(floori(at.x / piece_size.x), floori(at.y / piece_size.y))


## Every piece that holds a known tile.
func pieces() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for tile: Vector2i in _kinds.keys():
		var piece: Vector2i = piece_of(tile)
		if not found.has(piece):
			found.append(piece)
	return found


## The known architecture of [param piece], as the rectangles a [FloorShape] holds.
func shape_of_piece(piece: Vector2i) -> FloorShape:
	var first: Vector2i = _first_tile_of(piece)
	var last: Vector2i = _first_tile_of(piece + Vector2i.ONE)
	return _shape_over(Rect2i(first, last - first))


## Everything known, as one [FloorShape].
func shape() -> FloorShape:
	if _kinds.is_empty():
		return FloorShape.new([], [], [], [], tile_size)
	var low: Vector2i = _kinds.keys()[0]
	var high: Vector2i = low
	for tile: Vector2i in _kinds.keys():
		low = Vector2i(mini(low.x, tile.x), mini(low.y, tile.y))
		high = Vector2i(maxi(high.x, tile.x), maxi(high.y, tile.y))
	return _shape_over(Rect2i(low, high - low + Vector2i.ONE))


## The first tile of [param piece]: the one whose top left corner is the piece's.
func _first_tile_of(piece: Vector2i) -> Vector2i:
	var corner: Vector2 = Vector2(piece) * piece_size
	return Vector2i(ceili(corner.x / tile_size), ceili(corner.y / tile_size))


## The known tiles inside [param area], in tiles, merged kind by kind into rectangles.
func _shape_over(area: Rect2i) -> FloorShape:
	var shape: FloorShape = FloorShape.new(
		_rects_of(area, GroundGrid.Kind.WALL),
		_rects_of(area, GroundGrid.Kind.FLOOR),
		_rects_of(area, GroundGrid.Kind.PIT),
		_rects_of(area, GroundGrid.Kind.BRIDGE),
		tile_size
	)
	shape.stairs = _rects_of(area, GroundGrid.Kind.STAIRS)
	return shape


## The tiles of [param kind] inside [param area], merged: runs along each row first, then each
## run joined to the identical runs of the rows below it.
func _rects_of(area: Rect2i, kind: int) -> Array[Rect2]:
	var open: Dictionary = {}
	var rects: Array[Rect2] = []
	for y in range(area.position.y, area.end.y):
		var runs: Dictionary = {}
		# Whether a run is under way is kept apart from where it began: a floor reaches below
		# zero, so no tile number can stand for "none".
		var running: bool = false
		var start: int = 0
		for x in range(area.position.x, area.end.x + 1):
			var inside: bool = x < area.end.x and _kinds.get(Vector2i(x, y), -1) == kind
			if inside and not running:
				running = true
				start = x
			elif not inside and running:
				runs[Vector2i(start, x - start)] = y
				running = false
		# A run open since an earlier row carries on if this row has it too; otherwise it ends.
		for run: Vector2i in open.keys():
			if runs.has(run):
				runs[run] = open[run]
			else:
				rects.append(_rect(run, open[run], y))
		open = runs
	for run: Vector2i in open.keys():
		rects.append(_rect(run, open[run], area.end.y))
	return rects


## The rectangle, in pixels, of [param run] (its first tile and its length along x) from row
## [param top] down to, but not including, row [param bottom].
func _rect(run: Vector2i, top: int, bottom: int) -> Rect2:
	return Rect2(
		Vector2(run.x * tile_size, top * tile_size),
		Vector2(run.y * tile_size, (bottom - top) * tile_size)
	)
