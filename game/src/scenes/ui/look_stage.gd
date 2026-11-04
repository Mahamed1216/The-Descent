class_name LookStage
extends Control
## Dressing a character before it is made, in the camp: its class's body turning in the light,
## the colours of its cloth, leather, metal and skin chosen from the fixed lists, and looks kept
## by name to wear again. The second step of making a character; see [CharacterPanel]. Decision
## 0072.
##
## The owner chose a body for each class with colours over it, and looks saved by name (decision
## 0069). A look is four choices, nought for the body's own, so leaving every row alone makes the
## character as its body was painted. Offline the profile keeps the saved looks; online the server
## does, up to five, and the camp reads them from it.

## Emitted when the player makes the character in [param look].
signal chosen(look: CharacterLook)
## Emitted when the player goes back to the classes.
signal backed

## The rows, top to bottom: a part's colour each, then the looks kept, keeping and forgetting one,
## and making the character.
enum Row { CLOTH, LEATHER, METAL, SKIN, SAVED, SAVE, FORGET, MAKE }

## The plate, as [CharacterPanel] draws it, and where the body and the rows are drawn on it.
const PLATE: Rect2 = Rect2(40.0, 24.0, 880.0, 492.0)
const PREVIEW: Rect2 = Rect2(64.0, 64.0, 300.0, 400.0)
const ROWS_LEFT: float = 410.0
const ROWS_TOP: float = 96.0
const ROW_GAP: float = 34.0
const VALUE_LEFT: float = 590.0
const VALUE_RIGHT: float = 880.0

const FOOT: String = "Up, down: choose. Left, right: change. Enter: make. Esc: back"
const LABELS: PackedStringArray = [
	"CLOTH", "LEATHER", "METAL", "SKIN", "SAVED LOOK", "SAVE THIS LOOK", "FORGET IT", "MAKE"
]

## How fast the body turns on its stand, in radians a second.
const TURN_SPEED: float = 0.6

const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_ROW: Color = Color(0.12, 0.11, 0.13, 1.0)
const COLOUR_WARN: Color = Color(0.86, 0.42, 0.32, 1.0)
const COLOUR_STAND: Color = Color(0.05, 0.048, 0.045, 1.0)


## The character the preview draws, in the look being chosen and holding its kit's weapon and
## shield, turning slowly so its back is seen too.
class StandIn:
	extends Node2D

	var look: CharacterLook = CharacterLook.new()
	var velocity: Vector2 = Vector2.ZERO
	var weapon: ItemDefinition = null
	var shield: ItemDefinition = null
	var facing: Vector2 = Vector2.DOWN

	func get_facing_vector() -> Vector2:
		return facing


var _definition: ClassDefinition = null
var _look: CharacterLook = CharacterLook.new()
var _row: int = Row.CLOTH
## The saved look last worn, by its place in the book, or below nought for none.
var _saved_index: int = -1
var _said: String = ""
var _said_is_warning: bool = false
var _asking: bool = false
var _turn: float = 0.0
var _name_entry: LineEdit = null
var _viewport: SubViewport = null
var _view: CharacterView = null
var _stand_in: StandIn = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_preview()
	_name_entry = LineEdit.new()
	_name_entry.name = "LookName"
	_name_entry.max_length = CharacterLook.LONGEST_NAME
	_name_entry.placeholder_text = "Name this look"
	_name_entry.position = Vector2(VALUE_LEFT, _row_top(Row.SAVE) - 8.0)
	_name_entry.size = Vector2(VALUE_RIGHT - VALUE_LEFT, 30.0)
	_name_entry.visible = false
	_name_entry.text_submitted.connect(func(text: String) -> void: save_as(text))
	add_child(_name_entry)


## Opens on [param definition]'s body in its own colours, with the saved looks read again.
func open(definition: ClassDefinition) -> void:
	_definition = definition
	_look = CharacterLook.new()
	_row = Row.CLOTH
	_saved_index = -1
	_said = ""
	_end_naming()
	visible = true
	_show_body()
	queue_redraw()
	if Online.is_online():
		_asking = true
		var read: bool = await LookApi.pull(Profile.data)
		_asking = false
		if not read:
			_say("The vault does not answer: your saved looks could not be read.", true)
		queue_redraw()


func close() -> void:
	_end_naming()
	visible = false


func is_open() -> bool:
	return visible


## The look as chosen so far.
func get_look() -> CharacterLook:
	return _look.duplicate_look()


## The row chosen, a [enum Row].
func get_row() -> int:
	return _row


## What the stage last said, or nothing.
func get_said() -> String:
	return _said


## The 3D view the body is drawn in, for tests.
func get_view() -> CharacterView:
	return _view


## Moves the row chosen by [param by], round the rows.
func step_row(by: int) -> void:
	_row = wrapi(_row + by, 0, Row.size())
	queue_redraw()


## Changes the chosen row's value by [param by]: a part's colour, or the saved look worn.
func change(by: int) -> void:
	if _row <= Row.SKIN:
		var part: StringName = CharacterLook.PARTS[_row]
		_look.set_choice(part, _look.get_choice(part) + by)
	elif _row == Row.SAVED:
		_wear_saved(by)
	queue_redraw()


## Does what the chosen row does when picked: keeps or forgets a look, or makes the character.
## A colour row makes the character too, so Enter twice makes one in its body's own colours.
func pick() -> void:
	match _row:
		Row.SAVE:
			_begin_naming()
		Row.FORGET:
			forget()
		_:
			chosen.emit(get_look())


## Takes a key or button while the stage is open.
func handle(event: InputEvent) -> void:
	if event.is_echo() or _asking:
		return
	if _name_entry.visible:
		# Typing a name: the entry takes the letters, and Escape puts it away.
		if CharacterPanel.is_action(event, [&"ui_cancel"]):
			_end_naming()
		return
	if CharacterPanel.is_action(event, [&"ui_cancel", &"pause"]):
		backed.emit()
	elif CharacterPanel.is_action(event, [&"ui_up", &"move_up"]):
		step_row(-1)
	elif CharacterPanel.is_action(event, [&"ui_down", &"move_down"]):
		step_row(1)
	elif CharacterPanel.is_action(event, [&"ui_left", &"move_left"]):
		change(-1)
	elif CharacterPanel.is_action(event, [&"ui_right", &"move_right"]):
		change(1)
	elif CharacterPanel.is_action(event, [&"ui_accept", &"interact"]):
		pick()


## Keeps the look as [param name]: on the server online, in the profile offline. A name already
## kept is worn by this look from now on.
func save_as(name: String) -> void:
	_end_naming()
	var named: String = LookBook.clean(name)
	if named.is_empty():
		_say("A look needs a name.", true)
		return
	var refusal: String = ""
	if Online.is_online():
		_asking = true
		queue_redraw()
		refusal = await LookApi.save(named, _look, Profile.data)
		_asking = false
	elif Profile.data.looks.save(named, _look):
		Profile.save_profile()
	else:
		refusal = "too_many_looks"
	if refusal.is_empty():
		_saved_index = _place_of(named)
		_say("Kept as %s." % named)
	else:
		_say(_refusal_line(refusal), true)


## Forgets the saved look last worn.
func forget() -> void:
	var name: String = _saved_name()
	if name.is_empty():
		_say("Choose a saved look to forget first.", true)
		return
	var refusal: String = ""
	if Online.is_online():
		_asking = true
		queue_redraw()
		refusal = await LookApi.forget(name, Profile.data)
		_asking = false
	elif Profile.data.looks.forget(name):
		Profile.save_profile()
	if not refusal.is_empty():
		_say(_refusal_line(refusal), true)
		return
	_saved_index = -1
	_say("%s is forgotten." % name)


func _process(delta: float) -> void:
	if not visible or _view == null or _stand_in == null:
		return
	_turn = wrapf(_turn + delta * TURN_SPEED, -PI, PI)
	_stand_in.facing = Vector2(sin(_turn), cos(_turn))
	_stand_in.look = _look
	_view.update(delta, _stand_in, &"idle", Vector3.ZERO, Color.WHITE, false)


## The preview: a stand of its own world, lit as the capture tools light a body, with a camera
## on it from the front.
func _build_preview() -> void:
	var frame: SubViewportContainer = SubViewportContainer.new()
	frame.name = "Preview"
	frame.position = PREVIEW.position
	frame.size = PREVIEW.size
	frame.stretch = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.size = Vector2i(PREVIEW.size)
	frame.add_child(_viewport)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.16, 0.15, 0.14)
	_viewport.add_child(environment)
	var torch: OmniLight3D = OmniLight3D.new()
	torch.light_color = Color(1.0, 0.82, 0.62)
	torch.light_energy = 5.0
	torch.omni_range = 9.0
	torch.position = Vector3(1.4, 2.4, 2.6)
	_viewport.add_child(torch)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.light_energy = 0.4
	fill.rotation_degrees = Vector3(-35.0, -40.0, 0.0)
	_viewport.add_child(fill)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 30.0
	_viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.1, 4.4), Vector3(0.0, 0.92, 0.0))
	camera.current = true
	_stand_in = StandIn.new()
	_stand_in.name = "StandIn"
	add_child(_stand_in)


## Draws the class's body, holding its kit's weapon and shield.
func _show_body() -> void:
	if _view != null:
		_view.queue_free()
		_view = null
	if _definition == null:
		return
	_stand_in.weapon = null
	_stand_in.shield = null
	for item in _definition.kit:
		if item is WeaponItem and _stand_in.weapon == null:
			_stand_in.weapon = item
		elif item is ShieldItem and _stand_in.shield == null:
			_stand_in.shield = item
	_view = CharacterView.new()
	_viewport.add_child(_view)
	if not _view.show_as(CharacterModels.body_of(_definition.id)):
		_view.queue_free()
		_view = null
		return
	_turn = 0.0
	_stand_in.facing = Vector2.DOWN
	_view.update(0.0, _stand_in, &"idle", Vector3.ZERO, Color.WHITE, false)


## Wears the saved look [param by] places on from the one last worn.
func _wear_saved(by: int) -> void:
	var book: LookBook = Profile.data.looks
	if book.size() == 0:
		_say("No looks are kept yet: choose colours, then save this look.", false)
		return
	if _saved_index < 0:
		_saved_index = 0 if by > 0 else book.size() - 1
	else:
		_saved_index = posmod(_saved_index + by, book.size())
	var found: CharacterLook = book.find(book.name_at(_saved_index))
	if found != null:
		_look = found
	_say("")


func _begin_naming() -> void:
	var named: String = _saved_name()
	_name_entry.text = (
		named if not named.is_empty() else "Look %d" % (Profile.data.looks.size() + 1)
	)
	_name_entry.visible = true
	_name_entry.grab_focus.call_deferred()
	_name_entry.select_all.call_deferred()
	queue_redraw()


func _end_naming() -> void:
	if _name_entry == null:
		return
	_name_entry.visible = false
	_name_entry.release_focus()
	queue_redraw()


## The name of the saved look last worn, or empty.
func _saved_name() -> String:
	var book: LookBook = Profile.data.looks
	if _saved_index < 0 or _saved_index >= book.size():
		return ""
	return book.name_at(_saved_index)


func _place_of(name: String) -> int:
	var book: LookBook = Profile.data.looks
	for index in book.size():
		if book.name_at(index) == name:
			return index
	return -1


func _say(line: String, warning: bool = false) -> void:
	_said = line
	_said_is_warning = warning
	queue_redraw()


static func _refusal_line(refusal: String) -> String:
	match refusal:
		"too_many_looks":
			return (
				"%d looks are kept already: forget one, or save over one by its name."
				% CharacterLook.MOST_SAVED
			)
		"bad_name":
			return "A look's name is letters, numbers, spaces, hyphens and apostrophes."
		"bad_look":
			return "That look holds a colour the vault does not offer."
		"unreachable", "offline":
			return "The vault does not answer. Try again in a moment."
	return "That did not work (%s)." % refusal


func _row_top(row: int) -> float:
	return (
		ROWS_TOP
		+ float(row) * ROW_GAP
		+ (12.0 if row >= Row.SAVED else 0.0)
		+ (12.0 if row >= Row.MAKE else 0.0)
	)


func _row_rect(row: int) -> Rect2:
	return Rect2(ROWS_LEFT - 10.0, _row_top(row) - 8.0, VALUE_RIGHT - ROWS_LEFT + 20.0, 30.0)


## What row [param row] shows beside its label.
func _value_of(row: int) -> String:
	if row <= Row.SKIN:
		var part: StringName = CharacterLook.PARTS[row]
		return CharacterLook.name_of(part, _look.get_choice(part))
	match row:
		Row.SAVED:
			var kept: int = Profile.data.looks.size()
			if kept == 0:
				return "None kept"
			var named: String = _saved_name()
			return "%d kept" % kept if named.is_empty() else named
		Row.FORGET:
			return _saved_name()
	return ""


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if _asking or _name_entry.visible:
		return
	for row in Row.size():
		if not _row_rect(row).has_point(click.position):
			continue
		var again: bool = _row == row
		_row = row
		if row <= Row.SAVED and click.position.x >= VALUE_LEFT:
			change(-1 if click.position.x < (VALUE_LEFT + VALUE_RIGHT) * 0.5 else 1)
		elif row > Row.SAVED and again:
			pick()
		queue_redraw()
		return


func _draw() -> void:
	if not visible:
		return
	var title: String = (
		("DRESS YOUR %s" % ("CHARACTER" if _definition == null else _definition.display_name))
		. to_upper()
	)
	PixelText.draw(
		self,
		title,
		Vector2(
			PLATE.get_center().x - float(PixelText.width_of(title)) * 0.5, PLATE.position.y + 20.0
		),
		COLOUR_CHOSEN
	)
	draw_rect(PREVIEW, COLOUR_STAND, true)
	draw_rect(PREVIEW, COLOUR_FAINT, false, 1.0)
	for row in Row.size():
		_draw_row(row)
	if _asking or not _said.is_empty():
		var said: String = "Asking the vault..." if _asking else _said
		var y: float = _row_top(Row.MAKE) + 44.0
		for wrapped in PixelText.wrap(said, int(VALUE_RIGHT - ROWS_LEFT)):
			PixelText.draw(
				self,
				wrapped,
				Vector2(ROWS_LEFT, y),
				COLOUR_WARN if _said_is_warning and not _asking else COLOUR_FAINT
			)
			y += 20.0
	PixelText.draw(self, FOOT, Vector2(PLATE.position.x + 24.0, PLATE.end.y - 30.0), COLOUR_FAINT)


func _draw_row(row: int) -> void:
	var picked: bool = row == _row
	var box: Rect2 = _row_rect(row)
	if picked:
		draw_rect(box, COLOUR_ROW, true)
		draw_rect(box, COLOUR_CHOSEN, false, 1.0)
	var y: float = _row_top(row)
	var label: String = LABELS[row]
	if row == Row.MAKE and _definition != null:
		label = "MAKE YOUR %s" % _definition.display_name.to_upper()
	PixelText.draw(self, label, Vector2(ROWS_LEFT, y), COLOUR_CHOSEN if picked else COLOUR_TEXT)
	if row == Row.SAVE and _name_entry.visible:
		return
	var value: String = _value_of(row)
	if value.is_empty():
		return
	var ink: Color = COLOUR_TEXT if picked else COLOUR_FAINT
	var middle: float = (VALUE_LEFT + VALUE_RIGHT) * 0.5
	PixelText.draw(self, value, Vector2(middle - float(PixelText.width_of(value)) * 0.5, y), ink)
	if row <= Row.SAVED:
		PixelText.draw(self, "<", Vector2(VALUE_LEFT, y), ink)
		PixelText.draw(self, ">", Vector2(VALUE_RIGHT - float(PixelText.width_of(">")), y), ink)
	if row <= Row.SKIN:
		_draw_swatch(row, y)


## A square of the part's chosen colour beside its label, or none for the body's own.
func _draw_swatch(row: int, y: float) -> void:
	var colour: Color = _look.colours()[row]
	if colour.a <= 0.0:
		return
	var square: Rect2 = Rect2(VALUE_LEFT - 30.0, y + 1.0, 14.0, 14.0)
	draw_rect(square, colour, true)
	draw_rect(square, COLOUR_FAINT, false, 1.0)
