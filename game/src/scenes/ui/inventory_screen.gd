class_name InventoryScreen
extends CanvasLayer
## The pack, laid out like Diablo's: the body and what is worn on it, the bag, the belt,
## and what all the gear adds up to. There are no attributes on it, because in this game
## a delver is what they wear; see [GearSheet].
##
## Opens on the inventory action and reports it on [signal toggled], which is how whoever
## owns the screen takes control away while it is up. The dungeon does not stop for it:
## the floor is shared, and sorting a pack with something in the room is a risk the player
## takes, not a pause the game grants.
##
## A draught or a rope is used from here. E on one uses it, and the right button asks
## first. The right button also puts on anything wearable in the bag and takes off what is
## worn, and a number key on a draught or a rope puts that kind on the belt slot it names.
##
## Every rule lives elsewhere. [InventoryGrid] decides what fits, [InventoryCursor] what a
## click may do, [Loadout] what a slot takes and [Supplies] what using something does, and
## what the belt holds is a preference kept in the settings. This file draws, labels and
## forwards.
##
## Written in the painted font rather than in labels, so the interface is the same
## material as the floor behind it.

## Emitted when the screen opens or closes, so audio and the HUD can react.
signal toggled(open: bool)

## Emitted when something is let go of out of the pack, onto the floor at the delver's feet.
signal item_dropped(item: ItemInstance)
## Emitted to use [param item] where no [Supplies] are bound to use it here: online, where the
## instance server uses it (decision 0055).
signal use_requested(item: ItemInstance)

## How long something the pack has to say stays on screen, in seconds.
const MESSAGE_SECONDS: float = 4.0

## The plate a question is asked on, and the answer that says yes.
const QUESTION: Rect2 = Rect2(250.0, 210.0, 460.0, 96.0)
const YES_BOX: Rect2 = Rect2(20.0, 58.0, 120.0, 22.0)

const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.48, 0.46, 0.44, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.52, 0.3, 1.0)
const COLOUR_HEADING: Color = Color(0.9, 0.76, 0.52, 1.0)
const COLOUR_PLATE: Color = Color(0.04, 0.035, 0.05, 0.96)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)

var _equipment: Equipment = null
var _supplies: Supplies = null
var _cursor: InventoryCursor = InventoryCursor.new()

## The draught or rope waiting for the player to say whether to use it, or nothing.
var _asking: ItemInstance = null
var _message: String = ""
var _message_left: float = 0.0

## One of each kind the belt shows, made once, for describing a slot.
var _samples: Dictionary = {}

@onready var _root: Control = %Root
@onready var _grid_view: GridView = %GridView
@onready var _doll: PaperDoll = %Doll
@onready var _slot_name: PixelLabel = %SlotName
@onready var _belt: BeltView = %Belt
@onready var _stats: Control = %Stats
@onready var _weight: PixelLabel = %Weight
@onready var _gold: PixelLabel = %Gold
@onready var _held: PixelLabel = %Held
@onready var _hint: PixelLabel = %Hint
@onready var _message_label: PixelLabel = %Message
@onready var _question: Control = %Question
@onready var _tooltip: ItemTooltip = %Tooltip


func _ready() -> void:
	visible = false
	_cursor.changed.connect(_refresh)
	_grid_view.cell_pressed.connect(_on_cell_pressed)
	_grid_view.hovered_cell_changed.connect(func(_cell: Vector2i) -> void: _refresh())
	_doll.slot_pressed.connect(_on_slot_pressed)
	_doll.hovered_slot_changed.connect(func(_slot: int) -> void: _refresh())
	_belt.slot_pressed.connect(_on_belt_pressed)
	_belt.hovered_slot_changed.connect(func(_index: int) -> void: _refresh())
	_stats.draw.connect(_draw_stats)
	_question.draw.connect(_draw_question)
	_question.gui_input.connect(_on_question_input)
	Settings.changed.connect(_refresh)


## Binds the equipment this screen edits, and the supplies that use what is in it.
## Without equipment it stays shut.
func bind(equipment: Equipment, supplies: Supplies = null) -> void:
	_equipment = equipment
	_supplies = supplies
	if equipment == null:
		return
	_grid_view.setup(equipment.get_inventory().get_grid(), _cursor)
	_doll.setup(equipment.get_loadout(), _cursor)
	equipment.recomputed.connect(func(_summary: EquipmentSummary) -> void: _refresh())
	_refresh()


func is_open() -> bool:
	return visible


## Opens or shuts the screen.
##
## Shutting always puts a held item back first, so closing the bag can never be the way
## an item disappears, and forgets any question it was asking.
func set_open(open: bool) -> void:
	if open == visible or (open and _equipment == null):
		return
	if not open and _cursor.is_holding():
		_return_held()
	if not open:
		_stop_asking()
	visible = open
	_refresh()
	toggled.emit(open)


func toggle() -> void:
	set_open(not visible)


## Shows [param text] for a few seconds along the foot of the pack. The hud's message line
## is hidden behind the pack, and what using something from it says belongs here.
func show_message(text: String) -> void:
	_message = text
	_message_left = MESSAGE_SECONDS
	if is_node_ready():
		_message_label.text = text


## Whether the pack is asking whether to use something.
func is_asking() -> bool:
	return _asking != null


## What the pack is asking whether to use, or nothing.
func get_asked() -> ItemInstance:
	return _asking


## Answers the question: uses the thing asked about when [param yes].
func answer(yes: bool) -> void:
	var item: ItemInstance = _asking
	_stop_asking()
	if yes and item != null:
		_use(item)


## Acts on whatever the pointer is over: uses a draught or a rope, asking first when
## [param ask]; puts on anything wearable in the bag; takes off whatever is worn.
func act_on_hovered(ask: bool) -> void:
	if _equipment == null or _cursor.is_holding():
		return
	var placement: InventoryGrid.Placement = _hovered_placement()
	if placement != null and placement.item != null:
		_act_on_bag_item(placement, ask)
		return
	var slot: int = _doll.get_hovered_slot()
	if slot != PaperDoll.NO_SLOT and _equipment.get_loadout().get_item(slot) != null:
		if not _equipment.unequip_to_inventory(slot):
			show_message("There is no room in the pack for it.")
		_refresh()
		return
	# The right button on a belt slot empties it.
	var index: int = _belt.get_hovered_slot()
	if ask and index != BeltView.NO_SLOT and _belt.kind_at(index) != &"":
		Settings.set_belt_slot(index, &"")


## Lets go of the item in hand, or the one the pointer is over in the pack, onto the floor:
## it lies there like any loot, and can be picked up again. Returns it, or null for nothing.
func drop_item() -> ItemInstance:
	if _equipment == null:
		return null
	var item: ItemInstance = null
	# Bound gear never leaves its owner: dropped, it could be picked up by someone else.
	var bound: ItemInstance = _cursor.get_item() if _cursor.is_holding() else null
	if bound == null:
		var hovered: InventoryGrid.Placement = _hovered_placement()
		bound = null if hovered == null else hovered.item
	if bound != null and bound.bound:
		show_message(
			(
				"The %s is bound to you. It will not leave your hands."
				% bound.get_display_name().to_lower()
			)
		)
		return null
	if _cursor.is_holding():
		item = _cursor.take_out_of_hand()
	else:
		var placement: InventoryGrid.Placement = _hovered_placement()
		if placement == null or placement.item == null:
			show_message("Point at something in the pack to drop it.")
			return null
		var grid: InventoryGrid = _equipment.get_inventory().get_grid()
		item = grid.take(grid.index_at(placement.origin))
	if item == null:
		return null
	_notify_equipment()
	show_message("You drop the %s." % item.get_display_name().to_lower())
	item_dropped.emit(item)
	return item


## Puts the kind of draught or rope the pointer is over on belt slot [param index]. False
## when the pointer is over nothing that goes on a belt.
func assign_hovered_to_belt(index: int) -> bool:
	var placement: InventoryGrid.Placement = _hovered_placement()
	var item: ItemInstance = null if placement == null else placement.item
	if item == null or item.definition == null or not Supplies.is_usable(item.definition):
		return false
	_put_on_belt(index, item.definition)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	if _asking != null:
		_answer_from(event)
		get_viewport().set_input_as_handled()
		return

	var belt_key: int = _belt_key_of(event)
	var handled: bool = true
	if event.is_action_pressed("rotate_item"):
		_cursor.rotate_held()
	elif event.is_action_pressed("pause"):
		set_open(false)
	elif event.is_action_pressed("interact"):
		act_on_hovered(false)
	elif event.is_action_pressed("drop_item"):
		drop_item()
	elif _is_right_click(event):
		if _cursor.is_holding():
			_return_held()
		else:
			act_on_hovered(true)
	elif belt_key != -1:
		if not assign_hovered_to_belt(belt_key):
			_use_kind(Settings.data.belt[belt_key])
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_message = ""
			_message_label.text = ""
	_update_tooltip()


func _act_on_bag_item(placement: InventoryGrid.Placement, ask: bool) -> void:
	var item: ItemInstance = placement.item
	if Supplies.is_usable(item.definition):
		if ask:
			_asking = item
			_question.mouse_filter = Control.MOUSE_FILTER_STOP
			_question.queue_redraw()
		else:
			_use(item)
		return
	if Loadout.is_wearable(item):
		var grid: InventoryGrid = _equipment.get_inventory().get_grid()
		if not _equipment.equip_from_inventory(grid.index_at(placement.origin)):
			show_message("There is no room in the pack for what that would replace.")
		_refresh()


func _use(item: ItemInstance) -> void:
	if _supplies == null:
		use_requested.emit(item)
		return
	_supplies.use(item)
	_after_use()


func _use_kind(kind: StringName) -> void:
	if _supplies == null:
		var found: ItemInstance = _equipment.find_in_bag(
			func(base: ItemDefinition) -> bool: return base.id == kind
		)
		if found != null:
			use_requested.emit(found)
		return
	_supplies.use_kind(kind)
	_after_use()


## A rope is climbed with the pack shut: both hands are on it.
func _after_use() -> void:
	_equipment.refresh()
	_refresh()
	if _supplies.is_climbing():
		set_open(false)


## Shows the pack again as it now is, for whatever changed it from outside: online, the instance
## server's word on what is carried.
func refresh() -> void:
	if _equipment != null:
		_equipment.refresh()
	_refresh()


func _put_on_belt(index: int, base: ItemDefinition) -> void:
	Settings.set_belt_slot(index, base.id)
	show_message("The %s goes on belt slot %d." % [base.display_name.to_lower(), index + 1])


func _stop_asking() -> void:
	_asking = null
	if is_node_ready():
		_question.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_question.queue_redraw()


## Answers the question from a key: yes to use or accept, no to anything that means back.
func _answer_from(event: InputEvent) -> void:
	if event.is_echo():
		return
	for action: StringName in [&"interact", &"ui_accept"]:
		if event.is_action_pressed(action):
			answer(true)
			return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		answer(false)
	elif _is_right_click(event):
		answer(false)


func _on_question_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	_question.accept_event()
	var yes: Rect2 = Rect2(QUESTION.position + YES_BOX.position, YES_BOX.size)
	answer(click.button_index == MOUSE_BUTTON_LEFT and yes.has_point(click.position))


func _belt_key_of(event: InputEvent) -> int:
	for index in GameSettings.BELT_SIZE:
		if event.is_action_pressed(GameSettings.BELT_KEYS[index]):
			return index
	return -1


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


func _on_slot_pressed(slot: int) -> void:
	var loadout: Loadout = _equipment.get_loadout()
	if _cursor.is_holding():
		_cursor.drop_on_slot(loadout, slot)
	else:
		_cursor.take_from_slot(loadout, slot)
	_notify_equipment()


## A click on a belt slot with a draught or a rope in hand puts that kind on the slot, and
## puts the thing itself back where it was: the belt holds a kind, not the item.
func _on_belt_pressed(index: int) -> void:
	var held: ItemInstance = _cursor.get_item()
	if held == null or held.definition == null or not Supplies.is_usable(held.definition):
		return
	_put_on_belt(index, held.definition)
	_return_held()


func _return_held() -> void:
	if not _cursor.is_holding():
		return
	_cursor.cancel(_equipment.get_inventory().get_grid(), _equipment.get_loadout())
	_notify_equipment()


## Tells the equipment its contents moved.
##
## The grid and the loadout are edited directly here rather than through [Equipment], so
## the recompose that turns armour into resistances and weight into encumbrance has to be
## asked for once the dust settles.
func _notify_equipment() -> void:
	if _equipment != null:
		_equipment.refresh()
	_refresh()


func _hovered_placement() -> InventoryGrid.Placement:
	if _equipment == null:
		return null
	return _equipment.get_inventory().get_grid().placement_at(_grid_view.get_hovered_cell())


func _refresh() -> void:
	if not is_node_ready() or _equipment == null:
		return

	var inventory: Inventory = _equipment.get_inventory()
	_weight.text = "%.1f / %.1f kg" % [inventory.get_carried_weight(), inventory.get_capacity()]
	_weight.ink = COLOUR_WARNING if inventory.is_overloaded() else COLOUR_TEXT
	var gold: int = 0 if RunState.carried == null else RunState.carried.gold
	_gold.text = "%d gold" % gold
	# The satchel beside the purse: reagents are at risk the same way. Decision 0039.
	var reagents: int = 0 if RunState.carried == null else RunState.carried.satchel.total()
	if reagents > 0:
		_gold.text += "   %d reagents" % reagents

	var item: ItemInstance = _cursor.get_item()
	_held.text = "" if item == null else "holding %s" % item.get_display_name()
	_slot_name.text = PaperDoll.title_of(_doll.get_hovered_slot())
	_message_label.text = _message
	_hint.text = _hint_text()

	var kinds: Array[StringName] = []
	var counts: Array[int] = []
	var keys: Array[String] = []
	for index in GameSettings.BELT_SIZE:
		var kind: StringName = Settings.data.belt[index]
		kinds.append(kind)
		counts.append(_equipment.count_kind(kind) if kind != &"" else 0)
		keys.append(RunHud.key_label(GameSettings.BELT_KEYS[index]))
	_belt.show_belt(kinds, counts, keys)

	_grid_view.queue_redraw()
	_doll.queue_redraw()
	_stats.queue_redraw()
	_update_tooltip()


## The controls along the foot of the pack, naming whatever keys they are bound to now.
static func _hint_text() -> String:
	var first: String = RunHud.key_label(GameSettings.BELT_KEYS[0])
	var last: String = RunHud.key_label(GameSettings.BELT_KEYS[GameSettings.BELT_SIZE - 1])
	return (
		"LMB move  RMB use/wear  %s use  %s-%s belt  %s turn  %s drop  %s close"
		% [
			RunHud.key_label(&"interact"),
			first,
			last,
			RunHud.key_label(&"rotate_item"),
			RunHud.key_label(&"drop_item"),
			RunHud.key_label(&"inventory"),
		]
	)


## Describes the item in hand if there is one, and otherwise whatever the pointer is over:
## in the pack, on the body, or on the belt.
##
## Clicking an item picks it up, so the item in hand coming first is what makes a click
## show what the thing is and where it goes, which is the moment a player wants to know.
func _update_tooltip() -> void:
	if _tooltip == null or _equipment == null:
		return
	var sets: Array[ArmourSet] = _equipment.armour_sets

	var held: ItemInstance = _cursor.get_item()
	var placement: InventoryGrid.Placement = _hovered_placement()
	if placement != null and (held == null or ItemComparison.comparable(placement.item, held)):
		var cells: Rect2 = Rect2(
			Vector2(placement.origin * GridView.CELL_SIZE),
			Vector2(placement.footprint() * GridView.CELL_SIZE)
		)
		_tooltip.show_item(
			placement.item, Rect2(_grid_view.position + cells.position, cells.size), sets
		)
		var worn_there: ItemInstance = _worn_for(placement.item)
		if held != null:
			# Held over another for the same place: what changes if the held one is chosen.
			_tooltip.show_comparison(placement.item, held, "Taking the held instead:", held)
		elif worn_there != null:
			# Against what is worn in its place: what changes if this is put on.
			_tooltip.show_comparison(
				worn_there, placement.item, "Wearing it instead of:", worn_there
			)
		else:
			_tooltip.clear_comparison()
		return

	var slot: int = _doll.get_hovered_slot()
	var worn: ItemInstance = null if slot < 0 else _equipment.get_loadout().get_item(slot)
	if worn != null and (held == null or ItemComparison.comparable(worn, held)):
		var box: Rect2 = _doll.slot_rect(slot)
		_tooltip.show_item(worn, Rect2(_doll.position + box.position, box.size), sets)
		if held != null:
			_tooltip.show_comparison(worn, held, "Wearing the held instead:", held)
		else:
			_tooltip.clear_comparison()
		return

	if held != null:
		var pointer: Vector2 = _root.get_local_mouse_position()
		_tooltip.show_item(held, Rect2(pointer, Vector2.ONE * 8.0), sets)
		var worn_for_held: ItemInstance = _worn_for(held)
		if worn_for_held != null:
			_tooltip.show_comparison(worn_for_held, held, "Wearing it instead of:", worn_for_held)
		else:
			_tooltip.clear_comparison()
		return

	var index: int = _belt.get_hovered_slot()
	var sample: ItemInstance = _sample_of(_belt.kind_at(index))
	if sample != null:
		var belt_box: Rect2 = _belt.slot_rect(index)
		_tooltip.show_item(sample, Rect2(_belt.position + belt_box.position, belt_box.size), sets)
		return

	_tooltip.clear()


## What is worn where [param item] would go, if anything else is; for comparing against.
func _worn_for(item: ItemInstance) -> ItemInstance:
	if item == null or item.definition == null or not item.definition.is_wearable():
		return null
	var worn: ItemInstance = _equipment.get_loadout().get_item(item.definition.slot)
	return worn if worn != item else null


## One item of kind [param kind], to describe a belt slot by, or nothing.
func _sample_of(kind: StringName) -> ItemInstance:
	if kind == &"":
		return null
	if not _samples.has(kind):
		var base: ItemDefinition = Profile.get_catalogue().find_definition(kind)
		_samples[kind] = null if base == null else ItemInstance.new(base)
	return _samples[kind]


## What all of the gear adds up to, in lines wrapped to the panel and coloured as a
## tooltip colours an item's.
func _draw_stats() -> void:
	if _equipment == null:
		return
	var inventory: Inventory = _equipment.get_inventory()
	var lines: Array[ItemDescription.Line] = GearSheet.describe(
		_equipment.get_loadout(),
		_equipment.own_guard(),
		inventory.get_carried_weight(),
		inventory.get_capacity(),
		_equipment.armour_sets
	)
	var pen: Vector2 = Vector2.ZERO
	var height: float = float(GlyphPainter.LINE_HEIGHT)
	for line in lines:
		for row in PixelText.wrap(line.text, int(_stats.size.x)):
			if pen.y + height > _stats.size.y:
				return
			PixelText.draw(_stats, row, pen, _colour_of(line.tone))
			pen.y += height


static func _colour_of(tone: ItemDescription.Tone) -> Color:
	match tone:
		ItemDescription.Tone.KIND:
			return COLOUR_HEADING
		ItemDescription.Tone.GOOD:
			return ItemTooltip.COLOUR_GOOD
		ItemDescription.Tone.BAD:
			return ItemTooltip.COLOUR_BAD
	return ItemTooltip.COLOUR_STAT


## The question the right button asks before a draught is drunk or a rope climbed.
func _draw_question() -> void:
	if _asking == null or _asking.definition == null:
		return
	_question.draw_rect(QUESTION, COLOUR_PLATE, true)
	_question.draw_rect(QUESTION, COLOUR_FRAME, false, 2.0)
	var called: String = _asking.get_display_name().to_lower()
	var asked: String = (
		"Climb out on the %s?" % called
		if _asking.definition is RopeItem
		else "Drink the %s?" % called
	)
	PixelText.draw(_question, asked, QUESTION.position + Vector2(20.0, 18.0), COLOUR_TEXT)
	var yes: Rect2 = Rect2(QUESTION.position + YES_BOX.position, YES_BOX.size)
	PixelText.draw(
		_question,
		"> Yes (%s)" % RunHud.key_label(&"interact"),
		yes.position + Vector2(0.0, 3.0),
		COLOUR_CHOSEN
	)
	PixelText.draw(
		_question, "No (Esc)", yes.position + Vector2(YES_BOX.size.x + 60.0, 3.0), COLOUR_FAINT
	)
