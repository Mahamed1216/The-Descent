class_name ItemArt
extends RefCounted
## Draws an item's icon from the painted atlas, where [ItemPainter] says it goes.
##
## Every place an item is shown draws through here — the pack, the worn column, the
## thing under the cursor — so what an item looks like is one decision in one place
## rather than a rectangle hand-placed in each screen.
##
## An item nobody has drawn yet returns false rather than drawing nothing silently,
## so the caller can fall back to the coloured block the interface used before any
## of this existed. A new item then looks unfinished instead of invisible.

const ATLAS: String = "res://assets/items/item_icons.png"

static var _atlas: Texture2D = null


## Draws [param id] into [param rect], tinted by [param tint]. False if there is no
## icon for it.
##
## The icon is painted at exactly the item's footprint, so [param rect] is normally
## that footprint in cells multiplied by [constant ItemPainter.CELL] and nothing is
## scaled. A larger rect stretches it, which the worn column uses to show a big
## item small.
static func draw(
	canvas: CanvasItem, id: StringName, rect: Rect2, tint: Color = Color.WHITE
) -> bool:
	var region: Rect2i = ItemPainter.region_of(ItemLooks.resolve(id))
	if not region.has_area():
		return false
	# An item drawn as another's picture wears its own colour over it; see [ItemLooks].
	var ink: Color = tint * ItemLooks.tint_of(id)
	canvas.draw_texture_rect_region(texture(), rect, Rect2(region), ink)
	# The same picture for the 3D view, which stands it up as a card.
	CardRecord.note(canvas, texture(), rect, Rect2(region), ink)
	return true


## The rect an icon of [param id] fills at its own size, placed at [param at].
static func rect_at(id: StringName, at: Vector2) -> Rect2:
	return Rect2(at, Vector2(ItemPainter.region_of(ItemLooks.resolve(id)).size))


## Whether anybody has painted [param id].
static func has_icon(id: StringName) -> bool:
	return ItemPainter.region_of(ItemLooks.resolve(id)).has_area()


## The atlas, loaded once for every item in the game.
static func texture() -> Texture2D:
	if _atlas == null:
		_atlas = load(ATLAS) as Texture2D
	return _atlas
