class_name VaultPanel
extends Control
## The vault (decision 0051): coin going into the game and coming out of it, with the chain's
## own record a click away at every step.
##
## It shows what the server says: the coin in the game, what the linked wallet holds, the vault's
## address to deposit to, and every deposit and withdrawal, each a click from the explorer. A
## withdrawal takes two clicks here, choosing the amount and confirming it, and then the
## player's own wallet signs it in the browser. Nothing is signed, and no balance decided, in
## the game. Opened over the main menu, which hands it the keys while it is open.

## Emitted when the panel is closed.
signal closed

## What a button can do.
enum Action {
	WITHDRAW,
	COPY,
	EXPLORER,
	REFRESH,
	BACK,
	REVIEW,
	MOST,
	CANCEL,
	CONFIRM,
	DECLINE,
	OPEN_AGAIN,
	STOP,
	TRANSACTION,
	VAULT,
}

const ACTION_WORDS: Dictionary = {
	Action.WITHDRAW: "WITHDRAW TO MY WALLET",
	Action.COPY: "COPY THE VAULT'S ADDRESS",
	Action.EXPLORER: "SEE THE VAULT ON CHAIN",
	Action.REFRESH: "LOOK AGAIN",
	Action.BACK: "BACK",
	Action.REVIEW: "WITHDRAW",
	Action.MOST: "THE MOST I MAY",
	Action.CANCEL: "CANCEL",
	Action.CONFIRM: "YES, WITHDRAW",
	Action.DECLINE: "NO",
	Action.OPEN_AGAIN: "OPEN THE PAGE AGAIN",
	Action.STOP: "STOP WATCHING",
	Action.TRANSACTION: "SEE IT ON CHAIN",
	Action.VAULT: "BACK TO THE VAULT",
}

## The plate, centred on the screen.
const PLATE: Rect2 = Rect2(90.0, 34.0, 780.0, 472.0)
## Buttons sit in two columns, three rows, above the footer.
const BUTTON: Vector2 = Vector2(360.0, 24.0)
const BUTTON_GAP: Vector2 = Vector2(380.0, 30.0)
const BUTTONS_FROM_BOTTOM: float = 126.0
## The two lists, side by side, and how many rows each shows.
const LIST_TOP: float = 144.0
const LIST_ROWS: int = 5
const RIGHT_COLUMN: float = 390.0
## Where a value starts, after its label.
const VALUE_AT: float = 170.0
## How big an amount or a code is drawn, in whole multiples of the painted font.
const BIG: float = 3.0

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.94)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_ROW: Color = Color(0.1, 0.09, 0.11, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_GOOD: Color = Color(0.55, 0.85, 0.5, 1.0)
const COLOUR_BAD: Color = Color(0.88, 0.52, 0.3, 1.0)

## The vault as the server says it is.
var book: VaultBook = VaultBook.new()
## The withdrawal under way, if one is.
var flow: VaultFlow = VaultFlow.new(book)

var _selected: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	book.changed.connect(queue_redraw)
	flow.changed.connect(queue_redraw)


func _process(delta: float) -> void:
	if visible and await flow.tick(delta):
		book.refresh()


## Opens the panel and asks the server for everything it shows.
func open() -> void:
	_selected = 0
	book.words = ""
	visible = true
	queue_redraw()
	book.refresh()


## Closes the panel. Not while a withdrawal is being asked for: that takes a moment, and closing
## then would leave the player not knowing which way it went.
func close() -> void:
	if flow.stage == VaultFlow.Stage.ASKING:
		return
	flow.back_out()
	visible = false
	closed.emit()


## Whether the vault itself is shown, rather than a step of a withdrawal or a reason it cannot be.
func showing_vault() -> bool:
	return Online.is_online() and flow.stage == VaultFlow.Stage.NONE and not _first_load()


## The buttons on offer now, in order.
func actions() -> Array[int]:
	var offered: Array[int] = [Action.BACK]
	if showing_vault():
		offered = [Action.WITHDRAW, Action.COPY]
		if not book.explorer.is_empty():
			offered.append(Action.EXPLORER)
		offered.append_array([Action.REFRESH, Action.BACK])
		return offered
	match flow.stage:
		VaultFlow.Stage.CHOOSING:
			offered = [Action.REVIEW, Action.MOST, Action.CANCEL]
		VaultFlow.Stage.CONFIRMING:
			offered = [Action.CONFIRM, Action.DECLINE]
		VaultFlow.Stage.ASKING:
			offered = []
		VaultFlow.Stage.SIGNING:
			offered = [Action.OPEN_AGAIN, Action.STOP]
		VaultFlow.Stage.FOLLOWING, VaultFlow.Stage.DONE:
			offered = [Action.VAULT]
			if not flow.transaction_url.is_empty():
				offered.push_front(Action.TRANSACTION)
		VaultFlow.Stage.FAILED:
			offered = [Action.VAULT, Action.BACK]
	return offered


## The words on a button: the review button says what it will withdraw.
func words_for(action: int) -> String:
	if action == Action.REVIEW and not flow.amount.is_empty():
		return "WITHDRAW %s" % VaultMoney.grouped(int(flow.amount))
	return str(ACTION_WORDS[action])


## Does what [param action] says.
func act(action: int) -> void:
	_selected = 0
	match action:
		Action.WITHDRAW:
			var problem: String = book.withdraw_problem()
			if problem.is_empty():
				flow.begin()
			else:
				book.words = problem
		Action.COPY:
			book.copy_vault()
		Action.EXPLORER:
			book.open_vault_in_explorer()
		Action.REFRESH:
			book.words = ""
			await book.refresh()
		Action.BACK:
			close()
		Action.REVIEW:
			flow.review()
		Action.MOST:
			flow.choose_most()
		Action.CANCEL, Action.DECLINE:
			flow.back_out()
		Action.CONFIRM:
			await flow.confirm()
		Action.OPEN_AGAIN:
			flow.open_page()
		Action.STOP, Action.VAULT:
			flow.stop_following()
			await book.refresh()
		Action.TRANSACTION:
			flow.open_transaction()
	queue_redraw()


## Where button [param index] is drawn: two to a row.
func button_rect(index: int) -> Rect2:
	var column: int = index % 2
	var row: int = int(index / 2.0)
	return Rect2(
		(
			PLATE.position
			+ Vector2(
				20.0 + float(column) * BUTTON_GAP.x,
				PLATE.size.y - BUTTONS_FROM_BOTTOM + float(row) * BUTTON_GAP.y
			)
		),
		BUTTON
	)


## Where row [param index] of a list is drawn: the deposits on the left, the withdrawals on the
## right. A click on a row opens it on chain.
func row_rect(withdrawals_side: bool, index: int) -> Rect2:
	var left: float = PLATE.position.x + (RIGHT_COLUMN if withdrawals_side else 20.0)
	return Rect2(
		Vector2(left - 4.0, LIST_TOP + float(index + 1) * GlyphPainter.LINE_HEIGHT - 2.0),
		Vector2(360.0, float(GlyphPainter.LINE_HEIGHT))
	)


## Takes a key or button from the menu while the panel is open.
func handle(event: InputEvent) -> void:
	if event.is_echo():
		return
	if _pressed(event, [&"ui_cancel", &"pause"]):
		if flow.stage == VaultFlow.Stage.CHOOSING or flow.stage == VaultFlow.Stage.CONFIRMING:
			flow.back_out()
		else:
			close()
		return
	if flow.stage == VaultFlow.Stage.CHOOSING and _typed(event):
		return
	var choices: Array[int] = actions()
	if choices.is_empty():
		return
	if _pressed(event, [&"ui_up", &"move_up", &"ui_left", &"move_left"]):
		_selected = wrapi(_selected - 1, 0, choices.size())
	elif _pressed(event, [&"ui_down", &"move_down", &"ui_right", &"move_right"]):
		_selected = wrapi(_selected + 1, 0, choices.size())
	elif _pressed(event, [&"ui_accept", &"interact"]):
		act(choices[clampi(_selected, 0, choices.size() - 1)])
		return
	queue_redraw()


## What the panel says at the top of a step, line by line.
func lines() -> PackedStringArray:
	var said: String = ""
	if not Online.is_online():
		said = _offline_words()
	elif _first_load() or flow.stage == VaultFlow.Stage.ASKING:
		said = "Asking the vault..."
	else:
		match flow.stage:
			VaultFlow.Stage.CHOOSING:
				said = (
					(
						"How many tokens to withdraw to your linked wallet, %s? Type the amount."
						% WalletSignIn.short_address(book.wallet)
					)
					+ " At most %s now." % VaultMoney.grouped(book.most_allowed())
				)
			VaultFlow.Stage.CONFIRMING:
				said = "Withdraw this many tokens from the game to your linked wallet?"
			VaultFlow.Stage.SIGNING:
				said = (
					"Your browser is open at the withdrawal page. Check it shows this code, then"
					+ " sign with your linked wallet:"
				)
			_:
				said = flow.words
	return PixelText.wrap(said, int(PLATE.size.x) - 40)


## What is drawn large under the words, if anything: an amount, or the code to look for.
func big_text() -> String:
	var shown: String = ""
	var amount: String = VaultMoney.grouped(int(flow.amount)) if not flow.amount.is_empty() else ""
	match flow.stage:
		VaultFlow.Stage.CHOOSING:
			shown = amount + "_"
		VaultFlow.Stage.CONFIRMING, VaultFlow.Stage.FOLLOWING, VaultFlow.Stage.DONE:
			shown = amount
		VaultFlow.Stage.SIGNING:
			shown = flow.user_code
	return shown


## What is said under the large text, if anything.
func small_print() -> String:
	var said: String = ""
	match flow.stage:
		VaultFlow.Stage.CHOOSING:
			said = (
				flow.words
				if not flow.words.is_empty()
				else "Withdrawals go only to the wallet linked to this account."
			)
		VaultFlow.Stage.CONFIRMING:
			said = (
				"Your wallet signs it next, in your browser, and nothing moves until it does."
				+ " Signing costs nothing."
			)
		VaultFlow.Stage.SIGNING:
			said = "The code lasts ten minutes. Never sign for a code that someone sent you."
		VaultFlow.Stage.FOLLOWING, VaultFlow.Stage.DONE:
			said = "Status: %s" % str(VaultFlow.STATUS_WORDS.get(flow.status, flow.status))
	return said


## The warnings under the vault: where to deposit from, what to keep in the wallet, and how long
## the chain takes.
func warnings() -> String:
	var keep: String = VaultMoney.text(book.required, book.decimals)
	var spare: int = book.spare_to_deposit()
	var keeping: String = (
		(
			"Keep %s in your wallet for the entry: you may deposit %s and still go down."
			% [keep, VaultMoney.grouped(spare)]
		)
		if spare > 0
		else "Keep %s in your wallet for the entry: coin in the game does not count." % keep
	)
	return (
		"Deposit by sending tokens to the vault from your linked wallet only: from any other"
		+ " address they wait for a person. "
		+ keeping
		+ " Deposits and withdrawals count once the chain makes them final, about a quarter"
		+ " of an hour."
	)


## Rows of the deposits list, as shown: the amount and when it was credited.
func deposit_rows() -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	for deposit: Dictionary in book.deposits.slice(0, LIST_ROWS):
		rows.append(
			(
				"%s  %s"
				% [
					VaultMoney.text(str(deposit.get("amount", "0")), book.decimals).lpad(7),
					VaultMoney.when(str(deposit.get("credited_at", "")))
				]
			)
		)
	return rows


## Rows of the withdrawals list, as shown: the amount and where it has got to.
func withdrawal_rows() -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	for withdrawal: Dictionary in book.withdrawals.slice(0, LIST_ROWS):
		var said: String = str(withdrawal.get("status", ""))
		rows.append(
			(
				"%s  %s"
				% [
					VaultMoney.text(str(withdrawal.get("amount", "0")), book.decimals).lpad(7),
					str(VaultFlow.STATUS_WORDS.get(said, said))
				]
			)
		)
	return rows


## Takes a digit or a backspace into the amount being chosen. Whether it took the key.
func _typed(event: InputEvent) -> bool:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return false
	if key.keycode == KEY_BACKSPACE:
		flow.erase()
		return true
	var letter: String = char(key.unicode) if key.unicode > 0 else ""
	if letter.length() == 1 and "0123456789".contains(letter):
		flow.type_digit(letter)
		return true
	return false


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	accept_event()
	if click.button_index == MOUSE_BUTTON_RIGHT:
		close()
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	var choices: Array[int] = actions()
	for index in choices.size():
		if button_rect(index).has_point(click.position):
			act(choices[index])
			return
	if showing_vault():
		_open_row_at(click.position)


## Opens on chain the deposit or withdrawal whose row is at [param point], if it has a link.
func _open_row_at(point: Vector2) -> void:
	for side in [false, true]:
		var shown: Array[Dictionary] = book.withdrawals if side else book.deposits
		for index in mini(LIST_ROWS, shown.size()):
			if row_rect(side, index).has_point(point):
				var link: Variant = shown[index].get("explorer_url", null)
				VaultFlow.open_link(str(link) if link is String else "")
				return


## Whether the vault is being asked for the first time since the panel opened.
func _first_load() -> bool:
	return book.loading and book.vault.is_empty() and book.wallet.is_empty()


func _offline_words() -> String:
	if not GameApi.enabled:
		return (
			"The game is playing offline. The vault is the game's server's, so this needs the"
			+ " game online."
		)
	return "Not signed in. Sign in with a wallet in WALLET, then open the vault."


func _draw() -> void:
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	PixelText.draw(self, "VAULT", PLATE.position + Vector2(20.0, 16.0), COLOUR_TEXT)
	if Online.is_online():
		var named: String = (
			book.username
			if not book.username.is_empty()
			else "account %s" % GameApi.account_id.substr(0, 8)
		)
		var right: Vector2 = PLATE.position + Vector2(PLATE.size.x - 20.0, 16.0)
		PixelText.draw_right(self, named, right, COLOUR_FAINT)
		# The skulls the account carries, beside its name, as everywhere a name is written.
		var marks: float = SkullMark.width_of(book.skulls)
		SkullMark.draw(
			self, right - Vector2(float(PixelText.width_of(named)) + marks + 2.0, -1.0), book.skulls
		)
	if showing_vault():
		_draw_vault()
	else:
		_draw_step()
	_draw_buttons()
	PixelText.draw(
		self,
		"LMB or Enter choose   RMB or Esc back",
		PLATE.position + Vector2(20.0, PLATE.size.y - 26.0),
		COLOUR_FAINT
	)


## The vault itself: the balances, the address, the two lists and the warnings.
func _draw_vault() -> void:
	var left: float = PLATE.position.x + 20.0
	var at: Vector2 = Vector2(left, PLATE.position.y + 46.0)
	var line: float = float(GlyphPainter.LINE_HEIGHT)
	var wallet_said: String = (
		(
			"%s holds %s"
			% [WalletSignIn.short_address(book.wallet), VaultMoney.text(book.held, book.decimals)]
		)
		if not book.wallet.is_empty()
		else "none linked"
	)
	var values: Array = [
		["In the game", "%s coin" % VaultMoney.text(book.balance, book.decimals), COLOUR_CHOSEN],
		["Your wallet", wallet_said, COLOUR_TEXT],
		["The vault", book.vault if not book.vault.is_empty() else "none here", COLOUR_TEXT],
	]
	for value: Array in values:
		PixelText.draw(self, str(value[0]), at, COLOUR_FAINT)
		PixelText.draw(self, str(value[1]), at + Vector2(VALUE_AT, 0.0), value[2] as Color)
		at.y += line

	_draw_list(false, "DEPOSITS", deposit_rows())
	_draw_list(true, "WITHDRAWALS", withdrawal_rows())

	var below: float = LIST_TOP + float(LIST_ROWS + 1) * line + 12.0
	var said: String = book.words if not book.words.is_empty() else warnings()
	PixelText.draw_lines(
		self,
		PixelText.wrap(said, int(PLATE.size.x) - 40),
		Vector2(left, below),
		COLOUR_CHOSEN if not book.words.is_empty() else COLOUR_FAINT
	)


func _draw_list(withdrawals_side: bool, title: String, rows: PackedStringArray) -> void:
	var at: Vector2 = Vector2(
		PLATE.position.x + (RIGHT_COLUMN if withdrawals_side else 20.0), LIST_TOP
	)
	PixelText.draw(self, title, at, COLOUR_TEXT)
	if rows.is_empty():
		PixelText.draw(
			self, "none yet", at + Vector2(0.0, float(GlyphPainter.LINE_HEIGHT)), COLOUR_FAINT
		)
		return
	for index in rows.size():
		PixelText.draw(
			self,
			rows[index],
			at + Vector2(0.0, float(index + 1) * GlyphPainter.LINE_HEIGHT),
			COLOUR_TEXT
		)


## A step of a withdrawal, or the vault offline or loading: words, then something large, then
## small print.
func _draw_step() -> void:
	var at: Vector2 = PLATE.position + Vector2(20.0, 48.0)
	var ink: Color = COLOUR_TEXT
	if flow.stage == VaultFlow.Stage.DONE:
		ink = COLOUR_GOOD
	elif flow.stage == VaultFlow.Stage.FAILED:
		ink = COLOUR_BAD
	var said: PackedStringArray = lines()
	PixelText.draw_lines(self, said, at, ink)
	at.y += float(said.size() * GlyphPainter.LINE_HEIGHT) + 18.0
	var big: String = big_text()
	if big.is_empty():
		return
	_draw_big(big, at)
	at.y += float(GlyphPainter.CELL.y) * BIG + 18.0
	if flow.stage == VaultFlow.Stage.CONFIRMING:
		# The whole wallet, so the player checks it against their own, not just its ends.
		var whole: float = float(PixelText.width_of(book.wallet))
		PixelText.draw(
			self,
			book.wallet,
			Vector2(PLATE.position.x + (PLATE.size.x - whole) / 2.0, at.y),
			COLOUR_TEXT
		)
		at.y += float(GlyphPainter.LINE_HEIGHT) + 14.0
	var refused: bool = flow.stage == VaultFlow.Stage.CHOOSING and not flow.words.is_empty()
	PixelText.draw_lines(
		self,
		PixelText.wrap(small_print(), int(PLATE.size.x) - 40),
		at,
		COLOUR_BAD if refused else COLOUR_FAINT
	)


func _draw_big(text: String, at: Vector2) -> void:
	var width: float = float(PixelText.width_of(text)) * BIG
	var left: Vector2 = Vector2(PLATE.position.x + (PLATE.size.x - width) / 2.0, at.y)
	draw_set_transform(left, 0.0, Vector2(BIG, BIG))
	PixelText.draw(self, text, Vector2.ZERO, COLOUR_CHOSEN)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_buttons() -> void:
	var choices: Array[int] = actions()
	for index in choices.size():
		var box: Rect2 = button_rect(index)
		var chosen: bool = index == _selected
		draw_rect(box, COLOUR_ROW, true)
		draw_rect(box, COLOUR_CHOSEN if chosen else COLOUR_FRAME, false, 2.0)
		PixelText.draw(
			self,
			words_for(choices[index]),
			box.position + Vector2(10.0, 5.0),
			COLOUR_CHOSEN if chosen else COLOUR_TEXT
		)


static func _pressed(event: InputEvent, actions_wanted: Array[StringName]) -> bool:
	for action in actions_wanted:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
