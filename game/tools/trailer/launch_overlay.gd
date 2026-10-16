extends Control
## What the launch trailer lays over the picture (13 October 2026): a fade to and from black, a
## vignette, words that catch light letter by letter like embers and burn out the same way, a depth
## gauge for the descent, and the end card. All in the game's own painted font.
##
## It keeps its own time, at the speed the film runs, so the words do not slow when the game does.

const INK: Color = Color(0.95, 0.9, 0.8)
const FAINT: Color = Color(0.62, 0.57, 0.5)
const EMBER: Color = Color(1.0, 0.56, 0.18)
const HOT: Color = Color(1.0, 0.86, 0.55)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.85)
## The end card's date, in the torch's own colour.
const DATE_INK: Color = Color(0.98, 0.7, 0.32)
## How long after the one before each letter catches, how long it takes to show, and how long it
## glows before it cools to the ink, in seconds.
const STAGGER: float = 0.035
const KINDLE: float = 0.1
const COOL: float = 0.6
## The deepest floor the gauge shows.
const DEEPEST: int = 20

## How black the screen is, from nought to one.
var fade: float = 1.0:
	set(value):
		fade = clampf(value, 0.0, 1.0)
		queue_redraw()
## How dark the corners are, from nought to one.
var vignette: float = 0.55

## The gauge: how visible, the floor its mark is at (between floors while it moves), and what is
## written beside the mark.
var gauge_alpha: float = 0.0:
	set(value):
		gauge_alpha = clampf(value, 0.0, 1.0)
		queue_redraw()
var gauge_floor: float = 1.0:
	set(value):
		gauge_floor = value
		queue_redraw()
var gauge_label: String = ""

## The end card's lines, and whether it is up.
var title_lines: Array[String] = []

var _words: String = ""
var _words_scale: float = 3.0
var _words_top: float = 0.0
var _words_since: float = -1.0
var _burn_since: float = -1.0
var _label_since: float = 0.0
var _title_since: float = -1.0
var _title_burn: float = -1.0
var _vignette_texture: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func() -> void: size = get_viewport_rect().size)
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.0))
	gradient.set_color(1, Color(0.0, 0.0, 0.0, 1.0))
	gradient.add_point(0.55, Color(0.0, 0.0, 0.0, 0.0))
	var radial: GradientTexture2D = GradientTexture2D.new()
	radial.gradient = gradient
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1.08, 1.08)
	radial.width = 256
	radial.height = 144
	_vignette_texture = radial


func _process(delta: float) -> void:
	# The film's own time: the game may be slowed, and the words must not be.
	var real: float = delta / maxf(Engine.time_scale, 0.0001)
	for name: String in ["_words_since", "_burn_since", "_title_since", "_title_burn"]:
		if float(get(name)) >= 0.0:
			set(name, float(get(name)) + real)
	_label_since += real
	queue_redraw()


## Kindles [param words], [param scale] times the font's size, across the middle of the screen or
## with their top at [param top] when it is given.
func say(words: String, scale: float = 3.0, top: float = -1.0) -> void:
	_words = words
	_words_scale = scale
	_words_top = top
	_words_since = 0.0
	_burn_since = -1.0


## Burns out whatever words are up.
func burn() -> void:
	if _words_since >= 0.0:
		_burn_since = 0.0


## Writes [param label] beside the gauge's mark, a letter at a time.
func label(text: String) -> void:
	gauge_label = text
	_label_since = 0.0


## Puts the end card up, [param lines] kindling one after another.
func show_title(lines: Array[String]) -> void:
	title_lines = lines
	_title_since = 0.0
	_title_burn = -1.0


## Takes the end card down.
func burn_title() -> void:
	if _title_since >= 0.0:
		_title_burn = 0.0


func _draw() -> void:
	var view: Vector2 = size
	if vignette > 0.0:
		draw_texture_rect(
			_vignette_texture, Rect2(Vector2.ZERO, view), false, Color(1, 1, 1, vignette)
		)
	if fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(0, 0, 0, fade))
	if gauge_alpha > 0.0:
		_draw_gauge(view)
	if _words_since >= 0.0 and _words != "":
		var top: float = _words_top
		if top < 0.0:
			top = (view.y - 16.0 * _words_scale) * 0.5
		_kindle(_words, top, _words_scale, INK, _words_since, _burn_since)
	if _title_since >= 0.0:
		_draw_title(view)


## The gauge down the right edge: a floor a notch, the mark at the floor reached, and its name.
func _draw_gauge(view: Vector2) -> void:
	var x: float = view.x - 34.0
	var top: float = 92.0
	var bottom: float = view.y - 92.0
	var step: float = (bottom - top) / float(DEEPEST - 1)
	var line: Color = Color(FAINT, 0.55 * gauge_alpha)
	draw_rect(Rect2(x, top, 1.0, bottom - top), line)
	for floor in DEEPEST:
		var y: float = top + step * float(floor)
		var reached: bool = float(floor + 1) <= gauge_floor + 0.01
		var width: float = 7.0 if (floor + 1) % 5 == 0 else 4.0
		var tint: Color = Color(EMBER, 0.9 * gauge_alpha) if reached else line
		draw_rect(Rect2(x - width, y, width, 1.0), tint)
	var mark_y: float = top + step * (gauge_floor - 1.0)
	draw_rect(Rect2(x - 3.0, mark_y - 3.0, 7.0, 7.0), Color(EMBER, gauge_alpha))
	draw_rect(Rect2(x - 1.0, mark_y - 1.0, 3.0, 3.0), Color(HOT, gauge_alpha))
	var depth: String = "%02d" % roundi(gauge_floor)
	_write(
		depth,
		Vector2(x - 16.0 - PixelText.width_of(depth) * 2.0, mark_y - 16.0),
		2.0,
		Color(EMBER, gauge_alpha)
	)
	if gauge_label != "":
		var shown: int = clampi(int(_label_since / 0.03), 0, gauge_label.length())
		var text: String = gauge_label.substr(0, shown)
		var width: float = PixelText.width_of(gauge_label) * 2.0
		_write(text, Vector2(x - 16.0 - width, mark_y + 8.0), 2.0, Color(INK, gauge_alpha))


## The end card: the name, what the game is, the day it is out, and the chain it is built for.
func _draw_title(view: Vector2) -> void:
	var scales: Array[float] = [6.0, 2.0, 3.0, 2.0]
	var inks: Array[Color] = [INK, FAINT, DATE_INK, FAINT]
	var gaps: Array[float] = [0.0, 30.0, 34.0, 30.0]
	var height: float = 0.0
	for index in title_lines.size():
		height += gaps[index] + 16.0 * scales[index]
	var top: float = (view.y - height) * 0.5 - 6.0
	var since: float = _title_since
	for index in title_lines.size():
		top += gaps[index]
		var line: String = title_lines[index]
		var burn: float = _title_burn - 0.05 * float(index) if _title_burn >= 0.0 else -1.0
		_kindle(line, top, scales[index], inks[index], since, burn)
		if index == 0:
			var rule: float = float(PixelText.width_of(line)) * scales[0]
			var grown: float = clampf((since - 0.9) / 0.8, 0.0, 1.0)
			var gone: float = 1.0 - clampf(burn / 0.6, 0.0, 1.0) if burn >= 0.0 else 1.0
			if grown > 0.0:
				var across: float = rule * grown
				draw_rect(
					Rect2((view.x - across) * 0.5, top + 16.0 * scales[0] + 12.0, across, 2.0),
					Color(EMBER, 0.85 * gone)
				)
		top += 16.0 * scales[index]
		# The next line catches once this one has.
		since -= 0.55 if index == 0 else 0.45


## Writes [param line] centred with its top at [param top], each letter catching
## [constant STAGGER] seconds after the one before, [param since] seconds in; burning out from
## [param burn] seconds, when that is not negative.
func _kindle(line: String, top: float, scale: float, ink: Color, since: float, burn: float) -> void:
	var width: float = float(PixelText.width_of(line)) * scale
	var left: float = (size.x - width) * 0.5
	for index in line.length():
		var letter: String = line[index]
		if letter == " ":
			continue
		var lit: float = since - STAGGER * float(index)
		if lit <= 0.0:
			continue
		var shown: float = clampf(lit / KINDLE, 0.0, 1.0)
		var heat: float = 1.0 - clampf((lit - KINDLE * 0.5) / COOL, 0.0, 1.0)
		if burn >= 0.0:
			var out: float = burn - STAGGER * 0.6 * float(index)
			if out > 0.0:
				heat = maxf(
					heat,
					clampf(out / 0.12, 0.0, 1.0) * (1.0 - clampf((out - 0.12) / 0.3, 0.0, 1.0))
				)
				shown *= 1.0 - clampf((out - 0.08) / 0.32, 0.0, 1.0)
		if shown <= 0.0:
			continue
		var at: Vector2 = Vector2(left + float(index * GlyphPainter.ADVANCE) * scale, top)
		at.y += (1.0 - shown) * scale * 2.0
		var colour: Color = ink.lerp(HOT if heat > 0.6 else EMBER, heat)
		if heat > 0.05:
			for offset: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
				_glyph(letter, at + offset * scale, scale, Color(EMBER, 0.35 * heat * shown))
		_glyph(letter, at + Vector2(scale, scale), scale, Color(SHADOW, SHADOW.a * shown))
		_glyph(letter, at, scale, Color(colour, shown))


func _glyph(letter: String, at: Vector2, scale: float, tint: Color) -> void:
	draw_set_transform(at.round(), 0.0, Vector2(scale, scale))
	PixelText.draw(self, letter, Vector2.ZERO, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _write(line: String, at: Vector2, scale: float, ink: Color) -> void:
	for offset: Vector2 in [Vector2(scale, scale), Vector2.ZERO]:
		draw_set_transform((at + offset).round(), 0.0, Vector2(scale, scale))
		var tint: Color = Color(SHADOW, SHADOW.a * ink.a) if offset != Vector2.ZERO else ink
		PixelText.draw(self, line, Vector2.ZERO, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
