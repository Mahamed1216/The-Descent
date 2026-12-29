class_name PartyPanel
extends Control
## Who goes down with you, and the way into the dark with others (decisions 0053, 0054 and 0056).
##
## A party is three, as the bible has it and the owner chose on 7 October 2026. Online, a friend is
## invited by name: type it, and Enter sends the invitation; an invitation from somebody else shows
## here to join or decline. Whoever is in the party is shown with the skulls they carry, as their
## name is everywhere. The party goes down together: the camp's descent seats every member in the
## same instance, at the same entrance. PACK FOR THE DARK leads to the camp, where each packs what
## they carry (decision 0076). The main menu does it on [signal enter_requested], and tells the
## panel if it could not.
##
## What the party is comes from the vault, asked again every few seconds while the panel is open.
## Offline there is nobody to invite, and the panel says so. Opened over the main menu, which hands
## it the keys while it is open. Online, it opens the list of players blocked, to unblock them
## (decision 0057).

## Emitted when the panel is closed.
signal closed
## Emitted when the player asks to get ready to go down among others.
signal enter_requested

## How many go down together.
const SIZE: int = 3

## The plate, centred on the screen, and one place in the party on it.
const PLATE: Rect2 = Rect2(200.0, 96.0, 560.0, 348.0)
const SLOT: Vector2 = Vector2(250.0, 44.0)

## What the panel says about inviting, offline and online: each a line that fits the plate.
const NOTE_OFFLINE: String = "Sign in to the vault to invite friends."
const NOTE_ONLINE: String = "Type a name, Enter invites. Three at most."
## Kept for whatever reads the note as one: the line shown offline.
const NOTE: String = NOTE_OFFLINE

## The way in, offered while the game is online: by the camp, where the gear is.
const ENTER: String = "PACK FOR THE DARK"

## What the camp says to a player sent there by the party.
const CAMP_NOTE: String = "Pack your gear, then go down. Your party goes in together."

## How often the party is asked of the vault while the panel is open, in seconds.
const REFRESH_EVERY: float = 3.0

## What each refusal means to the player.
const REFUSALS: Dictionary = {
	"no_such_player": "Nobody has that name.",
	"yourself": "That is you.",
	"already_together": "You are in a party together already.",
	"party_full": "The party is full.",
	"already_invited": "They have been asked already.",
	"no_such_invite": "That invitation has lapsed.",
	"not_in_a_party": "You are not in a party.",
	"cannot_invite": "They cannot be asked.",
	"unreachable": "The vault does not answer.",
}

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.88)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_SLOT: Color = Color(0.1, 0.09, 0.11, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)

## Whether the party has just sent the player to the camp, which says why once.
static var sent_to_camp: bool = false

## What the panel says under the way in: that it is being found, or why it is closed.
var words: String = ""
## The name being typed to invite.
var typed: String = ""
## The party as the vault last said, {"members": [...]} or empty; and the invitations waiting.
var party: Dictionary = {}
var invitations: Array = []

var _asking: bool = false
var _since_refresh: float = 0.0
var _refreshing: bool = false
## Whom the player has blocked, over the panel while it is open.
var _blocked: BlockedPanel = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_blocked = BlockedPanel.new()
	_blocked.name = "Blocked"
	add_child(_blocked)


## Opens the panel.
func open() -> void:
	words = ""
	typed = ""
	_asking = false
	visible = true
	_since_refresh = REFRESH_EVERY
	queue_redraw()


## Closes the panel.
func close() -> void:
	_blocked.visible = false
	visible = false
	closed.emit()


## Whether a friend can be invited now: online.
func can_invite() -> bool:
	return Online.is_online()


## Whether the way into the dark with others is offered now: online, and not already asked.
func can_enter() -> bool:
	return Online.is_online() and not _asking


## Who is in each place: the player first, then the rest of the party as the vault says, each
## with the skulls they carry beside the name.
func members() -> Array[String]:
	var named: Array[String] = []
	for member: Variant in party.get("members", []):
		var row: Dictionary = member if member is Dictionary else {}
		named.append(str(row.get("username", "")).left(16))
	if named.is_empty():
		named.append("You")
	while named.size() < SIZE:
		named.append("")
	return named


## The skulls of each place, as [method members] names them.
func member_skulls() -> Array[Vector2i]:
	var marks: Array[Vector2i] = []
	for member: Variant in party.get("members", []):
		var row: Dictionary = member if member is Dictionary else {}
		var skulls: Dictionary = row.get("skulls", {}) as Dictionary
		marks.append(Vector2i(int(skulls.get("red", 0)), int(skulls.get("purple", 0))))
	while marks.size() < SIZE:
		marks.append(Vector2i.ZERO)
	return marks


## Says [param text] under the way in, which is offered again.
func say(text: String) -> void:
	words = text
	_asking = false
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or not Online.is_online():
		return
	_since_refresh += delta
	if _since_refresh >= REFRESH_EVERY and not _refreshing:
		_since_refresh = 0.0
		refresh()


## Asks the vault what the party is now, and what invitations wait.
func refresh() -> void:
	_refreshing = true
	var state: Dictionary = await Online.party_state()
	_refreshing = false
	if state.is_empty():
		return
	party = state.get("party", {}) if state.get("party") is Dictionary else {}
	invitations = state.get("invitations", []) if state.get("invitations") is Array else []
	queue_redraw()


## Takes a key or button from the menu while the panel is open: online, typing a name and Enter to
## invite it; otherwise back closes the panel, and choosing enters the dark with others.
func handle(event: InputEvent) -> void:
	if _blocked.visible:
		_blocked.handle(event)
		return
	if event.is_echo():
		return
	if can_invite() and _typed(event):
		return
	if _pressed(event, [&"ui_cancel", &"pause"]):
		close()
	elif _pressed(event, [&"ui_accept", &"interact"]):
		if Online.is_online():
			_enter()
		else:
			close()


## Typing into the name: letters, digits and underscores, Backspace to take one off, Enter to
## send. Whether the key was typing.
func _typed(event: InputEvent) -> bool:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return false
	if not typed.is_empty() and _edits(key):
		return true
	var letter: String = char(key.unicode) if key.unicode >= 32 else ""
	if letter.length() != 1 or typed.length() >= UsernameChoice.MOST:
		return false
	var allowed: bool = UsernameChoice.LETTERS.contains(letter)
	if not typed.is_empty():
		allowed = allowed or UsernameChoice.DIGITS.contains(letter) or letter == "_"
	if allowed:
		typed += letter
		queue_redraw()
	return allowed


## The keys that edit a name begun: Backspace takes a letter off, Enter sends it, Escape clears
## it. Whether [param key] was one of them.
func _edits(key: InputEventKey) -> bool:
	match key.keycode:
		KEY_BACKSPACE:
			typed = typed.left(typed.length() - 1)
		KEY_ENTER, KEY_KP_ENTER:
			_invite()
		KEY_ESCAPE:
			typed = ""
		_:
			return false
	queue_redraw()
	return true


func _invite() -> void:
	var name: String = typed
	typed = ""
	words = "Asking %s..." % name
	queue_redraw()
	var refusal: String = await Online.invite_to_party(name)
	words = (
		REFUSALS.get(refusal, "The vault refused.")
		if not refusal.is_empty()
		else ("%s is asked to join." % name)
	)
	refresh()


func _answer(accepted: bool) -> void:
	if invitations.is_empty():
		return
	var first: Dictionary = invitations[0] if invitations[0] is Dictionary else {}
	var refusal: String = await Online.answer_party_invite(str(first.get("id", "")), accepted)
	words = REFUSALS.get(refusal, "") if not refusal.is_empty() else ""
	refresh()


func _leave() -> void:
	var refusal: String = await Online.leave_party()
	words = REFUSALS.get(refusal, "") if not refusal.is_empty() else "You leave the party."
	refresh()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	var at: Vector2 = click.position
	if back_rect().has_point(at):
		close()
	elif not Online.is_online():
		return
	elif enter_rect().has_point(at):
		_enter()
	elif invite_rect().has_point(at) and not typed.is_empty():
		_invite()
	elif not invitations.is_empty() and join_rect().has_point(at):
		_answer(true)
	elif not invitations.is_empty() and decline_rect().has_point(at):
		_answer(false)
	elif _in_a_party() and leave_rect().has_point(at):
		_leave()
	elif blocked_rect().has_point(at):
		_blocked.open()


func _in_a_party() -> bool:
	return (party.get("members", []) as Array).size() > 1


func _enter() -> void:
	if not can_enter():
		return
	_asking = true
	words = "Going to the camp..."
	queue_redraw()
	enter_requested.emit()


## The note on inviting, in lines that fit inside the plate.
func note_lines() -> PackedStringArray:
	return PixelText.wrap(NOTE_ONLINE if can_invite() else NOTE_OFFLINE, int(PLATE.size.x) - 40)


## Where the note is drawn: its heading, and its lines under it.
func note_rect() -> Rect2:
	return Rect2(
		PLATE.position + Vector2(20.0, 160.0),
		Vector2(PLATE.size.x - 40.0, 26.0 + float(note_lines().size() * GlyphPainter.LINE_HEIGHT))
	)


## Where the name being typed is drawn, and the button that sends it.
func field_rect() -> Rect2:
	return Rect2(Vector2(PLATE.position.x + 20.0, note_rect().end.y + 6.0), Vector2(300.0, 18.0))


func invite_rect() -> Rect2:
	return Rect2(field_rect().position + Vector2(310.0, 0.0), Vector2(100.0, 18.0))


## Where the first invitation waiting is drawn, with its two answers.
func invitation_rect() -> Rect2:
	return Rect2(Vector2(PLATE.position.x + 20.0, field_rect().end.y + 4.0), Vector2(300.0, 18.0))


func join_rect() -> Rect2:
	return Rect2(invitation_rect().position + Vector2(310.0, 0.0), Vector2(84.0, 18.0))


func decline_rect() -> Rect2:
	return Rect2(invitation_rect().position + Vector2(400.0, 0.0), Vector2(120.0, 18.0))


## Where the way out of the party is drawn: beside the way back.
func leave_rect() -> Rect2:
	return Rect2(
		PLATE.position + Vector2(PLATE.size.x - 180.0, PLATE.size.y - 40.0), Vector2(160.0, 22.0)
	)


## Where the way to the players blocked is drawn: between the way back and the way out.
func blocked_rect() -> Rect2:
	return Rect2(PLATE.position + Vector2(150.0, PLATE.size.y - 40.0), Vector2(120.0, 22.0))


## Where the way in is drawn: under the note, the name and the invitations.
func enter_rect() -> Rect2:
	var above: float = invitation_rect().end.y if can_invite() else note_rect().end.y
	return Rect2(Vector2(PLATE.position.x + 20.0, above + 6.0), Vector2(300.0, 24.0))


## Where the way back is drawn.
func back_rect() -> Rect2:
	return Rect2(PLATE.position + Vector2(20.0, PLATE.size.y - 40.0), Vector2(80.0, 22.0))


func _draw() -> void:
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	PixelText.draw(self, "PARTY", PLATE.position + Vector2(20.0, 16.0), COLOUR_TEXT)
	_draw_members()
	var note_at: Vector2 = note_rect().position
	PixelText.draw(self, "INVITE A FRIEND", note_at, COLOUR_FAINT)
	PixelText.draw_lines(self, note_lines(), note_at + Vector2(0.0, 26.0), COLOUR_TEXT)
	if Online.is_online():
		_draw_inviting()
		var way_in: Rect2 = enter_rect()
		draw_rect(way_in, COLOUR_SLOT, true)
		draw_rect(way_in, COLOUR_CHOSEN if can_enter() else COLOUR_FRAME, false, 2.0)
		PixelText.draw(self, ENTER, way_in.position + Vector2(10.0, 5.0), COLOUR_CHOSEN)
	if not words.is_empty():
		PixelText.draw(
			self, words, Vector2(PLATE.position.x + 20.0, enter_rect().end.y + 6.0), COLOUR_FAINT
		)
	var back: Rect2 = back_rect()
	PixelText.draw(self, "> Back", back.position + Vector2(0.0, 3.0), COLOUR_CHOSEN)
	if Online.is_online():
		PixelText.draw(self, "> Blocked", blocked_rect().position + Vector2(0.0, 3.0), COLOUR_FAINT)
	if _in_a_party():
		PixelText.draw(
			self, "> Leave party", leave_rect().position + Vector2(0.0, 3.0), COLOUR_FAINT
		)


func _draw_members() -> void:
	var named: Array[String] = members()
	var marks: Array[Vector2i] = member_skulls()
	for place in named.size():
		var box: Rect2 = Rect2(
			(
				PLATE.position
				+ Vector2(
					20.0 + float(place % 2) * (SLOT.x + 20.0),
					48.0 + float(place / 2) * (SLOT.y + 10.0)
				)
			),
			SLOT
		)
		draw_rect(box, COLOUR_SLOT, true)
		var who: String = named[place]
		var used: float = SkullMark.draw(self, box.position + Vector2(12.0, 15.0), marks[place])
		PixelText.draw(
			self,
			who if who != "" else "Empty",
			box.position + Vector2(12.0 + used, 14.0),
			COLOUR_CHOSEN if place == 0 else COLOUR_FAINT
		)


func _draw_inviting() -> void:
	var field: Rect2 = field_rect()
	PixelText.draw(self, "Name: %s_" % typed, field.position + Vector2(0.0, 1.0), COLOUR_TEXT)
	if not typed.is_empty():
		PixelText.draw(self, "[Invite]", invite_rect().position + Vector2(0.0, 1.0), COLOUR_CHOSEN)
	if invitations.is_empty():
		return
	var first: Dictionary = invitations[0] if invitations[0] is Dictionary else {}
	var from: Dictionary = first.get("from", {}) as Dictionary
	var skulls: Dictionary = from.get("skulls", {}) as Dictionary
	var marks: Vector2i = Vector2i(int(skulls.get("red", 0)), int(skulls.get("purple", 0)))
	var at: Vector2 = invitation_rect().position
	var used: float = SkullMark.draw(self, at + Vector2(0.0, 2.0), marks)
	PixelText.draw(
		self,
		"%s asks you" % str(from.get("username", "")).left(12),
		at + Vector2(used, 1.0),
		COLOUR_TEXT
	)
	PixelText.draw(self, "[Join]", join_rect().position + Vector2(0.0, 1.0), COLOUR_CHOSEN)
	PixelText.draw(self, "[Decline]", decline_rect().position + Vector2(0.0, 1.0), COLOUR_FAINT)


static func _pressed(event: InputEvent, actions: Array[StringName]) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
