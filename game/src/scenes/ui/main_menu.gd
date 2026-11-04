class_name MainMenu
extends Control
## The first thing a player sees: the game's name over a torchlit crypt, and the way into
## everything else.
##
## Play and the stash both lead to the camp, where a bag is packed and the quartermaster
## keeps shop; the crucible is a section of its own, apart from him (decision 0039), and so is
## the Night Market, where players trade (decision 0043); how to play (decision 0060), the
## party, the wallet (decision 0047), the vault (decision 0051) and the settings open over the
## menu itself. Driven by the keys a menu is always driven by, and by the mouse.
##
## Drawn rather than built from controls, in the painted font, like the rest of the
## interface.

## What the menu offers, in order.
enum Entry { PLAY, HOW_TO_PLAY, STASH, CRUCIBLE, MARKET, PARTY, WALLET, VAULT, SETTINGS, QUIT }

const ENTRIES: Array[String] = [
	"PLAY",
	"HOW TO PLAY",
	"STASH AND QUARTERMASTER",
	"THE CRUCIBLE",
	"THE NIGHT MARKET",
	"PARTY",
	"WALLET",
	"VAULT",
	"SETTINGS",
	"QUIT",
]
const HINTS: Array[String] = [
	"Pack a bag in the camp, and go down",
	"The keys, the dark, a run and the camp",
	"What you own, and what the quartermaster will sell you",
	"Craft from recipe books, torn pages and what you brought home",
	"Buy from other players and sell to them, for coin",
	"Who goes down with you",
	"Sign in with a wallet, or link one to this account",
	"Coin into the game and out of it: deposits and withdrawals",
	"The window, the sound and the keys",
	"Leave the game",
]

## How big the title is drawn, in whole multiples of the painted font.
const TITLE_SCALE: float = 4.0

## Where the list starts and how far apart its entries are: high enough that the last entry
## clears the hint under the list.
const LIST_AT: Vector2 = Vector2(84.0, 204.0)
const ROW: float = 28.0

const COLOUR_TITLE: Color = Color(0.9, 0.84, 0.72, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_SHADE: Color = Color(0.0, 0.0, 0.0, 0.72)
const COLOUR_DIM: Color = Color(0.0, 0.0, 0.0, 0.6)

var _selected: int = 0
## What the server last said this account needs before it may play (decision 0064); empty offline.
var _door: Dictionary = {}

@onready var _settings: SettingsPanel = %Settings
@onready var _how: HowToPlayPanel = %HowToPlay
@onready var _party: PartyPanel = %Party
@onready var _wallet: WalletPanel = %Wallet
@onready var _vault: VaultPanel = %Vault
@onready var _first_run: FirstRunPanel = %FirstRun


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_settings.closed.connect(queue_redraw)
	_how.closed.connect(queue_redraw)
	_party.closed.connect(queue_redraw)
	_party.enter_requested.connect(_enter_together)
	_wallet.closed.connect(queue_redraw)
	_vault.closed.connect(queue_redraw)
	_first_run.closed.connect(_on_first_run_closed)
	GameApi.outdated.connect(_on_outdated)
	GameApi.door_refused.connect(_on_door_refused)
	# A beta build asks its player, before anything else, what the server and this machine still
	# need (decisions 0063 and 0064).
	_ask_first_run.call_deferred()
	AudioService.play_ambience(&"")
	AudioService.play_music(&"music_menu")
	# Asked on the command line to join an instance (decision 0053): straight there.
	if not OnlineFloor.asked_on_command_line().is_empty():
		SceneRouter.goto.call_deferred(OnlineFloor.SCENE)


## The entry the keys would choose now.
func get_selected() -> int:
	return _selected


## Does what [param entry] says: goes to the camp, opens a panel, or quits.
func choose(entry: int) -> void:
	AudioService.play(&"ui_back" if entry == Entry.QUIT else &"ui_accept")
	match entry:
		Entry.PLAY, Entry.STASH:
			# The beta's door first, if it still stands in the way (decision 0064).
			if not Online.door_needs(_door).is_empty():
				await _ask_first_run()
				if not Online.door_needs(_door).is_empty():
					return
			SceneRouter.goto_hub()
		Entry.CRUCIBLE:
			SceneRouter.goto_crucible()
		Entry.MARKET:
			SceneRouter.goto_market()
		Entry.HOW_TO_PLAY:
			_how.open()
		Entry.PARTY:
			_party.open()
		Entry.WALLET:
			_wallet.open()
		Entry.VAULT:
			_vault.open()
		Entry.SETTINGS:
			_settings.open()
		Entry.QUIT:
			get_tree().quit()
	queue_redraw()


## The way into the dark among others, from the party panel (decision 0054): a seat from the
## server, then the floor. A player with no name is asked for one first, since others see it.
func _enter_together() -> void:
	var seat: Dictionary = await Online.play()
	match str(seat.get("error", "")):
		"":
			OnlineFloor.pending = seat
			SceneRouter.goto(OnlineFloor.SCENE)
		"needs_name":
			_party.close()
			_wallet.open_for_name()
		"not_entitled":
			_party.say("Your wallet does not hold the entry.")
		"needs_character":
			# Characters are made in the camp, where the kit lands in the stash; decision 0069.
			_party.close()
			SceneRouter.goto_hub()
		_:
			_party.say("The way in is closed for now.")


## Where entry [param index] is drawn, in the interface's pixels.
func entry_rect(index: int) -> Rect2:
	var width: float = float(PixelText.width_of(ENTRIES[index])) + 24.0
	return Rect2(LIST_AT + Vector2(-12.0, float(index) * ROW - 6.0), Vector2(width, ROW - 4.0))


## Whether a panel is open over the menu.
func is_panel_open() -> bool:
	return _open_panel() != null


## The panel open over the menu, which takes the keys while it is open, or nothing.
func _open_panel() -> Control:
	for panel: Control in [_first_run, _settings, _how, _party, _wallet, _vault]:
		if panel.visible:
			return panel
	return null


func _unhandled_input(event: InputEvent) -> void:
	var panel: Control = _open_panel()
	if panel != null:
		panel.call(&"handle", event)
		get_viewport().set_input_as_handled()
		return
	if _pressed(event, [&"ui_up", &"move_up"]):
		_selected = wrapi(_selected - 1, 0, ENTRIES.size())
		AudioService.play(&"ui_move")
	elif _pressed(event, [&"ui_down", &"move_down"]):
		_selected = wrapi(_selected + 1, 0, ENTRIES.size())
		AudioService.play(&"ui_move")
	elif _pressed(event, [&"ui_accept", &"interact"]):
		# Taken before choosing: a choice can leave the menu, and the tree with it, and a
		# node out of the tree has no viewport to take it with.
		get_viewport().set_input_as_handled()
		choose(_selected)
		return
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if is_panel_open():
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		var over: int = _entry_at(motion.position)
		if over != -1 and over != _selected:
			_selected = over
			AudioService.play(&"ui_move")
			queue_redraw()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var chosen: int = _entry_at(click.position)
		if chosen != -1:
			accept_event()
			_selected = chosen
			choose(chosen)


func _entry_at(point: Vector2) -> int:
	for index in ENTRIES.size():
		if entry_rect(index).has_point(point):
			return index
	return -1


## Whether [param event] presses any of [param actions].
static func _pressed(event: InputEvent, actions: Array[StringName]) -> bool:
	if event.is_echo():
		return false
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false


func _draw() -> void:
	if is_panel_open():
		# The crypt dimmed behind the panel, and none of the menu showing through it.
		draw_rect(Rect2(Vector2.ZERO, size), COLOUR_DIM, true)
		return
	# Shade down the left of the screen, so the words read over the fire.
	var shade: PackedColorArray = PackedColorArray(
		[COLOUR_SHADE, Color(0, 0, 0, 0), Color(0, 0, 0, 0), COLOUR_SHADE]
	)
	draw_polygon(
		PackedVector2Array(
			[
				Vector2.ZERO,
				Vector2(size.x * 0.55, 0.0),
				Vector2(size.x * 0.55, size.y),
				Vector2(0.0, size.y)
			]
		),
		shade
	)
	_draw_title()
	for index in ENTRIES.size():
		var chosen: bool = index == _selected
		var at: Vector2 = LIST_AT + Vector2(0.0, float(index) * ROW)
		if chosen:
			PixelText.draw(self, ">", at - Vector2(14.0, 0.0), COLOUR_CHOSEN)
		PixelText.draw(self, ENTRIES[index], at, COLOUR_CHOSEN if chosen else COLOUR_TEXT)
	PixelText.draw(self, HINTS[_selected], Vector2(LIST_AT.x, size.y - 48.0), COLOUR_FAINT)
	PixelText.draw_right(
		self, "build %s" % GameVersion.BUILD, Vector2(size.x - 16.0, size.y - 28.0), COLOUR_FAINT
	)
	_draw_outdated()


## The server will not serve this build (decision 0061): said where the build is named, with
## where to get a newer one.
func _draw_outdated() -> void:
	var right: float = size.x - 16.0
	if not GameApi.suspended_until.is_empty():
		PixelText.draw_right(
			self,
			"This account is suspended until %s." % GameApi.suspended_until,
			Vector2(right, size.y - 108.0),
			COLOUR_CHOSEN
		)
	if GameApi.outdated_minimum.is_empty():
		return
	PixelText.draw_right(
		self,
		"This build is too old to play online. Get build %s." % GameApi.outdated_minimum,
		Vector2(right, size.y - 88.0),
		COLOUR_CHOSEN
	)
	if not GameApi.outdated_download.is_empty():
		PixelText.draw_right(
			self, GameApi.outdated_download.left(60), Vector2(right, size.y - 68.0), COLOUR_FAINT
		)


func _on_outdated(_minimum: String, _download: String) -> void:
	queue_redraw()


## What a beta build asks before anyone goes down (decisions 0063 and 0064): what the server's door
## still needs, once signed in, and whether telemetry may be sent.
func _ask_first_run() -> void:
	var status: Dictionary = {}
	if GameApi.enabled and await Online.ensure_signed_in():
		status = await Online.door_status()
	_door = status
	if is_inside_tree() and not is_panel_open() and FirstRunPanel.needed(status):
		_first_run.open(status)


## The door's panel closed: what the server says now, for the next time PLAY is chosen.
func _on_first_run_closed() -> void:
	queue_redraw()
	if GameApi.enabled and Online.is_online():
		_door = await Online.door_status()


## The server turned a request away at the door: what it needs is asked again before PLAY.
func _on_door_refused(reason: String) -> void:
	if reason == "terms_needed":
		_door["terms_needed"] = true
	elif reason == "not_invited":
		_door["invite_only"] = true
		_door["invited"] = false
	queue_redraw()


func _draw_title() -> void:
	var title: String = "THE DESCENT"
	var width: float = float(PixelText.width_of(title)) * TITLE_SCALE
	var at: Vector2 = Vector2(LIST_AT.x - 8.0, 70.0)
	for offset: Vector2 in [Vector2(3, 3), Vector2.ZERO]:
		draw_set_transform(at + offset, 0.0, Vector2(TITLE_SCALE, TITLE_SCALE))
		PixelText.draw(
			self,
			title,
			Vector2.ZERO,
			Color(0, 0, 0, 0.8) if offset != Vector2.ZERO else COLOUR_TITLE
		)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	PixelText.draw(
		self,
		"descend, take what you can, and get out alive",
		Vector2(at.x + 4.0, at.y + float(GlyphPainter.CELL.y) * TITLE_SCALE + 14.0),
		COLOUR_FAINT
	)
	# A rule under the title, as long as the title.
	draw_rect(
		Rect2(
			at + Vector2(0.0, float(GlyphPainter.CELL.y) * TITLE_SCALE + 6.0), Vector2(width, 2.0)
		),
		COLOUR_CHOSEN * Color(1, 1, 1, 0.6),
		true
	)
