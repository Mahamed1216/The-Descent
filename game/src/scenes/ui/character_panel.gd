class_name CharacterPanel
extends Control
## Making a character, in the camp: the classes side by side, what each body takes, carries and
## channels, and the kit it is given once; then its look, on its class's body (decision 0072; see
## [LookStage]). Decision 0069.
##
## Opened when there is no living character: on a first visit, after a character fell, and when
## the door down is tried without one. Escape closes it without making anyone, and the camp is
## still the player's to pack in; the door asks again. Offline the character is the profile's to
## make; online the server makes it and puts the kit in the stash, and the camp reads it back.

## Emitted when a character has been made.
signal made(character: Character)
## Emitted when the panel is closed, a character made or not.
signal closed

## The plate, centred on the 960 by 540 screen, and its rows.
const PLATE: Rect2 = Rect2(40.0, 24.0, 880.0, 492.0)
const ROW: float = 20.0
const CARD_TOP: float = 76.0
const CARD_HEIGHT: float = 300.0

const TITLE: String = "MAKE YOUR CHARACTER"
const FOOT: String = "Left, right: choose. Enter: dress them. Esc: not now"

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 1.0)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_ROW: Color = Color(0.12, 0.11, 0.13, 1.0)
const COLOUR_WARN: Color = Color(0.86, 0.42, 0.32, 1.0)

var _roster: ClassRoster = null
var _choice: int = 0
var _problem: String = ""
var _asking: bool = false
## What the camp says with: told when a character is made.
var _say: Callable = Callable()
## The second step: the chosen class's body, dressed (decision 0072).
var _look_stage: LookStage = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_roster = ClassRoster.shipped()
	_look_stage = LookStage.new()
	_look_stage.name = "LookStage"
	add_child(_look_stage)
	_look_stage.chosen.connect(func(_look: CharacterLook) -> void: make())
	_look_stage.backed.connect(_back_to_classes)


## A panel made over [param camp], saying what happens by [param say]: the camp's message line.
static func attach(camp: Node, say: Callable = Callable()) -> CharacterPanel:
	var panel: CharacterPanel = CharacterPanel.new()
	panel.name = "CharacterPanel"
	panel._say = say
	camp.add_child(panel)
	return panel


## Opens when there is no living character: on arriving without one, after one fell, and when
## the door down is tried. Whether it opened.
func ask() -> bool:
	if Profile.data.has_character():
		return false
	open()
	return true


## Whether the panel is open.
func is_open() -> bool:
	return visible


## Making a character takes every key while it is open: as the camp's last child it hears them
## before the camp does.
func _unhandled_input(event: InputEvent) -> void:
	if visible and (event is InputEventKey or event is InputEventJoypadButton):
		handle(event)
		get_viewport().set_input_as_handled()


## Opens on the first class a character can be made of.
func open() -> void:
	_problem = ""
	_look_stage.close()
	_choice = 0
	for index in classes().size():
		if classes()[index].playable:
			_choice = index
			break
	visible = true
	queue_redraw()


func close() -> void:
	_look_stage.close()
	visible = false
	closed.emit()


## The look stage, for tests and the camp.
func get_look_stage() -> LookStage:
	return _look_stage


## The classes offered, in order.
func classes() -> Array[ClassDefinition]:
	return [] if _roster == null else _roster.classes


## The class chosen.
func chosen() -> ClassDefinition:
	var offered: Array[ClassDefinition] = classes()
	return offered[_choice] if _choice >= 0 and _choice < offered.size() else null


## What went wrong with the last attempt, or nothing.
func get_problem() -> String:
	return _problem


## Moves the choice by [param step], over the classes that can be played.
func step(by: int) -> void:
	var offered: Array[ClassDefinition] = classes()
	if offered.is_empty():
		return
	for _attempt in offered.size():
		_choice = wrapi(_choice + by, 0, offered.size())
		if offered[_choice].playable:
			break
	queue_redraw()


## Takes a key or button from the camp while the panel is open: the look stage's while it is.
func handle(event: InputEvent) -> void:
	if event.is_echo() or _asking:
		return
	if _look_stage.is_open():
		_look_stage.handle(event)
		return
	if is_action(event, [&"ui_cancel", &"pause"]):
		close()
	elif is_action(event, [&"ui_left", &"move_left"]):
		step(-1)
	elif is_action(event, [&"ui_right", &"move_right"]):
		step(1)
	elif is_action(event, [&"ui_accept", &"interact"]):
		dress()


## Goes on from the chosen class to its look.
func dress() -> void:
	var definition: ClassDefinition = chosen()
	if _asking or definition == null:
		return
	if not definition.playable:
		_problem = "The %s is not yet ready to go down." % definition.display_name
		queue_redraw()
		return
	_problem = ""
	_look_stage.open(definition)
	queue_redraw()


## Makes a character of the chosen class, in the look chosen for it: its body's own when the look
## stage was never opened.
func make() -> void:
	var definition: ClassDefinition = chosen()
	if _asking or definition == null:
		return
	if not definition.playable:
		_problem = "The %s is not yet ready to go down." % definition.display_name
		queue_redraw()
		return
	var look: CharacterLook = _look_stage.get_look()
	var refusal: String = ""
	if Online.is_online():
		_asking = true
		queue_redraw()
		refusal = await Online.make_character(definition.id, Profile.data, look)
		_asking = false
	else:
		refusal = _say_offline(
			Profile.data.make_character(definition, int(Time.get_unix_time_from_system()), look)
		)
		if refusal.is_empty():
			Profile.save_profile()
	if not refusal.is_empty():
		_problem = _say_refusal(refusal)
		queue_redraw()
		return
	if _say.is_valid():
		_say.call(
			(
				"Your %s is ready. Their kit is in the stash: pack it and go down."
				% definition.display_name
			)
		)
	made.emit(Profile.data.character)
	close()


## Whether [param event] presses any of [param actions] the game has.
static func is_action(event: InputEvent, actions: Array[StringName]) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false


## Where class [param index]'s card is drawn.
func card_rect(index: int) -> Rect2:
	var count: int = maxi(1, classes().size())
	var gap: float = 16.0
	var width: float = (PLATE.size.x - 48.0 - gap * float(count - 1)) / float(count)
	return Rect2(
		PLATE.position.x + 24.0 + float(index) * (width + gap),
		PLATE.position.y + CARD_TOP,
		width,
		CARD_HEIGHT
	)


static func _say_offline(refusal: int) -> String:
	match refusal:
		PlayerProfile.MakeRefusal.NONE:
			return ""
		PlayerProfile.MakeRefusal.ALREADY_LIVING:
			return "already_living"
		PlayerProfile.MakeRefusal.NOT_PLAYABLE:
			return "not_playable"
		PlayerProfile.MakeRefusal.NO_ROOM:
			return "no_room"
	return "unknown_class"


static func _say_refusal(refusal: String) -> String:
	match refusal:
		"already_living":
			return "You already have a character."
		"no_room":
			return "Make room in the stash for the kit first."
		"not_playable":
			return "That class is not yet ready to go down."
		"unreachable", "offline":
			return "The vault does not answer. Try again in a moment."
	return "That did not work (%s)." % refusal


## What the camp says of the last character who fell, or nothing.
func _fallen_line() -> String:
	if Profile.data.fallen.is_empty():
		return "Choose what kind of delver goes down. The kit is given once."
	var last: Dictionary = Profile.data.fallen.back()
	var fallen: ClassDefinition = _roster.find(StringName(str(last.get("class_id", ""))))
	var name: String = "character" if fallen == null else fallen.display_name
	return "Your %s fell, and their kit crumbled with them. Make another." % name


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if _look_stage.is_open():
		return
	for index in classes().size():
		if card_rect(index).has_point(click.position) and classes()[index].playable:
			if _choice == index:
				dress()
			else:
				_choice = index
				queue_redraw()
			return


func _draw() -> void:
	if not visible:
		return
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	if _look_stage.is_open():
		# The look stage draws itself over the plate; only making the character is said here.
		if _asking or not _problem.is_empty():
			PixelText.draw(
				self,
				"Asking the vault..." if _asking else _problem,
				Vector2(LookStage.ROWS_LEFT, PLATE.end.y - 58.0),
				COLOUR_FAINT if _asking else COLOUR_WARN
			)
		return
	var centre: float = PLATE.get_center().x
	PixelText.draw(
		self,
		TITLE,
		Vector2(centre - float(PixelText.width_of(TITLE)) * 0.5, PLATE.position.y + 20.0),
		COLOUR_CHOSEN
	)
	var line: String = _fallen_line()
	PixelText.draw(
		self,
		line,
		Vector2(centre - float(PixelText.width_of(line)) * 0.5, PLATE.position.y + 52.0),
		COLOUR_TEXT
	)
	for index in classes().size():
		_draw_card(index)
	# What the chosen class is, said once under the cards rather than squeezed into each.
	var about: ClassDefinition = chosen()
	if about != null:
		var y: float = PLATE.position.y + CARD_TOP + CARD_HEIGHT + 14.0
		for wrapped in PixelText.wrap(about.description, int(PLATE.size.x) - 48):
			PixelText.draw(
				self,
				wrapped,
				Vector2(centre - float(PixelText.width_of(wrapped)) * 0.5, y),
				COLOUR_TEXT
			)
			y += ROW
	if _asking or not _problem.is_empty():
		var said: String = "Asking the vault..." if _asking else _problem
		PixelText.draw(
			self,
			said,
			Vector2(centre - float(PixelText.width_of(said)) * 0.5, PLATE.end.y - 58.0),
			COLOUR_FAINT if _asking else COLOUR_WARN
		)
	PixelText.draw(self, FOOT, Vector2(PLATE.position.x + 24.0, PLATE.end.y - 30.0), COLOUR_FAINT)


func _draw_card(index: int) -> void:
	var definition: ClassDefinition = classes()[index]
	var box: Rect2 = card_rect(index)
	var picked: bool = index == _choice and definition.playable
	draw_rect(box, COLOUR_ROW if picked else Color(0, 0, 0, 0), true)
	draw_rect(box, COLOUR_CHOSEN if picked else COLOUR_FAINT, false, 1.0)
	var ink: Color = COLOUR_TEXT if definition.playable else COLOUR_FAINT
	var left: float = box.position.x + 10.0
	var y: float = box.position.y + 10.0
	PixelText.draw(
		self, definition.display_name.to_upper(), Vector2(left, y), COLOUR_CHOSEN if picked else ink
	)
	y += ROW * 1.25
	for stat in _stats_of(definition):
		PixelText.draw(self, stat, Vector2(left, y), ink)
		y += ROW
	y += ROW * 0.25
	if not definition.playable:
		PixelText.draw(self, "COMING SOON", Vector2(left, y), COLOUR_WARN)
		return
	PixelText.draw(self, "KIT", Vector2(left, y), COLOUR_FAINT)
	y += ROW
	# A long name wraps under itself, past the dash, rather than running out of the card.
	var dash: float = float(PixelText.width_of("- "))
	# A piece given twice is listed once, counted: "Mana Draught x2".
	var names: PackedStringArray = PackedStringArray()
	var given: Dictionary = {}
	for item in definition.kit:
		if item != null:
			if not given.has(item.display_name):
				names.append(item.display_name)
			given[item.display_name] = int(given.get(item.display_name, 0)) + 1
	for at in names.size():
		if int(given[names[at]]) > 1:
			names[at] = "%s x%d" % [names[at], int(given[names[at]])]
	# The kit's arrows, counted: "30 Arrows". Decision 0070.
	if definition.ammo != null and definition.ammo_count > 0:
		names.append("%d %s" % [definition.ammo_count, definition.ammo.display_name])
	for named in names:
		PixelText.draw(self, "-", Vector2(left, y), ink)
		for wrapped in PixelText.wrap(named, int(box.size.x - 20.0 - dash)):
			PixelText.draw(self, wrapped, Vector2(left + dash, y), ink)
			y += ROW


static func _stats_of(definition: ClassDefinition) -> PackedStringArray:
	return PackedStringArray(
		[
			"Health %d" % roundi(definition.health),
			"Stamina %d" % roundi(definition.stamina),
			"Mana %d" % roundi(definition.mana),
			"Pace %d%%" % roundi(definition.move_multiplier * 100.0),
			"Carry %d kg" % roundi(definition.carry_capacity),
		]
	)


func _back_to_classes() -> void:
	_look_stage.close()
	queue_redraw()
