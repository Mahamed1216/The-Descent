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
## Drawn rather than built from controls, in the painted font and on the locked
## palette, so the interface is the same material as the floor behind it.

## How wide the two meters are, in pixels.
const METER_WIDTH: int = 124
const METER_HEIGHT: int = 10

## Where the meters sit, measured from the bottom left of the screen.
const MARGIN: Vector2 = Vector2(12.0, 16.0)

## Torn from the palette rather than picked: the interface is drawn in the same
## thirty six colours as everything else.
const PALETTE: String = "res://assets/palette/descent.tres"

var _combatant: Combatant = null
var _stamina: StaminaPool = null
var _torch: Torch = null
var _depth: int = 1
var _keys: Array = []

var _ink_frame: Color = Color.BLACK
var _ink_empty: Color = Color.BLACK
var _ink_health: Color = Color.BLACK
var _ink_health_low: Color = Color.BLACK
var _ink_stamina: Color = Color.BLACK
var _ink_text: Color = Color.BLACK
var _ink_faint: Color = Color.BLACK
var _ink_lit: Color = Color.BLACK


func _ready() -> void:
	var palette: Palette = load(PALETTE) as Palette
	_ink_frame = palette.darkest()
	_ink_empty = palette.nearest(Color("#25252f"))
	_ink_health = palette.nearest(Color("#ad522a"))
	_ink_health_low = palette.nearest(Color("#cb7e41"))
	_ink_stamina = palette.nearest(Color("#96834d"))
	_ink_text = palette.nearest(Color("#cfac8f"))
	_ink_faint = palette.nearest(Color("#5b565b"))
	_ink_lit = palette.nearest(Color("#e1a752"))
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


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var bottom: float = size.y - MARGIN.y
	_draw_meter(
		Vector2(MARGIN.x, bottom - float(METER_HEIGHT) * 2.0 - 4.0),
		_ratio_of_health(),
		_ink_health_low if _ratio_of_health() <= 0.34 else _ink_health
	)
	_draw_meter(Vector2(MARGIN.x, bottom - float(METER_HEIGHT)), _ratio_of_stamina(), _ink_stamina)
	# Stood on the same line the meters end on, so the corner reads as one group.
	_draw_torch(Vector2(MARGIN.x + float(METER_WIDTH) + 14.0, bottom - 44.0))
	_draw_depth_and_keys(Vector2(MARGIN.x, MARGIN.y))


## One meter: a frame, what is left, and nothing written on it.
##
## No numbers. A bar is read in a glance during a fight and a number is not, and a
## player who wants to know exactly how hurt they are can want that.
func _draw_meter(at: Vector2, ratio: float, ink: Color) -> void:
	var box: Rect2 = Rect2(at, Vector2(float(METER_WIDTH), float(METER_HEIGHT)))
	draw_rect(box.grow(2.0), _ink_frame, true)
	draw_rect(box, _ink_empty, true)
	if ratio <= 0.0:
		return
	var filled: float = maxf(1.0, floorf(float(METER_WIDTH) * clampf(ratio, 0.0, 1.0)))
	draw_rect(Rect2(at, Vector2(filled, float(METER_HEIGHT))), ink, true)


## The torch the player is carrying, drawn from the item icon it already has, lit
## when it burns and dark when it does not.
##
## Not a word saying "lit". The thing itself, going dark, which is the same cue the
## room gives.
func _draw_torch(at: Vector2) -> void:
	var burning: bool = _torch != null and _torch.lit
	if not ItemArt.draw(
		self,
		&"pitch_torch",
		Rect2(at, Vector2(ItemPainter.region_of(&"pitch_torch").size)),
		Color.WHITE if burning else Color(0.45, 0.45, 0.5, 1.0)
	):
		return
	if burning:
		draw_rect(Rect2(at + Vector2(6.0, 2.0), Vector2(10.0, 6.0)), _ink_lit, true)


func _draw_depth_and_keys(at: Vector2) -> void:
	PixelText.draw(self, "floor %d" % _depth, at, _ink_text)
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
