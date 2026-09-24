class_name FloorTiles
extends RefCounted
## Draws a [TileLayout] with the painted catacomb tileset.
##
## Four layers, because the parts of a wall do not take light the same way. Floors
## and brick faces take a torch's full colour, as in the references; the tops of
## walls take only some of its brightness and little of its colour, which is what
## keeps the stone around a lit room cold and outlines the room against the dark.
## Edge lines sit over both.
##
## Nothing here decides where a tile goes. [TileLayout] does, from the same
## rectangles that block movement, light and sight.

const TILESET: String = "res://assets/tiles/catacomb_tiles.png"
const WALL_TOP_SHADER: String = "res://assets/shaders/wall_light.gdshader"

const FLOOR_LAYER: String = "Floor"
const PIT_LAYER: String = "Pits"
const BRIDGE_LAYER: String = "Bridges"
const DECAL_LAYER: String = "FloorDecals"
const FACE_LAYER: String = "WallFaces"
const TOP_LAYER: String = "WallTops"
const EDGE_LAYER: String = "WallEdges"

## Below everything that stands on the floor, and each by its own z rather than
## by tree order: the level sorts its children by height, and a stain must never
## sort under the slab it lies on.
const FLOOR_Z: int = -13
const DECAL_Z: int = -12
const WALL_Z: int = -11
const EDGE_Z: int = -10

## Things a body walks over or past rather than around: scattered bones, a hung
## banner, a pressure plate, a dropped item. Over the tiles and under everyone, so
## a foot on a bone is never drawn behind it. Everything a body has to go around
## stands at zero and sorts by where it meets the floor.
const LYING_Z: int = -9


## Builds the layers for [param layout] under [param parent].
static func build(layout: TileLayout.Layout, parent: Node) -> void:
	var tile_set: TileSet = make_tile_set()

	_layer(parent, tile_set, FLOOR_LAYER, FLOOR_Z, layout.floor)
	_layer(parent, tile_set, PIT_LAYER, FLOOR_Z, layout.pits)
	_layer(parent, tile_set, BRIDGE_LAYER, FLOOR_Z, layout.bridges)
	_layer(parent, tile_set, DECAL_LAYER, DECAL_Z, layout.decals)
	_layer(parent, tile_set, FACE_LAYER, WALL_Z, layout.faces)
	var tops: TileMapLayer = _layer(parent, tile_set, TOP_LAYER, WALL_Z, layout.tops)
	_layer(parent, tile_set, EDGE_LAYER, EDGE_Z, layout.edges)

	var cold: ShaderMaterial = ShaderMaterial.new()
	cold.shader = load(WALL_TOP_SHADER)
	tops.material = cold


## A tile set over the whole painted atlas, one tile per atlas cell, lit through the
## atlas's normal map so a torch picks out every bevel and joint.
static func make_tile_set() -> TileSet:
	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = LitTexture.load_from(TILESET)
	source.texture_region_size = Vector2i(TilePainter.TILE, TilePainter.TILE)
	for y in TilePainter.ROWS:
		for x in TilePainter.COLUMNS:
			source.create_tile(Vector2i(x, y))

	var tile_set: TileSet = TileSet.new()
	tile_set.tile_size = Vector2i(TilePainter.TILE, TilePainter.TILE)
	tile_set.add_source(source, 0)
	return tile_set


static func _layer(
	parent: Node, tile_set: TileSet, label: String, z: int, cells: Dictionary
) -> TileMapLayer:
	var layer: TileMapLayer = TileMapLayer.new()
	layer.name = label
	layer.tile_set = tile_set
	layer.z_index = z
	for cell: Vector2i in cells.keys():
		layer.set_cell(cell, 0, cells[cell])
	parent.add_child(layer)
	return layer
