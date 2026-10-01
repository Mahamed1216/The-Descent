class_name FixtureArt
extends RefCounted
## Draws a fixture from the painted atlas, where [FixturePainter] says it goes.
##
## Every door, brazier, urn, plate and gate draws through here, so what a thing
## looks like and where its art sits are one decision in one place rather than a
## rectangle hand-placed in each scene.
##
## Drawn onto the node's own canvas, which is what keeps darkness honest. A fixture
## on a canvas layer of its own would ignore [CanvasModulate] and shine out of an
## unlit room; drawn here it is as black as the floor it stands on until something
## lights it, and the shadow overlay covers it when it is out of sight.

const ATLAS: String = "res://assets/props/dungeon_fixtures.png"

static var _atlas: Texture2D = null


## Draws [param kind] on [param canvas], tinted by [param tint].
##
## Call it from a `_draw`; the caller decides when, which is how a flame is drawn
## only while its fire burns.
static func draw(canvas: CanvasItem, kind: StringName, tint: Color = Color.WHITE) -> void:
	draw_in(canvas, kind, FixturePainter.rect_of(kind), tint)


## Draws [param kind] stretched to [param rect].
##
## For fixtures whose size is decided by the floor rather than by the painter: a
## door fills the panel it blocks, whatever the passage is. Art that stayed its own
## size would leave a shut door with a gap of daylight down one side while the
## collision shape said otherwise.
static func draw_in(
	canvas: CanvasItem, kind: StringName, rect: Rect2, tint: Color = Color.WHITE
) -> void:
	var region: Rect2i = FixturePainter.region_of(kind)
	if not region.has_area():
		return
	canvas.draw_texture_rect_region(texture(), rect, Rect2(region), tint)
	# The same picture for the 3D view, which stands it up as a card.
	CardRecord.note(canvas, texture(), rect, Rect2(region), tint)


## The atlas with its normal map, loaded once for every fixture in the game.
static func texture() -> Texture2D:
	if _atlas == null:
		_atlas = LitTexture.load_from(ATLAS)
	return _atlas
