class_name InventoryScreen
extends CanvasLayer
## The bag, the body and what both cost.
##
## Opens on the inventory action and reports it on [signal toggled], which is how
## whoever owns the screen takes control away while it is up: sorting a pack is
## not something to do while walking, and leaving the player steerable behind an
## open screen would make every pause a free reposition. The screen itself knows
## nothing about the player, only about a set of [Equipment].
##
## Every rule lives elsewhere. [InventoryGrid] decides what fits, [InventoryCursor]
## decides what a click may do, and [Loadout] decides what a slot accepts, so this
## file draws, labels and forwards input and nothing more.
##
## Written in the painted font rather than in labels, so the interface is the same
## material as the floor behind it: pixels on the locked palette at the game's own
## resolution, never a vector face hinted small and then scaled up.

## Emitted when the screen opens or closes, so audio and the HUD can react.
signal toggled(open: bool)

## One row per slot, tall enough to hold a one cell icon at its own size with a
## pixel of gutter either side, so a row and a cell are the same height.
const SLOT_ROW_HEIGHT: int = 24

## Wide enough for a slot's name, an item's icon and the item's own name without
## any of the three clipping: "accessory" is the longest slot name at 106 pixels
## and "Pallbearer's Cord" the longest item at 202.
const SLOT_LABEL_WIDTH: int = 440

## Where the icon and then the item's name start inside a row.
const SLOT_ICON_X: float = 120.0
const SLOT_NAME_X: float = 150.0

const COLOUR_DIM: Color = Color(0.03, 0.03, 0.04, 0.72)
const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.48, 0.46, 0.44, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.52, 0.30, 1.0)
const COLOUR_SLOT: Color = Color(0.15, 0.14, 0.17, 1.0)
const COLOUR_SLOT_TAKEN: Color = Color(0.22, 0.21, 0.25, 1.0)

var _equipment: Equipment = null
var _cursor: InventoryCursor = InventoryCursor.new()
var _slot_rects: Array[Rect2] = []

@onready var _root: Control = %Root
@onready var _grid_view: GridView = %GridView
@onready var _slots: Control = %Slots
@onready var _weight: PixelLabel = %Weight
@onready var _held: PixelLabel = %Held
@onready var _hint: PixelLabel = %Hint
@onready var _tooltip: ItemTooltip = %Tooltip


func _ready() -> void:
	visible = false
	# Built once rather than while drawing, so a click lands on the same row
	# whether or not the screen has been painted yet.
	for slot in ItemSlot.all():
		_slot_rects.append(
			Rect2(
				0.0,
				float(slot * SLOT_ROW_HEIGHT),
				float(SLOT_LABEL_WIDTH),
				float(SLOT_ROW_HEIGHT - 2)
			)
		)

	_cursor.changed.connect(_refresh)
	_slots.draw.connect(_draw_slots)
	_slots.gui_input.connect(_on_slots_input)
	_grid_view.cell_pressed.connect(_on_cell_pressed)
	_grid_view.hovered_cell_changed.connect(func(_cell: Vector2i) -> void: _refresh())
	_hint.text = "LMB take and place   R turn   RMB put back   Tab close"


## Binds the equipment this screen edits. Without one it stays shut.
func bind(equipment: Equipment) -> void:
	_equipment = equipment
	if equipment == null:
		return
	_grid_view.setup(equipment.get_inventory().get_grid(), _cursor)
	equipment.recomputed.connect(func(_summary: EquipmentSummary) -> void: _refresh())
	_refresh()


func is_open() -> bool:
	return visible


## Opens or shuts the screen.
##
## Shutting always puts a held item back first, so closing the bag can never be
## the way an item disappears.
func set_open(open: bool) -> void:
	if open == visible or (open and _equipment == null):
		return

	if not open and _cursor.is_holding():
		_return_held()

	visible = open
	_refresh()
	toggled.emit(open)


func toggle() -> void:
	set_open(not visible)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		toggle()
		get_viewport().set_input_as_handled()
		return

	if not visible:
		return

	if event.is_action_pressed("rotate_item"):
		_cursor.rotate_held()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		set_open(false)
		get_viewport().set_input_as_handled()
	elif _is_right_click(event):
		_return_held()
		get_viewport().set_input_as_handled()


func _is_right_click(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT


func _on_cell_pressed(cell: Vector2i) -> void:
	var grid: InventoryGrid = _equipment.get_inventory().get_grid()
	if _cursor.is_holding():
		_cursor.drop_on_grid(grid, cell)
	else:
		_cursor.take_from_grid(grid, cell)
	_notify_equipment()


func _on_slots_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return

	var slot: int = _slot_at(click.position)
	if slot < 0:
		return
	_slots.accept_event()

	var loadout: Loadout = _equipment.get_loadout()
	if _cursor.is_holding():
		_cursor.drop_on_slot(loadout, slot)
	else:
		_cursor.take_from_slot(loadout, slot)
	_notify_equipment()


func _return_held() -> void:
	if not _cursor.is_holding():
		return
	_cursor.cancel(_equipment.get_inventory().get_grid(), _equipment.get_loadout())
	_notify_equipment()


## Tells the equipment its contents moved.
##
## The grid and the loadout are edited directly here rather than through
## [Equipment], so the recompose that turns armour into resistances and weight
## into encumbrance has to be asked for once the dust settles.
func _notify_equipment() -> void:
	if _equipment != null:
		_equipment.refresh()
	_refresh()


func _refresh() -> void:
	if not is_node_ready() or _equipment == null:
		return

	var inventory: Inventory = _equipment.get_inventory()
	_weight.text = "%.1f / %.1f kg" % [inventory.get_carried_weight(), inventory.get_capacity()]
	_weight.ink = COLOUR_WARNING if inventory.is_overloaded() else COLOUR_TEXT

	var item: ItemInstance = _cursor.get_item()
	_held.text = "" if item == null else "holding %s" % item.get_display_name()

	_grid_view.queue_redraw()
	_slots.queue_redraw()
	_update_tooltip()


func _process(_delta: float) -> void:
	if visible:
		_update_tooltip()


## Describes the item in hand if there is one, and otherwise whatever the pointer
## is over, in the pack or on the body.
##
## Clicking an item picks it up, so the item in hand coming first is what makes a
## click show what the thing is and where it goes, which is the moment a player
## wants to know.
func _update_tooltip() -> void:
	if _tooltip == null or _equipment == null:
		return
	var sets: Array[ArmourSet] = _equipment.armour_sets

	if _cursor.is_holding():
		var pointer: Vector2 = _root.get_local_mouse_position()
		_tooltip.show_item(_cursor.get_item(), Rect2(pointer, Vector2.ONE * 8.0), sets)
		return

	var grid: InventoryGrid = _equipment.get_inventory().get_grid()
	var placement: InventoryGrid.Placement = grid.placement_at(_grid_view.get_hovered_cell())
	if placement != null:
		var cells: Rect2 = Rect2(
			Vector2(placement.origin * GridView.CELL_SIZE),
			Vector2(placement.footprint() * GridView.CELL_SIZE)
		)
		_tooltip.show_item(
			placement.item, Rect2(_grid_view.position + cells.position, cells.size), sets
		)
		return

	var slot: int = _slot_at(_slots.get_local_mouse_position())
	var worn: ItemInstance = null if slot < 0 else _equipment.get_loadout().get_item(slot)
	if worn != null:
		var row: Rect2 = _slot_rects[slot]
		_tooltip.show_item(worn, Rect2(_slots.position + row.position, row.size), sets)
		return

	_tooltip.clear()


## Draws the ten slots as a labelled column, each with what is worn in it.
##
## The icon and the name both, rather than either alone. A row is one cell tall:
## enough for an icon to say what the thing is at a glance, not enough for it to
## say which of two hoods it is, and the name settles that. A slot nobody has drawn
## art for keeps its name and shows nothing.
func _draw_slots() -> void:
	if _equipment == null:
		return

	var loadout: Loadout = _equipment.get_loadout()

	for slot in ItemSlot.all():
		var row: Rect2 = _slot_rects[slot]
		var worn: ItemInstance = loadout.get_item(slot)
		_slots.draw_rect(row, COLOUR_SLOT_TAKEN if worn != null else COLOUR_SLOT, true)

		PixelText.draw(
			_slots, ItemSlot.to_name(slot), row.position + Vector2(4.0, 3.0), COLOUR_FAINT
		)
		if worn == null:
			continue

		# The icon is fitted into the row's height and kept to its own proportions,
		# so a three cell sword shown in a one cell row becomes a narrow sword
		# rather than a squashed one.
		_draw_worn_icon(
			worn,
			Rect2(
				row.position + Vector2(SLOT_ICON_X, 0.0),
				Vector2(float(ItemPainter.CELL), row.size.y)
			)
		)

		PixelText.draw(
			_slots,
			worn.get_display_name(),
			row.position + Vector2(SLOT_NAME_X, 3.0),
			ItemRarity.colour_for(worn.rarity)
		)


## An item's icon inside [param box], scaled down to fit and centred in it.
func _draw_worn_icon(worn: ItemInstance, box: Rect2) -> void:
	var id: StringName = worn.definition.id
	var icon: Vector2 = Vector2(ItemPainter.region_of(id).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return

	var scale: float = minf(box.size.x / icon.x, box.size.y / icon.y)
	var size: Vector2 = (icon * scale).floor()
	ItemArt.draw(_slots, id, Rect2(box.position + (box.size - size) * 0.5, size))


func _slot_at(local: Vector2) -> int:
	for slot in _slot_rects.size():
		if _slot_rects[slot].has_point(local):
			return slot
	return -1
