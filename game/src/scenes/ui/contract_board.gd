class_name ContractBoard
extends Control
## The contract board at camp: today's contracts beside this week's. Decision 0037.
##
## Draws and forwards and decides nothing. The board, the progress and the rewards are the
## server's; the hub fetches them, hands them here, and does the collecting when a finished
## row is clicked.

## Emitted when a finished, unpaid contract is clicked.
signal collect_requested(entry: ContractEntry)
## Emitted when the pointer moves onto a different contract, or off them all (null).
signal hovered_changed(entry: ContractEntry)

const ROW_HEIGHT: float = 20.0
const ROWS_TOP: float = 20.0
const COLUMN_GAP: float = 20.0
## Where the progress column ends, measured back from a row's right edge.
const PROGRESS_RIGHT: float = 116.0

const COLOUR_ROW: Color = Color(0.13, 0.12, 0.15, 1.0)
const COLOUR_ROW_HOVER: Color = Color(0.2, 0.19, 0.23, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.80, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.52, 0.50, 0.48, 1.0)
const COLOUR_HARD: Color = Color(0.95, 0.68, 0.25, 1.0)
const COLOUR_READY: Color = Color(0.55, 0.85, 0.50, 1.0)
const COLOUR_COIN: Color = Color(0.80, 0.86, 0.95, 1.0)

var _columns: Array = [[], []]
var _headings: PackedStringArray = PackedStringArray(["DAILY CONTRACTS", "WEEKLY BOUNTIES"])
var _note: String = ""
var _hovered: ContractEntry = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## Shows the board the server sent: its two columns and when each turns over.
func show_board(body: Dictionary, now_unix: float) -> void:
	_note = ""
	var daily: Dictionary = body.get("daily", {}) as Dictionary
	var weekly: Dictionary = body.get("weekly", {}) as Dictionary
	_columns = [ContractEntry.list_from(daily), ContractEntry.list_from(weekly)]
	_headings = PackedStringArray(
		[
			_heading("DAILY CONTRACTS", daily, now_unix),
			_heading("WEEKLY BOUNTIES", weekly, now_unix),
		]
	)
	queue_redraw()


## Shows one line instead of a board: offline, or the vault did not answer.
func show_note(text: String) -> void:
	_note = text
	_columns = [[], []]
	_set_hovered(null)
	queue_redraw()


## The entry on [param column] at [param index], or null.
func entry(column: int, index: int) -> ContractEntry:
	var entries: Array = _columns[column]
	return entries[index] as ContractEntry if index < entries.size() else null


## Where a row is, in this control's pixels.
func row_rect(column: int, index: int) -> Rect2:
	var width: float = (size.x - COLUMN_GAP) * 0.5
	return Rect2(
		float(column) * (width + COLUMN_GAP),
		ROWS_TOP + float(index) * ROW_HEIGHT,
		width,
		ROW_HEIGHT - 2.0
	)


## The entry under [param point], or null.
func entry_at(point: Vector2) -> ContractEntry:
	for column in 2:
		for index in (_columns[column] as Array).size():
			if row_rect(column, index).has_point(point):
				return entry(column, index)
	return null


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_set_hovered(entry_at(motion.position))
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var clicked: ContractEntry = entry_at(click.position)
	if clicked != null and clicked.is_collectable():
		accept_event()
		collect_requested.emit(clicked)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_set_hovered(null)


func _set_hovered(entry_now: ContractEntry) -> void:
	if entry_now == _hovered:
		return
	_hovered = entry_now
	hovered_changed.emit(entry_now)
	queue_redraw()


func _draw() -> void:
	if not _note.is_empty():
		PixelText.draw(self, "CONTRACTS", Vector2.ZERO, COLOUR_TEXT)
		PixelText.draw(self, _note, Vector2(0.0, ROWS_TOP + 2.0), COLOUR_FAINT)
		return
	for column in 2:
		PixelText.draw(
			self,
			_headings[column],
			row_rect(column, 0).position - Vector2(0.0, ROWS_TOP),
			COLOUR_TEXT
		)
		for index in (_columns[column] as Array).size():
			_draw_row(entry(column, index), row_rect(column, index))


func _draw_row(contract: ContractEntry, row: Rect2) -> void:
	draw_rect(row, COLOUR_ROW_HOVER if contract == _hovered else COLOUR_ROW, true)
	var faded: bool = contract.collected
	var title_ink: Color = COLOUR_HARD if contract.hard else COLOUR_TEXT
	PixelText.draw(
		self, contract.title, row.position + Vector2(6.0, 1.0), COLOUR_FAINT if faded else title_ink
	)
	var progress_ink: Color = COLOUR_READY if contract.is_collectable() else COLOUR_FAINT
	PixelText.draw_right(
		self,
		contract.progress_text(),
		Vector2(row.end.x - PROGRESS_RIGHT, row.position.y + 1.0),
		progress_ink
	)
	var reward_ink: Color = COLOUR_COIN if contract.reward_coin > 0 else GoldPile.LABEL_COLOUR
	PixelText.draw_right(
		self,
		contract.reward_text(),
		Vector2(row.end.x - 6.0, row.position.y + 1.0),
		COLOUR_FAINT if faded else reward_ink
	)


static func _heading(title: String, board: Dictionary, now_unix: float) -> String:
	var left: String = ContractEntry.time_until(str(board.get("turnsOver", "")), now_unix)
	return title if left.is_empty() else "%s  %s left" % [title, left]
