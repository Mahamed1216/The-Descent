class_name WalletPanel
extends Control
## The wallet: which one this account has, and signing in with one or linking one, without the
## game ever holding a wallet or a key (decision 0047).
##
## The wallet signs in the player's browser, never here. This panel shows the code to look for on
## the sign-in page, then the wallet that signed, and asks whether it is the player's before
## anything is signed in or linked. Opened over the main menu, which hands it the keys while it
## is open.

## Emitted when the panel is closed.
signal closed

## What a button can do.
enum Action { LINK, SIGN_IN, OPEN_AGAIN, CANCEL, CONFIRM, DECLINE, START_AGAIN, BACK }

const ACTION_WORDS: Dictionary = {
	Action.LINK: "LINK A WALLET TO THIS ACCOUNT",
	Action.SIGN_IN: "SIGN IN WITH A WALLET",
	Action.OPEN_AGAIN: "OPEN THE PAGE AGAIN",
	Action.CANCEL: "CANCEL",
	Action.CONFIRM: "YES, IT IS MINE",
	Action.DECLINE: "NO, IT IS NOT",
	Action.START_AGAIN: "START AGAIN",
	Action.BACK: "BACK",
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

var _selected: int = 0
## The wallet the account has, as the server says; empty when it has none or nobody asked.
var _account_wallet: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	if visible:
		sign_in.tick(delta)


## Opens the panel, with a sign-in ready to begin.
func open() -> void:
	_new_sign_in()
	_account_wallet = ""
	visible = true
	queue_redraw()
	_ask_account()


## Closes the panel, ending a sign-in it leaves unfinished. Not while one is finishing: that
## takes a moment, and closing then would leave the player not knowing which way it went.
func close() -> void:
	if sign_in.stage == WalletSignIn.Stage.FINISHING:
		return
	if sign_in.stage == WalletSignIn.Stage.WAITING or sign_in.stage == WalletSignIn.Stage.CONFIRM:
		sign_in.decline()
	visible = false
	closed.emit()


## The buttons on offer now, in order: a sign-in under way offers its step's, and before one
## begins they depend on whether the game is online and the account has a wallet.
func actions() -> Array[int]:
	var offered: Array[int] = []
	if STEP_ACTIONS.has(sign_in.stage):
		offered.assign(STEP_ACTIONS[sign_in.stage])
	elif not GameApi.enabled:
		offered = [Action.BACK]
	elif Online.is_online() and _account_wallet.is_empty():
		offered = [Action.LINK, Action.SIGN_IN, Action.BACK]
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
				_ask_account()
		Action.START_AGAIN:
			_new_sign_in()
		Action.BACK:
			close()
	queue_redraw()


## Where button [param index] is drawn.
func button_rect(index: int) -> Rect2:
	return Rect2(
		(
			PLATE.position
			+ Vector2(20.0, PLATE.size.y - BUTTONS_FROM_BOTTOM + float(index) * BUTTON_GAP)
		),
		BUTTON
	)


## Takes a key or button from the menu while the panel is open.
func handle(event: InputEvent) -> void:
	if event.is_echo():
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


## Asks the server which wallet this account has, when it is signed in to ask.
func _ask_account() -> void:
	if not Online.is_online():
		return
	var answer: GameApi.Response = await GameApi.get_json("/v1/account")
	if answer.is_ok():
		var wallet: Variant = answer.body.get("wallet_address", null)
		_account_wallet = str(wallet) if wallet is String else ""
		queue_redraw()


## What the panel says above its buttons now, line by line.
func lines() -> PackedStringArray:
	var width: int = int(PLATE.size.x) - 40
	match sign_in.stage:
		WalletSignIn.Stage.WAITING:
			return PixelText.wrap(
				(
					"Your browser is open at the sign-in page. Check it shows this code, then sign"
					+ " with your wallet:"
				),
				width
			)
		WalletSignIn.Stage.CONFIRM:
			return PixelText.wrap(
				(
					"To link to this account, this wallet signed:"
					if sign_in.linking
					else "To sign in, this wallet signed:"
				),
				width
			)
		WalletSignIn.Stage.FINISHING:
			return PackedStringArray(["Finishing..."])
		WalletSignIn.Stage.DONE, WalletSignIn.Stage.FAILED:
			return PixelText.wrap(sign_in.words, width)
	return PixelText.wrap(_idle_words(), width)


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
	if _account_wallet.is_empty():
		return (
			"No wallet is linked to this account. Link one to keep everything it owns, or sign"
			+ " in with a wallet instead and play as that wallet's own account."
			+ safety
		)
	return (
		(
			"This account's wallet is %s. Signing in with another plays as that wallet's account."
			% WalletSignIn.short_address(_account_wallet)
		)
		+ safety
	)


## What is drawn large under the words, if anything: the code to look for, or the wallet.
func big_text() -> String:
	match sign_in.stage:
		WalletSignIn.Stage.WAITING:
			return sign_in.user_code
		WalletSignIn.Stage.CONFIRM:
			return WalletSignIn.short_address(sign_in.address)
	return ""


## What is said under the large text, if anything.
func small_print() -> String:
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
			"account %s" % GameApi.account_id.substr(0, 8),
			PLATE.position + Vector2(PLATE.size.x - 20.0, 16.0),
			COLOUR_FAINT
		)
	var at: Vector2 = PLATE.position + Vector2(20.0, 48.0)
	var ink: Color = COLOUR_TEXT
	if sign_in.stage == WalletSignIn.Stage.DONE:
		ink = COLOUR_GOOD
	elif sign_in.stage == WalletSignIn.Stage.FAILED:
		ink = COLOUR_BAD
	var said: PackedStringArray = lines()
	PixelText.draw_lines(self, said, at, ink)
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
		PixelText.draw_lines(
			self, PixelText.wrap(small_print(), int(PLATE.size.x) - 40), at, COLOUR_FAINT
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
			str(ACTION_WORDS[choices[index]]),
			box.position + Vector2(10.0, 5.0),
			COLOUR_CHOSEN if chosen else COLOUR_TEXT
		)


static func _pressed(event: InputEvent, actions_wanted: Array[StringName]) -> bool:
	for action in actions_wanted:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
