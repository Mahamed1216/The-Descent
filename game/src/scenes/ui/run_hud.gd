class_name RunHud
extends Control
## What a player is told while they are down there.
##
## Deliberately little. The design bible is explicit that no perfect map exists and
## that players do not automatically know extraction positions, the next room,
## enemies, traps or other parties, and the readout this replaces broke all four of
## those at once: it printed the number of rooms to extraction, how many traps were
## armed, how many creatures were still alive and how much of the floor had been
## explored. That is a debugging tool, and it is behind the debug view now.
##
## What is left is what a body knows about itself: how hurt it is, how much wind it
## has, whether its torch is burning, what it is carrying that opens doors, and how
## far down it went. Everything else is for the player to find out by looking, which
## is the whole game.
##
## Two things are said in words: what the interact key will do to whatever is in
## reach, and anything the world has just told the player, such as a door being
## locked. Both are about what is right in front of the player, and neither says
## anything the room itself has not already shown.
##
## A third, across the top, only while a player is new: the first time each core rule
## matters, a line on how it works (decision 0060). It says how the dark works, never
## what the dark holds.
##
## Drawn rather than built from controls, in the painted font and on the locked
## palette, so the interface is the same material as the floor behind it.

## How wide the two meters are, in pixels.
const METER_WIDTH: int = 124
const METER_HEIGHT: int = 10
## The mana bar, thinner than the two above it.
const MANA_HEIGHT: int = 5

## Where the meters sit, measured from the bottom left of the screen.
const MARGIN: Vector2 = Vector2(12.0, 16.0)

## Torn from the palette rather than picked: the interface is drawn in the same
## thirty six colours as everything else.
const PALETTE: String = "res://assets/palette/descent.tres"

## How far above the bottom of the screen the prompt sits: clear of the meters,
## and low enough to stay out of the middle of the room.
const PROMPT_BOTTOM: float = 108.0

## Room around the words of the prompt and of each message.
const PROMPT_PAD: Vector2 = Vector2(8.0, 4.0)

## One belt slot on the hud, and the room between two.
const BELT_BOX: Vector2 = Vector2(26.0, 26.0)
const BELT_GAP: float = 6.0

## How long the name of a floor just arrived on stays across the screen, in seconds.
const BANNER_SECONDS: float = 4.0

## Where a hint's first line sits, from the top of the screen: under the floor's name and the keys
## carried, and clear above the banner.
const HINT_TOP: float = 60.0

## The biome the floor is, written after its number.
var biome_name: String = ""

## How many arrows the pack holds, shown beside the belt while a bow is in hand, or below nought
## for none shown. Set by the floor each frame. Decision 0070.
var arrows: int = -1

## The mana the delver holds, drawn as a thin bar under stamina; and the spell chosen from the
## focus in hand, with its price, or nothing. Set by the floor. Decision 0071.
var mana: ManaPool = null
var spell: String = ""

var _combatant: Combatant = null
## The banner's lines, and how long it has left.
var _banner: Array[String] = []
var _banner_left: float = 0.0
var _stamina: StaminaPool = null
var _torch: Torch = null
var _depth: int = 1
var _keys: Array = []
var _prompt_key: String = ""
var _prompt: String = ""
var _messages: MessageFeed = MessageFeed.new()
var _belt_counts: Array[int] = []
var _gold: int = 0
var _progress_label: String = ""
var _progress: float = 0.0
## The hint showing, a line at a time, and how much of it can be seen.
var _hint: PackedStringArray = PackedStringArray()
var _hint_opacity: float = 0.0

var _ink_frame: Color = Color.BLACK
var _ink_empty: Color = Color.BLACK
var _ink_health: Color = Color.BLACK
var _ink_health_low: Color = Color.BLACK
## The health bar while poison is in the blood, and while burning.
var _ink_poisoned: Color = Color.BLACK
var _ink_burning: Color = Color.BLACK
var _ink_cursed: Color = Color.BLACK
var _ink_stamina: Color = Color.BLACK
var _ink_text: Color = Color.BLACK
var _ink_faint: Color = Color.BLACK
var _ink_lit: Color = Color.BLACK
var _ink_mana: Color = Color.BLACK


func _ready() -> void:
	var palette: Palette = load(PALETTE) as Palette
	_ink_frame = palette.darkest()
	_ink_empty = palette.nearest(Color("#25252f"))
	_ink_health = palette.nearest(Color("#ad522a"))
	_ink_health_low = palette.nearest(Color("#cb7e41"))
	_ink_poisoned = palette.nearest(Color("#6b8e23"))
	_ink_burning = palette.nearest(Color("#e1a752"))
	_ink_cursed = palette.nearest(Color("#426b98"))
	_ink_stamina = palette.nearest(Color("#96834d"))
	_ink_text = palette.nearest(Color("#cfac8f"))
	_ink_faint = palette.nearest(Color("#5b565b"))
	_ink_lit = palette.nearest(Color("#e1a752"))
	_ink_mana = palette.nearest(Color("#7aa9d3"))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Binds the body this reports on, and the torch it is carrying.
func watch(combatant: Combatant, stamina: StaminaPool, torch: Torch) -> void:
	_combatant = combatant
	_stamina = stamina
	_torch = torch
	queue_redraw()


## Tells the hud how deep the run is and what it has picked up that opens doors.
func show_run(depth: int, keys: Array) -> void:
	_depth = depth
	_keys = keys
	queue_redraw()


## Says what the interact key will do right now: [param key] is the key's name
## and [param text] the action. Empty text shows nothing.
##
## Without this nothing on screen ever said a body could be searched or a door was
## locked. The player had to press the key at everything to find out, and a locked
## door answered by doing nothing at all.
func show_prompt(key: String, text: String) -> void:
	_prompt_key = key
	_prompt = text


## What the prompt currently says, for tests.
func get_prompt() -> String:
	return _prompt


## Shows how many of each belt slot's kind the pack holds, slot by slot. What each slot
## holds and the key that uses it are read from the settings and the input map as the
## belt is drawn, so changing either shows at once.
##
## Beside the torch, because both are things a body carries to stay alive, and a player
## about to die should not have to open the pack to find out whether they have a drink
## left.
func show_belt(counts: Array[int]) -> void:
	_belt_counts = counts


## How many of each belt slot's kind the hud says the pack holds, for tests.
func get_belt_counts() -> Array[int]:
	return _belt_counts


## Shows the gold the run is carrying: what comes home at the gate, and what a
## death takes.
func show_gold(amount: int) -> void:
	_gold = maxi(0, amount)


## How much gold the hud says is carried, for tests.
func get_gold() -> int:
	return _gold


## Shows something the player is in the middle of, such as climbing a rope, and
## how far through it they are from 0 to 1. Empty text shows nothing.
func show_progress(label: String, ratio: float) -> void:
	_progress_label = label
	_progress = clampf(ratio, 0.0, 1.0)


## Shows [param text] for a few seconds above the prompt.
func show_message(text: String) -> void:
	_messages.push(text)


## Names the floor just arrived on across the top of the screen for a few seconds:
## [param title] is the biome, [param subtitle] the floor.
func announce(title: String, subtitle: String) -> void:
	_banner = [title, subtitle]
	_banner_left = BANNER_SECONDS


## Whether the name of the floor is still across the screen. A hint waits for it to go.
func is_announcing() -> bool:
	return _banner_left > 0.0


## Shows a first lesson across the top of the screen (decision 0060), a line at a time, as much
## as [param opacity] lets it be seen. No lines show nothing. A key, written in square brackets,
## is drawn in the light's colour.
func show_hint(lines: PackedStringArray, opacity: float) -> void:
	_hint = lines
	_hint_opacity = clampf(opacity, 0.0, 1.0)


## The hint being shown, a line at a time, for tests.
func get_hint() -> PackedStringArray:
	return _hint if _hint_opacity > 0.0 else PackedStringArray()


## The lines being shown, oldest first, for tests.
func get_messages() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for index in _messages.size():
		lines.append(_messages.text_at(index))
	return lines


## The key bound to [param action], as a player would read it off the keyboard.
##
## Read from the input map rather than written into the copy, so rebinding a key
## cannot leave the screen naming the old one.
static func key_label(action: StringName) -> String:
	if not InputMap.has_action(action):
		return ""
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return event_label(event)
	return ""


## The key or the mouse button bound to [param action], as a player would name it: a key as
## [method key_label] reads it, or which button. Nothing when neither is bound.
static func input_label(action: StringName) -> String:
	var key: String = key_label(action)
	if key != "" or not InputMap.has_action(action):
		return key
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			return event_label(event)
	return ""


## [param event], a key or a mouse button, as a player would name it; nothing for anything else.
static func event_label(event: InputEvent) -> String:
	var key: InputEventKey = event as InputEventKey
	if key == null:
		return GameSettings.describe_event(event) if event is InputEventMouseButton else ""
	var code: Key = key.keycode
	if key.physical_keycode != KEY_NONE:
		# What the player's own layout prints on that key. A headless process has no layout to
		# ask, and logged an error on every frame the HUD drew, so it reads the key as a US
		# keyboard would.
		code = (
			key.physical_keycode
			if DisplayServer.get_name() == "headless"
			else DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
		)
	return OS.get_keycode_string(code)


func _process(delta: float) -> void:
	_messages.tick(delta)
	_banner_left = maxf(0.0, _banner_left - delta)
	queue_redraw()


func _draw() -> void:
	var bottom: float = size.y - MARGIN.y
	var health_ink: Color = _ink_health_low if _ratio_of_health() <= 0.34 else _ink_health
	# Green while poison is in the blood, so the slow loss is read for what it is.
	if _combatant != null and _combatant.get_poison().is_poisoned():
		health_ink = _ink_poisoned
	# Cold blue while cursed, so a body taking harder blows knows why.
	if _combatant != null and _combatant.curse.is_cursed():
		health_ink = _ink_cursed
	# Orange while burning, over poison: it is the one to roll out of now.
	if _combatant != null and _combatant.get_burning().is_poisoned():
		health_ink = _ink_burning
	_draw_meter(
		Vector2(MARGIN.x, bottom - float(METER_HEIGHT) * 2.0 - 4.0), _ratio_of_health(), health_ink
	)
	_draw_meter(Vector2(MARGIN.x, bottom - float(METER_HEIGHT)), _ratio_of_stamina(), _ink_stamina)
	if mana != null and mana.get_capacity() > 0.0:
		_draw_meter(Vector2(MARGIN.x, bottom + 5.0), mana.get_ratio(), _ink_mana, MANA_HEIGHT)
	# Stood on the same line the meters end on, so the corner reads as one group.
	_draw_torch(Vector2(MARGIN.x + float(METER_WIDTH) + 14.0, bottom - 44.0))
	_draw_belt(Vector2(MARGIN.x + float(METER_WIDTH) + 46.0, bottom - BELT_BOX.y))
	var past_belt: float = float(GameSettings.BELT_SIZE) * (BELT_BOX.x + BELT_GAP)
	_draw_arrows(Vector2(MARGIN.x + float(METER_WIDTH) + 52.0 + past_belt, bottom - BELT_BOX.y))
	_draw_spell(Vector2(MARGIN.x + float(METER_WIDTH) + 52.0 + past_belt, bottom - BELT_BOX.y))
	_draw_depth_and_keys(Vector2(MARGIN.x, MARGIN.y))
	var prompt_top: float = size.y - PROMPT_BOTTOM
	_draw_progress(prompt_top + float(GlyphPainter.LINE_HEIGHT) + PROMPT_PAD.y * 4.0)
	_draw_prompt(prompt_top)
	_draw_messages(prompt_top - float(GlyphPainter.LINE_HEIGHT) - PROMPT_PAD.y * 4.0)
	_draw_banner()
	_draw_hint()


## The hint showing, each line centred under the top of the screen, on one dark plate framed so it
## reads as a lesson rather than as something the world said.
func _draw_hint() -> void:
	if _hint.is_empty() or _hint_opacity <= 0.0:
		return
	var line: float = float(GlyphPainter.LINE_HEIGHT)
	var widest: float = 0.0
	for text in _hint:
		widest = maxf(widest, float(PixelText.width_of(text)))
	var height: float = line * float(_hint.size() - 1) + float(GlyphPainter.CELL.y)
	var plate: Rect2 = Rect2(floorf((size.x - widest) * 0.5), HINT_TOP, widest, height).grow(
		PROMPT_PAD.x
	)
	draw_rect(plate, Color(_ink_frame, 0.82 * _hint_opacity), true)
	draw_rect(plate, Color(_ink_faint, _hint_opacity), false, 1.0)
	for index in _hint.size():
		var text: String = _hint[index]
		var left: float = floorf((size.x - float(PixelText.width_of(text))) * 0.5)
		_draw_marked(text, Vector2(left, HINT_TOP + line * float(index)), _hint_opacity)


## [param text] at [param at], with whatever is in square brackets, a key, in the light's colour.
func _draw_marked(text: String, at: Vector2, opacity: float) -> void:
	var pen: Vector2 = at
	var keyed: bool = false
	var piece: String = ""
	for letter in text + "\n":
		var ends: bool = (
			letter == "\n" or (letter == "[" and not keyed) or (keyed and letter == "]")
		)
		if not ends:
			piece += letter
			continue
		if keyed and letter == "]":
			piece += letter
		if piece != "":
			PixelText.draw(self, piece, pen, Color(_ink_lit if keyed else _ink_text, opacity))
			pen.x += float(piece.length() * GlyphPainter.ADVANCE)
		keyed = letter == "["
		piece = letter if keyed else ""


## The biome just arrived in, centred near the top, fading out over its last second.
func _draw_banner() -> void:
	if _banner_left <= 0.0 or _banner.is_empty():
		return
	var fade: float = clampf(_banner_left, 0.0, 1.0)
	var line: float = float(GlyphPainter.LINE_HEIGHT)
	var top: float = size.y * 0.2
	for index in _banner.size():
		var text: String = _banner[index]
		var ink: Color = _ink_text if index == 0 else GoldPile.LABEL_COLOUR
		ink.a *= fade
		var left: float = (size.x - float(PixelText.width_of(text))) * 0.5
		PixelText.draw(self, text, Vector2(left, top + line * 1.5 * float(index)).round(), ink)


## What the player is in the middle of, and a bar for how far through it they are.
func _draw_progress(top: float) -> void:
	if _progress_label == "":
		return
	var width: float = float(METER_WIDTH) * 2.0
	var left: float = floorf((size.x - width) * 0.5)
	PixelText.draw(
		self,
		_progress_label,
		Vector2(floorf((size.x - float(PixelText.width_of(_progress_label))) * 0.5), top),
		_ink_text
	)
	var bar: Rect2 = Rect2(left, top + float(GlyphPainter.LINE_HEIGHT), width, 6.0)
	draw_rect(bar.grow(2.0), _ink_frame, true)
	draw_rect(bar, _ink_empty, true)
	draw_rect(Rect2(bar.position, Vector2(floorf(width * _progress), bar.size.y)), _ink_lit, true)


## The key and what it does, centred low on the screen, on a dark plate so it
## reads over lit stone and over black alike.
func _draw_prompt(top: float) -> void:
	if _prompt == "":
		return

	var cap: float = float(PixelText.width_of(_prompt_key)) + PROMPT_PAD.x
	var gap: float = PROMPT_PAD.x
	var width: float = cap + gap + float(PixelText.width_of(_prompt))
	var left: float = floorf((size.x - width) * 0.5)
	var height: float = float(GlyphPainter.CELL.y)

	draw_rect(Rect2(left, top, width, height).grow(PROMPT_PAD.x), Color(_ink_frame, 0.82), true)
	if _prompt_key != "":
		var key_box: Rect2 = Rect2(left, top, cap, height).grow(2.0)
		draw_rect(key_box, _ink_faint, false, 2.0)
		PixelText.draw(self, _prompt_key, Vector2(left + PROMPT_PAD.x * 0.5, top), _ink_lit)
	PixelText.draw(self, _prompt, Vector2(left + cap + gap, top), _ink_text)


## What the world has just said, newest nearest the prompt, each fading out when
## its time is up.
func _draw_messages(bottom: float) -> void:
	var line: float = float(GlyphPainter.LINE_HEIGHT) + PROMPT_PAD.y * 2.0
	for index in _messages.size():
		var text: String = _messages.text_at(index)
		var opacity: float = _messages.opacity_at(index)
		var top: float = bottom - float(_messages.size() - 1 - index) * line
		var width: float = float(PixelText.width_of(text))
		var left: float = floorf((size.x - width) * 0.5)
		var plate: Rect2 = Rect2(left, top, width, float(GlyphPainter.CELL.y)).grow_individual(
			PROMPT_PAD.x, PROMPT_PAD.y, PROMPT_PAD.x, PROMPT_PAD.y
		)
		draw_rect(plate, Color(_ink_frame, 0.7 * opacity), true)
		PixelText.draw(self, text, Vector2(left, top), Color(_ink_text, opacity))


## One meter: a frame, what is left, and nothing written on it.
##
## No numbers. A bar is read in a glance during a fight and a number is not, and a
## player who wants to know exactly how hurt they are can want that.
func _draw_meter(at: Vector2, ratio: float, ink: Color, tall: int = METER_HEIGHT) -> void:
	var box: Rect2 = Rect2(at, Vector2(float(METER_WIDTH), float(tall)))
	draw_rect(box.grow(2.0), _ink_frame, true)
	draw_rect(box, _ink_empty, true)
	if ratio <= 0.0:
		return
	var filled: float = maxf(1.0, floorf(float(METER_WIDTH) * clampf(ratio, 0.0, 1.0)))
	draw_rect(Rect2(at, Vector2(filled, float(tall))), ink, true)


## The light the player is carrying, drawn from its own item icon, lit when it burns
## and dark when it does not; and nothing at all when there is no light equipped, as
## when a shield has the hand a torch would be in.
##
## Not a word saying "lit". The thing itself, going dark, which is the same cue the
## room gives.
func _draw_torch(at: Vector2) -> void:
	if _torch == null or _torch.carried_icon == &"":
		return
	var burning: bool = _torch.lit
	var icon: StringName = _torch.carried_icon
	if not ItemArt.draw(
		self,
		icon,
		Rect2(at, Vector2(ItemPainter.region_of(icon).size)),
		Color.WHITE if burning else Color(0.45, 0.45, 0.5, 1.0)
	):
		return
	# A torch shows its fire at the head; a lantern keeps its behind glass, and its icon
	# already shows it.
	if burning and _torch.carried_flame != &"":
		draw_rect(Rect2(at + Vector2(6.0, 2.0), Vector2(10.0, 6.0)), _ink_lit, true)


## The belt: each slot with what its key uses, how many are left, and the key above it. A
## slot with none left is drawn dark, like a torch that has gone out.
func _draw_belt(at: Vector2) -> void:
	var dry: Color = Color(0.45, 0.45, 0.5, 1.0)
	for index in GameSettings.BELT_SIZE:
		var box: Rect2 = Rect2(at + Vector2(float(index) * (BELT_BOX.x + BELT_GAP), 0.0), BELT_BOX)
		draw_rect(box, Color(0.0, 0.0, 0.0, 0.45), true)
		draw_rect(box, _ink_faint, false, 1.0)
		var kind: StringName = Settings.data.belt[index]
		if kind != &"":
			var count: int = _belt_counts[index] if index < _belt_counts.size() else 0
			BeltView.draw_slot(self, kind, count, box, _ink_text, dry)
		var key: String = key_label(GameSettings.BELT_KEYS[index])
		PixelText.draw(
			self,
			key,
			Vector2(
				box.get_center().x - float(PixelText.width_of(key)) * 0.5,
				box.position.y - float(GlyphPainter.LINE_HEIGHT)
			),
			_ink_faint
		)


## The arrows left, while a bow is in hand: a bundle's picture and how many, drawn dark at none,
## like a belt slot gone dry. A Ranger should not have to open the pack to count.
func _draw_arrows(at: Vector2) -> void:
	if arrows < 0:
		return
	var tint: Color = Color.WHITE if arrows > 0 else Color(0.45, 0.45, 0.5, 1.0)
	var icon: Rect2 = Rect2(at + Vector2(2.0, 2.0), Vector2(ItemPainter.region_of(&"arrows").size))
	ItemArt.draw(self, &"arrows", icon, tint)
	var count: String = str(arrows)
	PixelText.draw(
		self,
		count,
		Vector2(icon.end.x + 4.0, at.y + BELT_BOX.y - float(GlyphPainter.LINE_HEIGHT)),
		_ink_text if arrows > 0 else _ink_faint
	)


## The spell chosen from the focus in hand and its price, with the key that steps to the next.
func _draw_spell(at: Vector2) -> void:
	if spell.is_empty():
		return
	var key: String = key_label(&"spell_next")
	PixelText.draw(self, key, Vector2(at.x, at.y - float(GlyphPainter.LINE_HEIGHT)), _ink_faint)
	PixelText.draw(
		self, spell, Vector2(at.x, at.y + BELT_BOX.y - float(GlyphPainter.LINE_HEIGHT)), _ink_mana
	)


func _draw_depth_and_keys(at: Vector2) -> void:
	var depth: String = "floor %d" % _depth
	if biome_name != "":
		depth += "  %s" % biome_name.to_lower()
	var end: Vector2 = PixelText.draw(self, depth, at, _ink_text)
	# The purse on the same line: how much a death would take, in the gold's own
	# colour so it is found at a glance.
	PixelText.draw(self, "%d gold" % _gold, end + Vector2(24.0, 0.0), GoldPile.LABEL_COLOUR)
	if _keys.is_empty():
		return

	var pen: Vector2 = at + Vector2(0.0, float(GlyphPainter.LINE_HEIGHT))
	for key in _keys:
		FixtureArt.draw_in(self, &"key", Rect2(pen, Vector2(32.0, 20.0)))
		pen.x += 36.0


func _ratio_of_health() -> float:
	if _combatant == null:
		return 1.0
	return _combatant.get_health().get_ratio()


func _ratio_of_stamina() -> float:
	if _stamina == null:
		return 1.0
	return _stamina.get_ratio()
