class_name PartyHud
extends Control
## The party, online (decision 0056): each other member's name, skulls and health along the top
## left, and never where they are; and an invitation to answer. Inviting is one of the choices a
## right-click on a player offers ([PlayerMenu]).
##
## - **Health bars:** a row for each other member, as the instance server tells them: in, held
##   (their connection dropped), or down.
## - **An invitation:** who asks, with their skulls, and thirty seconds to join or decline, by a
##   click or by Y and N.

## The player answered the invitation numbered [param number].
signal answered(number: int, accepted: bool)
## The player chose to leave their party.
signal leave_chosen

## Where the bars begin, under the run's line along the top, and how each is laid.
const TOP_LEFT: Vector2 = Vector2(8.0, 40.0)
const ROW: float = 26.0
const BAR: Vector2 = Vector2(120.0, 6.0)
## The invitation, centred near the top of the screen.
const INVITATION: Rect2 = Rect2(220.0, 70.0, 520.0, 58.0)

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.86)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.86, 0.84, 0.8)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38)
const COLOUR_HEALTH: Color = Color(0.72, 0.24, 0.2)
const COLOUR_EMPTY: Color = Color(0.16, 0.12, 0.12)

## Each other member, as last told: {"name", "rs", "ps", "hp", "state"}.
var members: Array = []
## The invitation waiting for an answer, or empty.
var invitation: Dictionary = {}

var _invitation_left: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Takes the party as the server tells it.
func show_party(told: Array) -> void:
	members = told.filter(func(entry: Variant) -> bool: return entry is Dictionary)
	queue_redraw()


## Takes an invitation to answer.
func show_invitation(told: Dictionary) -> void:
	invitation = told
	_invitation_left = clampf(float(told.get("seconds", 30.0)), 1.0, 30.0)
	queue_redraw()


## Whether the party has anybody in it but the player.
func has_party() -> bool:
	return not members.is_empty()


func _process(delta: float) -> void:
	if invitation.is_empty():
		return
	_invitation_left -= delta
	if _invitation_left <= 0.0:
		invitation = {}
	queue_redraw()


## Takes a click or a key from the floor before anything else does. Whether it took it.
func take(event: InputEvent) -> bool:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and not invitation.is_empty():
		if key.keycode == KEY_Y or key.keycode == KEY_N:
			_answer(key.keycode == KEY_Y)
			return true
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return false
	return _left_click(click.position)


func _left_click(at: Vector2) -> bool:
	if not invitation.is_empty():
		if join_rect().has_point(at):
			_answer(true)
			return true
		if decline_rect().has_point(at):
			_answer(false)
			return true
	if has_party() and leave_rect().has_point(at):
		leave_chosen.emit()
		return true
	return false


func _answer(accepted: bool) -> void:
	answered.emit(int(invitation.get("number", 0)), accepted)
	invitation = {}
	queue_redraw()


## Where the invitation's two answers are drawn.
func join_rect() -> Rect2:
	return Rect2(INVITATION.position + Vector2(16.0, 32.0), Vector2(120.0, 18.0))


func decline_rect() -> Rect2:
	return Rect2(INVITATION.position + Vector2(160.0, 32.0), Vector2(140.0, 18.0))


## Where the way out of the party is drawn: under the bars.
func leave_rect() -> Rect2:
	return Rect2(TOP_LEFT + Vector2(0.0, ROW * float(members.size()) + 2.0), Vector2(110.0, 14.0))


func _draw() -> void:
	_draw_bars()
	if not invitation.is_empty():
		_draw_invitation()


func _draw_bars() -> void:
	for index in members.size():
		var member: Dictionary = members[index]
		var at: Vector2 = TOP_LEFT + Vector2(0.0, ROW * float(index))
		var skulls: Vector2i = Vector2i(int(member.get("rs", 0)), int(member.get("ps", 0)))
		var used: float = SkullMark.draw(self, at + Vector2(0.0, 1.0), skulls)
		var state: String = str(member.get("state", "in"))
		var name_ink: Color = COLOUR_TEXT if state == "in" else COLOUR_FAINT
		var end: Vector2 = PixelText.draw(
			self, str(member.get("name", "")).left(16), at + Vector2(used, 0.0), name_ink
		)
		if state != "in":
			PixelText.draw(self, "(%s)" % state, end + Vector2(6.0, 0.0), COLOUR_FAINT)
		var bar: Rect2 = Rect2(at + Vector2(0.0, 13.0), BAR)
		draw_rect(bar, COLOUR_EMPTY, true)
		var ratio: float = clampf(float(member.get("hp", 0.0)), 0.0, 1.0)
		draw_rect(Rect2(bar.position, Vector2(BAR.x * ratio, BAR.y)), COLOUR_HEALTH, true)
	if has_party():
		PixelText.draw(self, "> Leave party", leave_rect().position, COLOUR_FAINT)


func _draw_invitation() -> void:
	draw_rect(INVITATION, COLOUR_PLATE, true)
	draw_rect(INVITATION, COLOUR_FRAME, false, 2.0)
	var at: Vector2 = INVITATION.position + Vector2(16.0, 10.0)
	var skulls: Vector2i = Vector2i(int(invitation.get("rs", 0)), int(invitation.get("ps", 0)))
	var used: float = SkullMark.draw(self, at + Vector2(0.0, 1.0), skulls)
	PixelText.draw(
		self,
		(
			"%s asks you to join their party (%d)"
			% [str(invitation.get("name", "")).left(16), ceili(_invitation_left)]
		),
		at + Vector2(used, 0.0),
		COLOUR_TEXT
	)
	PixelText.draw(self, "[Y] Join", join_rect().position + Vector2(4.0, 3.0), COLOUR_CHOSEN)
	PixelText.draw(self, "[N] Decline", decline_rect().position + Vector2(4.0, 3.0), COLOUR_FAINT)
