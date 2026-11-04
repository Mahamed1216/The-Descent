class_name GridView
extends Control
## Draws one [InventoryGrid] and turns mouse positions into cells.
##
## Everything this knows is where the cells are. Whether a click may take, place
## or turn an item is [InventoryCursor]'s business, which is why packing can be
## tested without a screen and this file has no rules in it worth arguing about.
##
## Drawn at the game's own 960x540 resolution, so the cell size is in real pixels
## and the border lines are one pixel wide. There is no scaling here: the viewport
## stretch does that, integer only, and anything drawn at a fraction of a pixel
## would shimmer as the camera moves.

## Emitted when a cell is clicked, with the cell under the mouse.
signal cell_pressed(cell: Vector2i)
## Emitted when the mouse moves to a different cell.
signal hovered_cell_changed(cell: Vector2i)

## Cell used by [signal hovered_cell_changed] when the mouse leaves the grid.
const NO_CELL: Vector2i = Vector2i(-1, -1)

## The side of one cell, in pixels. Read from the painter rather than set here,
## because an item's icon is painted to exactly the footprint it takes up: two
## numbers for one measurement is two numbers that can drift apart, and a drift
## would show as every icon a pixel out of its own cells.
const CELL_SIZE: int = ItemPainter.CELL

const COLOUR_BACKDROP: Color = Color(0.09, 0.08, 0.10, 0.94)
const COLOUR_CELL: Color = Color(0.17, 0.16, 0.19, 1.0)
const COLOUR_LINE: Color = Color(0.26, 0.24, 0.28, 1.0)
const COLOUR_ITEM_EDGE: Color = Color(0.05, 0.04, 0.06, 1.0)

## How strongly rarity shows behind an icon. Faint, because it sits under the
## picture rather than instead of it.
const COLOUR_RARITY_ALPHA: float = 0.5
const COLOUR_HOVER: Color = Color(0.92, 0.90, 0.86, 0.22)
const COLOUR_FITS: Color = Color(0.45, 0.78, 0.45, 0.45)
const COLOUR_BLOCKED: Color = Color(0.86, 0.30, 0.28, 0.45)

var _grid: InventoryGrid = null
var _cursor: InventoryCursor = null
var _hovered: Vector2i = NO_CELL


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## Binds the grid this draws and the hand that acts on it.
func setup(grid: InventoryGrid, cursor: InventoryCursor) -> void:
	_grid = grid
	_cursor = cursor
	custom_minimum_size = Vector2(cell_span(grid))
	size = custom_minimum_size
	queue_redraw()


## Pixel size of a whole grid, borders included.
static func cell_span(grid: InventoryGrid) -> Vector2i:
	if grid == null:
		return Vector2i.ZERO
	return grid.get_size() * CELL_SIZE + Vector2i.ONE


## The cell under [param local] pixels, or [constant NO_CELL] if outside.
func cell_at(local: Vector2) -> Vector2i:
	if _grid == null:
		return NO_CELL
	var cell: Vector2i = Vector2i((local / float(CELL_SIZE)).floor())
	var bounds: Vector2i = _grid.get_size()
	if cell.x < 0 or cell.y < 0 or cell.x >= bounds.x or cell.y >= bounds.y:
		return NO_CELL
	return cell


## Which cell the mouse is over, or [constant NO_CELL].
func get_hovered_cell() -> Vector2i:
	return _hovered


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_set_hovered(cell_at(motion.position))
		return

	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return

	var cell: Vector2i = cell_at(click.position)
	if cell != NO_CELL:
		accept_event()
		cell_pressed.emit(cell)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_set_hovered(NO_CELL)


func _set_hovered(cell: Vector2i) -> void:
	if cell == _hovered:
		return
	_hovered = cell
	hovered_cell_changed.emit(cell)
	queue_redraw()


func _draw() -> void:
	if _grid == null:
		return

	var bounds: Vector2i = _grid.get_size()
	draw_rect(Rect2(Vector2.ZERO, Vector2(cell_span(_grid))), COLOUR_BACKDROP, true)

	for y in bounds.y:
		for x in bounds.x:
			draw_rect(_cell_rect(Vector2i(x, y)).grow(-1.0), COLOUR_CELL, true)

	for x in bounds.x + 1:
		var column: float = float(x * CELL_SIZE)
		draw_line(Vector2(column, 0.0), Vector2(column, float(bounds.y * CELL_SIZE)), COLOUR_LINE)
	for y in bounds.y + 1:
		var row: float = float(y * CELL_SIZE)
		draw_line(Vector2(0.0, row), Vector2(float(bounds.x * CELL_SIZE), row), COLOUR_LINE)

	for placement in _grid.get_placements():
		_draw_placement(placement)

	_draw_hover()


## An item in the pack: its rarity behind it, its icon on top of that.
##
## The rarity stays a block of colour under the icon rather than tinting it. Rarity
## is a fact about the roll and the icon is a picture of the thing, and a player
## sorting a pack is reading both at once: what it is, and whether it was worth
## carrying out.
func _draw_placement(placement: InventoryGrid.Placement) -> void:
	var area: Rect2 = Rect2(
		Vector2(placement.origin * CELL_SIZE), Vector2(placement.footprint() * CELL_SIZE)
	)
	draw_rect(area.grow(-1.0), COLOUR_ITEM_EDGE, true)
	var rarity: Color = ItemRarity.colour_for(placement.item.rarity)
	rarity.a = COLOUR_RARITY_ALPHA
	draw_rect(area.grow(-2.0), rarity, true)

	var id: StringName = placement.item.definition.id
	if not ItemArt.has_icon(id):
		draw_rect(area.grow(-2.0), ItemRarity.colour_for(placement.item.rarity), true)
		return

	var upright: Rect2 = Rect2(Vector2.ZERO, Vector2(ItemPainter.region_of(id).size))
	# Worn in its dye's colour, when it has one; decision 0040.
	var dyed: Color = DyeBook.tint_of(placement.item)
	if not placement.rotated:
		ItemArt.draw(self, id, Rect2(area.position, upright.size), dyed)
		_draw_count(placement.item, area)
		return

	# Turned with the item, because turning one is how it was made to fit and a
	# sword lying across three cells should be lying down. Rotated a quarter turn
	# about the top right of the area, which is where an upright icon's own corner
	# lands once it is on its side.
	draw_set_transform(area.position + Vector2(area.size.x, 0.0), PI * 0.5, Vector2.ONE)
	ItemArt.draw(self, id, upright, dyed)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_count(placement.item, area)


## How many arrows a bundle holds, in its cell's corner as the belt shows a count: a bundle of
## twenty and one of two take the same cell, and only this tells them apart. Decision 0070.
func _draw_count(item: ItemInstance, area: Rect2) -> void:
	if not Quiver.is_ammo(item):
		return
	PixelText.draw_right(
		self,
		"%d" % Quiver.count_of(item),
		Vector2(area.end.x - 1.0, area.end.y - float(GlyphPainter.CELL.y)),
		Color.WHITE
	)


## Shows whether the held item would go where the mouse is.
##
## The whole reason rotation is worth having is that a refusal is visible before
## the click rather than after it.
func _draw_hover() -> void:
	if _hovered == NO_CELL:
		return

	if _cursor == null or not _cursor.is_holding():
		draw_rect(_cell_rect(_hovered), COLOUR_HOVER, true)
		return

	var area: Rect2 = Rect2(Vector2(_hovered * CELL_SIZE), Vector2(_cursor.footprint() * CELL_SIZE))
	var fits: bool = _grid.can_place(_cursor.get_item(), _hovered, _cursor.is_rotated())
	draw_rect(area, COLOUR_FITS if fits else COLOUR_BLOCKED, true)


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * CELL_SIZE), Vector2(CELL_SIZE, CELL_SIZE))
