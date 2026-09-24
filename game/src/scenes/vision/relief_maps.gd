class_name ReliefMaps
extends RefCounted
## Every normal map the game ships, and how each one is made from its art.
##
## One list for the tool that writes them and the test that holds them to the art, the
## same arrangement the painters have with their atlases: change a tile, a prop or a
## character and forgetting to remake its normal map is a failing test rather than a
## wall lit as if it were still the old one.
##
## Remake them all from the repository root with:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/paint_relief.gd

## How far in from its silhouette a prop rounds over, and how much its painting stands
## out from that, in pixels. Props are furniture and remains: a sarcophagus, a pile of
## skulls, a candelabrum. Edges are tight and the painted detail carries the rest.
const PROP_ROUNDNESS: float = 3.0
const PROP_DETAIL: float = 2.5

## The same for fixtures: doors, braziers, urns, plates, the gate.
const FIXTURE_ROUNDNESS: float = 3.0
const FIXTURE_DETAIL: float = 2.5

## The same for characters, whose bodies are rounder than anything else in the world:
## a limb is a cylinder and a torso a barrel, so they round over further than a prop.
const CHARACTER_ROUNDNESS: float = 5.0
const CHARACTER_DETAIL: float = 3.0


## The art that has a normal map, in the order it is made: the tileset, the props, the
## fixtures and then every character sheet there is.
static func sources() -> PackedStringArray:
	var paths: PackedStringArray = PackedStringArray(
		[FloorTiles.TILESET, FloorBuilder.PROP_ATLAS, FixtureArt.ATLAS]
	)
	paths.append_array(character_sheets())
	return paths


## Every character sheet in [constant CharacterArt.SHEET_DIR], by name.
static func character_sheets() -> PackedStringArray:
	var sheets: PackedStringArray = PackedStringArray()
	var folder: DirAccess = DirAccess.open(CharacterArt.SHEET_DIR)
	if folder == null:
		return sheets
	var names: PackedStringArray = folder.get_files()
	names.sort()
	for name in names:
		if name.ends_with(".png") and not name.get_basename().ends_with("_normal"):
			sheets.append("%s/%s" % [CharacterArt.SHEET_DIR, name])
	return sheets


## The normal map for [param albedo], which is the art at [param path].
static func make(path: String, albedo: Image) -> Image:
	var art: Image = Image.new()
	art.copy_from(albedo)
	art.convert(Image.FORMAT_RGBA8)
	if path == FloorTiles.TILESET:
		return TileRelief.paint(art)
	if path == FloorBuilder.PROP_ATLAS:
		return Relief.object_map(art, PROP_ROUNDNESS, PROP_DETAIL)
	if path == FixtureArt.ATLAS:
		return Relief.object_map(art, FIXTURE_ROUNDNESS, FIXTURE_DETAIL)
	return Relief.object_map(art, CHARACTER_ROUNDNESS, CHARACTER_DETAIL, character_areas(art))


## The part of each cell of a character sheet that is drawn, with a clear pixel round it.
##
## Worked cell by cell rather than over the whole sheet, which is mostly empty, and so
## a raised sword in one cell can never be measured against a body in the next.
static func character_areas(sheet: Image) -> Array[Rect2i]:
	var cell: Vector2i = CharacterFrames.cell_in(sheet.get_size())
	var areas: Array[Rect2i] = []
	if cell.x <= 0 or cell.y <= 0:
		return areas
	for row in sheet.get_height() / cell.y:
		for column in sheet.get_width() / cell.x:
			var bounds: Rect2i = Rect2i(Vector2i(column, row) * cell, cell)
			var used: Rect2i = sheet.get_region(bounds).get_used_rect()
			if not used.has_area():
				continue
			areas.append(
				Rect2i(bounds.position + used.position, used.size).grow(1).intersection(bounds)
			)
	return areas
