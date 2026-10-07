class_name WalletPanel
extends Control
## The wallet: which one this account has, and signing in with one or linking one, without the
## game ever holding a wallet or a key (decision 0047).
##
## The wallet signs in the player's browser, never here. This panel shows the code to look for on
## the sign-in page, then the wallet that signed, and asks whether it is the player's before
## anything is signed in or linked. Once a wallet has signed in, it asks for the name other
## players will see, if the account has none, and lets it change later (decision 0052). Opened over
## the main menu, which hands it the keys while it is open.

## Emitted when the panel is closed.
signal closed

## What a button can do.
enum Action {
	LINK,
	SIGN_IN,
	OPEN_AGAIN,
	CANCEL,
	CONFIRM,
	DECLINE,
	START_AGAIN,
	BACK,
	NAME,
	SAVE_NAME,
	LATER,
}

const ACTION_WORDS: Dictionary = {
	Action.LINK: "LINK A WALLET TO THIS ACCOUNT",
	Action.SIGN_IN: "SIGN IN WITH A WALLET",
	Action.OPEN_AGAIN: "OPEN THE PAGE AGAIN",
	Action.CANCEL: "CANCEL",
	Action.CONFIRM: "YES, IT IS MINE",
	Action.DECLINE: "NO, IT IS NOT",
	Action.START_AGAIN: "START AGAIN",
	Action.BACK: "BACK",
	Action.NAME: "CHOOSE MY NAME",
	Action.SAVE_NAME: "SAVE THIS NAME",
	Action.LATER: "LATER",
}

## The buttons each step of a sign-in offers.
const STEP_ACTIONS: Dictionary = {
	WalletSignIn.Stage.WAITING: [Action.OPEN_AGAIN, Action.CANCEL],
	WalletSignIn.Stage.CONFIRM: [Action.CONFIRM, Action.DECLINE],
	WalletSignIn.Stage.FINISHING: [],
	WalletSignIn.Stage.FAILED: [Action.START_AGAIN, Action.BACK],
	WalletSignIn.Stage.DONE: [Action.BACK],
}

## The plate, centred on the screen, and where its buttons start.
const PLATE: Rect2 = Rect2(170.0, 64.0, 620.0, 412.0)
const BUTTONS_FROM_BOTTOM: float = 132.0
## Wide enough for the longest button's words.
const BUTTON: Vector2 = Vector2(400.0, 24.0)
const BUTTON_GAP: float = 30.0
## How big the code and the wallet are drawn, in whole multiples of the painted font.
const BIG: float = 3.0

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.94)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_ROW: Color = Color(0.1, 0.09, 0.11, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_GOOD: Color = Color(0.55, 0.85, 0.5, 1.0)
const COLOUR_BAD: Color = Color(0.88, 0.52, 0.3, 1.0)

## The sign-in under way, or waiting to begin.
var sign_in: WalletSignIn = WalletSignIn.new()
## Choosing the name other players see, while it is under way.
var naming: UsernameChoice = UsernameChoice.new()

var _selected: int = 0
## The wallet the account has, as the server says; empty when it has none or nobody asked.
var _account_wallet: String = ""
## The account's username, as the server says; empty when it has none or nobody asked.
var _account_name: String = ""
## Whether the server has answered for the account since it was last asked.
var _account_known: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	naming.changed.connect(_on_naming_changed)


## A name the server saved is the account's from then on, however the answer came.
func _on_naming_changed() -> void:
	if naming.stage == UsernameChoice.Stage.DONE:
		_account_name = naming.current
	queue_redraw()


func _process(delta: float) -> void:
	if visible:
		sign_in.tick(delta)


## Opens the panel, with a sign-in ready to begin.
func open() -> void:
	_new_sign_in()
	naming.back_out()
	_account_wallet = ""
	_account_name = ""
	_account_known = false
	visible = true
	queue_redraw()
	_ask_account()


## Opens the panel straight at choosing a name, as when the way into the dark asks for one first
## (decision 0054).
func open_for_name() -> void:
	open()
	naming.begin("")


## Closes the panel, ending a sign-in it leaves unfinished. Not while one is finishing: that
## takes a moment, and closing then would leave the player not knowing which way it went.
func close() -> void:
	if sign_in.stage == WalletSignIn.Stage.FINISHING:
		return
	if naming.stage == UsernameChoice.Stage.SAVING:
		return
	naming.back_out()
	if sign_in.stage == WalletSignIn.Stage.WAITING or sign_in.stage == WalletSignIn.Stage.CONFIRM:
		sign_in.decline()
	visible = false
	closed.emit()


## The buttons on offer now, in order: a sign-in under way offers its step's, and before one
## begins they depend on whether the game is online and the account has a wallet.
func actions() -> Array[int]:
	var offered: Array[int] = []
	if naming.stage == UsernameChoice.Stage.TYPING:
		offered = [Action.SAVE_NAME, Action.LATER]
	elif naming.stage == UsernameChoice.Stage.SAVING:
		offered = []
	elif naming.stage == UsernameChoice.Stage.DONE:
		offered = [Action.BACK]
	elif STEP_ACTIONS.has(sign_in.stage):
		offered.assign(STEP_ACTIONS[sign_in.stage])
	elif not GameApi.enabled:
		offered = [Action.BACK]
	elif Online.is_online() and _account_wallet.is_empty():
		offered = [Action.LINK, Action.SIGN_IN, Action.NAME, Action.BACK]
	elif Online.is_online():
		offered = [Action.SIGN_IN, Action.NAME, Action.BACK]
	else:
		offered = [Action.SIGN_IN, Action.BACK]
	return offered


## Does what [param action] says.
func act(action: int) -> void:
	_selected = 0
	match action:
		Action.LINK:
			await sign_in.start(true)
		Action.SIGN_IN:
			await sign_in.start(false)
		Action.OPEN_AGAIN:
			sign_in.open_page()
		Action.CANCEL, Action.DECLINE:
			await sign_in.decline()
		Action.CONFIRM:
			if await sign_in.confirm():
				await _ask_account()
				ask_name_if_none()
		Action.NAME:
			naming.begin(_account_name)
		Action.SAVE_NAME:
			await naming.save()
		Action.LATER:
			naming.back_out()
		Action.START_AGAIN:
			_new_sign_in()
		Action.BACK:
			close()
	queue_redraw()


## Where button [param index] is drawn. Up to three start at the same place; a fourth moves them
## all up a row, so the last stays clear of the hint along the bottom.
func button_rect(index: int) -> Rect2:
	var row: int = index - maxi(actions().size() - 3, 0)
	return Rect2(
		(
			PLATE.position
			+ Vector2(20.0, PLATE.size.y - BUTTONS_FROM_BOTTOM + float(row) * BUTTON_GAP)
		),
		BUTTON
	)


## Takes a key or button from the menu while the panel is open.
func handle(event: InputEvent) -> void:
	if event.is_echo():
		return
	if naming.stage == UsernameChoice.Stage.TYPING:
		if _pressed(event, [&"ui_cancel", &"pause"]):
			naming.back_out()
			return
		if _typed(event):
			return
	if _pressed(event, [&"ui_cancel", &"pause"]):
		close()
		return
	var choices: Array[int] = actions()
	if choices.is_empty():
		return
	if _pressed(event, [&"ui_up", &"move_up"]):
		_selected = wrapi(_selected - 1, 0, choices.size())
	elif _pressed(event, [&"ui_down", &"move_down"]):
		_selected = wrapi(_selected + 1, 0, choices.size())
	elif _pressed(event, [&"ui_accept", &"interact"]):
		act(choices[clampi(_selected, 0, choices.size() - 1)])
		return
	queue_redraw()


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


func _new_sign_in() -> void:
	if sign_in.changed.is_connected(queue_redraw):
		sign_in.changed.disconnect(queue_redraw)
	sign_in = WalletSignIn.new()
	sign_in.changed.connect(queue_redraw)
	_selected = 0


## Asks the server which wallet and name this account has, when it is signed in to ask.
func _ask_account() -> void:
	if not Online.is_online():
		return
	# Until it answers, nothing is known: a sign-in may have just changed which account this is.
	_account_known = false
	var answer: GameApi.Response = await GameApi.get_json("/v1/account")
	take_account(answer.status, answer.body)


## Takes the server's answer about the account: its wallet and its name, each if it has one.
func take_account(answer_status: int, body: Dictionary) -> void:
	if answer_status != 200:
		return
	var wallet: Variant = body.get("wallet_address", null)
	_account_wallet = str(wallet) if wallet is String else ""
	var username: Variant = body.get("username", null)
	_account_name = str(username) if username is String else ""
	_account_known = true
	queue_redraw()


## Asks for a name, as the panel does once a wallet signs in, when the server has said the account
## has none. An account it could not ask about is not asked for one. Whether it asked.
func ask_name_if_none() -> bool:
	if not _account_known or not _account_name.is_empty():
		return false
	naming.begin("")
	return true


## The words on a button: choosing a name says whether there is one to change.
func words_for(action: int) -> String:
	if action == Action.NAME and not _account_name.is_empty():
		return "CHANGE MY NAME"
	return str(ACTION_WORDS[action])


## Takes a key into the name being typed: a backspace, or any printable character, which the name
## keeps only if it may hold it. Whether it took the key, so a stray space or a W never presses or
## moves between the buttons while the player types.
func _typed(event: InputEvent) -> bool:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return false
	if key.keycode == KEY_BACKSPACE:
		naming.erase()
		return true
	if key.unicode < 32:
		return false
	naming.type_letter(char(key.unicode))
	return true


## What the panel says above its buttons now, line by line.
func lines() -> PackedStringArray:
	var said: String = _idle_words()
	if _naming_open():
		said = (
			"Choose the name other players will see over your head, on invites and beside what"
			+ " you say. Type it here:"
		)
	elif naming.stage == UsernameChoice.Stage.DONE:
		said = naming.words
	else:
		match sign_in.stage:
			WalletSignIn.Stage.WAITING:
				said = (
					"Your browser is open at the sign-in page. Check it shows this code, then sign"
					+ " with your wallet:"
				)
			WalletSignIn.Stage.CONFIRM:
				said = (
					"To link to this account, this wallet signed:"
					if sign_in.linking
					else "To sign in, this wallet signed:"
				)
			WalletSignIn.Stage.FINISHING:
				said = "Finishing..."
			WalletSignIn.Stage.DONE, WalletSignIn.Stage.FAILED:
				said = sign_in.words
	return PixelText.wrap(said, int(PLATE.size.x) - 40)


## The colour of the words: green for what went well, orange for a failure, and plain for anything
## still to do, such as a name asked for straight after a wallet signed in.
func ink() -> Color:
	if _naming_open():
		return COLOUR_TEXT
	if naming.stage == UsernameChoice.Stage.DONE or sign_in.stage == WalletSignIn.Stage.DONE:
		return COLOUR_GOOD
	if sign_in.stage == WalletSignIn.Stage.FAILED:
		return COLOUR_BAD
	return COLOUR_TEXT


## Whether a name is being typed or saved.
func _naming_open() -> bool:
	return (
		naming.stage == UsernameChoice.Stage.TYPING or naming.stage == UsernameChoice.Stage.SAVING
	)


## What the panel says before a sign-in begins.
func _idle_words() -> String:
	if not GameApi.enabled:
		return (
			"The game is playing offline. A wallet signs in through the game's server, so"
			+ " this needs the game online."
		)
	var safety: String = (
		" Your wallet signs in your browser, never in the game," + " and signing costs nothing."
	)
	if not Online.is_online():
		return "Not signed in. Sign in with a wallet to play as its account." + safety
	var named: String = (
		" Other players see you as %s." % _account_name
		if not _account_name.is_empty()
		else " Choose a name, so other players know who you are."
	)
	if _account_wallet.is_empty():
		return (
			"No wallet is linked to this account. Link one to keep everything it owns, or sign"
			+ " in with a wallet instead and play as that wallet's own account."
			+ named
			+ safety
		)
	return (
		(
			"This account's wallet is %s. Signing in with another plays as that wallet's account."
			% WalletSignIn.short_address(_account_wallet)
		)
		+ named
		+ safety
	)


## What is drawn large under the words, if anything: the code to look for, or the wallet.
func big_text() -> String:
	if _naming_open():
		return naming.typed + "_"
	if naming.stage == UsernameChoice.Stage.DONE:
		return naming.current
	match sign_in.stage:
		WalletSignIn.Stage.WAITING:
			return sign_in.user_code
		WalletSignIn.Stage.CONFIRM:
			return WalletSignIn.short_address(sign_in.address)
	return ""


## What is said under the large text, if anything.
func small_print() -> String:
	if _naming_open():
		if not naming.words.is_empty():
			return naming.words
		return (
			"3 to 16 letters, digits or underscores, starting with a letter. A name can change"
			+ " once for free, then once every 30 days."
		)
	match sign_in.stage:
		WalletSignIn.Stage.WAITING:
			return "The code lasts ten minutes. Never sign for a code that someone sent you."
		WalletSignIn.Stage.CONFIRM:
			return (
				"Is it yours? Check the whole address against your wallet, and say no if you do"
				+ " not know it: nothing happens until you say yes."
			)
	return ""


func _draw() -> void:
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	PixelText.draw(self, "WALLET", PLATE.position + Vector2(20.0, 16.0), COLOUR_TEXT)
	if Online.is_online():
		PixelText.draw_right(
			self,
			(
				_account_name
				if not _account_name.is_empty()
				else "account %s" % GameApi.account_id.substr(0, 8)
			),
			PLATE.position + Vector2(PLATE.size.x - 20.0, 16.0),
			COLOUR_FAINT
		)
	var at: Vector2 = PLATE.position + Vector2(20.0, 48.0)
	var said: PackedStringArray = lines()
	PixelText.draw_lines(self, said, at, ink())
	at.y += float(said.size() * GlyphPainter.LINE_HEIGHT) + 18.0
	var big: String = big_text()
	if not big.is_empty():
		_draw_big(big, at)
		at.y += float(GlyphPainter.CELL.y) * BIG + 18.0
		if sign_in.stage == WalletSignIn.Stage.CONFIRM:
			# The whole address too: the short form's ten characters are few enough that someone
			# could make a wallet that matches them, and the whole one is not.
			var whole: float = float(PixelText.width_of(sign_in.address))
			PixelText.draw(
				self,
				sign_in.address,
				Vector2(PLATE.position.x + (PLATE.size.x - whole) / 2.0, at.y),
				COLOUR_TEXT
			)
			at.y += float(GlyphPainter.LINE_HEIGHT) + 14.0
		var refused: bool = _naming_open() and not naming.words.is_empty()
		PixelText.draw_lines(
			self,
			PixelText.wrap(small_print(), int(PLATE.size.x) - 40),
			at,
			COLOUR_BAD if refused else COLOUR_FAINT
		)
	_draw_buttons()
	PixelText.draw(
		self,
		"LMB or Enter choose   RMB or Esc back",
		PLATE.position + Vector2(20.0, PLATE.size.y - 26.0),
		COLOUR_FAINT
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
