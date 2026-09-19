extends SceneTree
## Extracts the game's locked palette from the approved pixel art references.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/art/extract_palette.gd
##
## Median cut, with each distinct colour weighted by the square root of how often
## it appears. Both obvious weightings are wrong for this art. Counting every pixel
## hands the whole palette to the near black that fills most of each image, and the
## colours that make the style recognisable, torch amber, blood red, heraldic gold,
## the cold blue of the portal, cover a few thousand pixels between them. Counting
## each distinct colour once goes wrong the other way: generated art is full of one
## off stray pixels, and they outvote the near black the whole style is built on
## until the darkest colour in the palette is a dull maroon. A square root lets the
## common colours lead without letting them take everything. A logarithm was tried
## and still left no black; an exponent of 0.65 spent a third of the palette on
## near duplicates of it.
##
## Only the top down pixel art is sampled. The cinematic extraction gate painting
## and the reliquary and eye pieces are mood art in a different medium, and the two
## jpg files are phone screenshots carrying compression noise.

const SIZE: int = 32
const STRIDE: int = 2
const OUTPUT: String = "res://assets/palette/descent.tres"
const SWATCH: String = "res://assets/palette/descent_swatch.png"

## Colours taken from one part of one reference, on top of the palette the whole
## collection produces.
##
## The general cut has no green in it at all, because green covers a few thousand
## pixels of one chamber and nothing else. That chamber is the alchemy lab, and its
## poison green is the Plague Warrens' whole identity, so it is sampled on its own
## and added. Kept to four colours: an accent is a ramp, not a second palette.
const ACCENT_SIZE: int = 4
const ACCENT_REFERENCE: String = "The Descent_ Four Dungeon Chambers.png"

## The alchemy lab, as a fraction of that reference: its top right quarter.
const ACCENT_REGION: Rect2 = Rect2(0.5, 0.0, 0.5, 0.5)

## How strongly a common colour outweighs a rare one. See the note above.
const WEIGHT_EXPONENT: float = 0.5

const REFERENCES: Array[String] = [
	"Torchlit Catacomb Descent.png",
	"Into the Torchlit Catacombs.png",
	"Torchlit Descent Through Shadowed Catacombs.png",
	"The Descent_ Four Dungeon Chambers.png",
	"The Descent_ Seven dark fantasy classes.png",
	"The Descent_ Shadowed Monster Bestiary.png",
	"The Descent_ Dark Fantasy Arsenal.png",
	"Six dark-fantasy armor sets.png",
	"Abyss Bridge Extraction Clash.png",
]


## One distinct colour and how much say it has in the cut.
class Entry:
	var colour: Vector3i
	var weight: float

	func _init(from: Vector3i, count: int) -> void:
		colour = from
		weight = pow(float(count), WEIGHT_EXPONENT)


func _initialize() -> void:
	var folder: String = ProjectSettings.globalize_path("res://").path_join("../art_reference")
	var counts: Dictionary = {}

	for name in REFERENCES:
		var image: Image = Image.load_from_file(folder.path_join(name))
		if image == null or image.is_empty():
			push_error("could not read %s" % name)
			quit(1)
			return
		_collect(image, counts)
		print("sampled %s, %d distinct colours so far" % [name, counts.size()])

	var palette: Palette = Palette.new()
	var colours: Array[Color] = []
	for colour in _median_cut(_entries(counts), SIZE):
		colours.append(colour)
	for colour in _accent(folder):
		colours.append(colour)
	colours.sort_custom(
		func(a: Color, b: Color) -> bool: return Palette.luminance(a) < Palette.luminance(b)
	)
	palette.colors = PackedColorArray(colours)

	var saved: Error = ResourceSaver.save(palette, OUTPUT)
	if saved != OK:
		push_error("could not save the palette: %d" % saved)
		quit(1)
		return

	_write_swatch(palette)
	for colour in palette.colors:
		print("  #%s  luminance %.2f" % [colour.to_html(false), Palette.luminance(colour)])
	print("palette of %d colours written to %s" % [palette.size(), OUTPUT])
	quit(0)


## Counted colours as entries, in an order that does not depend on which image was
## read first, so the same references always produce the same palette.
func _entries(counts: Dictionary) -> Array[Entry]:
	var entries: Array[Entry] = []
	for key: Vector3i in counts.keys():
		entries.append(Entry.new(key, counts[key]))
	entries.sort_custom(func(a: Entry, b: Entry) -> bool: return _key(a.colour) < _key(b.colour))
	return entries


## The poison ramp: the green pixels of the alchemy lab, cut to a few shades.
func _accent(folder: String) -> PackedColorArray:
	var image: Image = Image.load_from_file(folder.path_join(ACCENT_REFERENCE))
	if image == null or image.is_empty():
		push_error("could not read %s" % ACCENT_REFERENCE)
		return PackedColorArray()

	var region: Rect2i = Rect2i(
		Vector2i(
			int(ACCENT_REGION.position.x * float(image.get_width())),
			int(ACCENT_REGION.position.y * float(image.get_height()))
		),
		Vector2i(
			int(ACCENT_REGION.size.x * float(image.get_width())),
			int(ACCENT_REGION.size.y * float(image.get_height()))
		)
	)
	var counts: Dictionary = {}
	_collect(image.get_region(region), counts, true)
	print("sampled the alchemy lab, %d distinct greens" % counts.size())
	return _median_cut(_entries(counts), ACCENT_SIZE)


## Whether a pixel is one of the greens the accent is for: green clearly ahead of
## both other channels, and bright enough to be the liquid rather than its shadow.
func _is_poison(pixel: Color) -> bool:
	return pixel.g > pixel.r + 0.08 and pixel.g > pixel.b + 0.08 and pixel.g > 0.12


## Counts every colour, bucketed to five bits a channel.
##
## Five bits merges the anti aliasing steps generated art is full of, which would
## otherwise flood the cut with near duplicates of the same brown.
func _collect(image: Image, counts: Dictionary, poison_only: bool = false) -> void:
	image.convert(Image.FORMAT_RGBA8)
	for y in range(0, image.get_height(), STRIDE):
		for x in range(0, image.get_width(), STRIDE):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a < 0.5:
				continue
			if poison_only and not _is_poison(pixel):
				continue
			var key: Vector3i = Vector3i(pixel.r8 >> 3, pixel.g8 >> 3, pixel.b8 >> 3)
			counts[key] = counts.get(key, 0) + 1


func _median_cut(entries: Array[Entry], count: int) -> PackedColorArray:
	var boxes: Array = [entries]

	while boxes.size() < count:
		var index: int = _box_to_split(boxes)
		if index == -1:
			break
		var box: Array = boxes[index]
		var channel: int = _widest_channel(box)
		box.sort_custom(
			func(a: Entry, b: Entry) -> bool: return a.colour[channel] < b.colour[channel]
		)
		var middle: int = _weighted_middle(box)
		boxes[index] = box.slice(0, middle)
		boxes.append(box.slice(middle))

	var result: Array[Color] = []
	for box: Array in boxes:
		result.append(_average(box))
	result.sort_custom(
		func(a: Color, b: Color) -> bool: return Palette.luminance(a) < Palette.luminance(b)
	)
	return PackedColorArray(result)


## The box with the most weight spread over the widest range, or -1 if every box
## is down to a single colour.
func _box_to_split(boxes: Array) -> int:
	var best: int = -1
	var best_score: float = 0.0
	for index in boxes.size():
		var box: Array = boxes[index]
		if box.size() < 2:
			continue
		var score: float = _range_of(box, _widest_channel(box)) * _weight_of(box)
		if score > best_score:
			best_score = score
			best = index
	return best


## Where half the box's weight lies on each side. Never an empty half.
func _weighted_middle(box: Array) -> int:
	var half: float = _weight_of(box) * 0.5
	var running: float = 0.0
	for index in box.size():
		running += box[index].weight
		if running >= half:
			return clampi(index + 1, 1, box.size() - 1)
	return box.size() / 2


func _widest_channel(box: Array) -> int:
	var best: int = 0
	var best_range: int = -1
	for channel in 3:
		var spread: int = _range_of(box, channel)
		if spread > best_range:
			best_range = spread
			best = channel
	return best


func _range_of(box: Array, channel: int) -> int:
	var low: int = 99
	var high: int = -1
	for entry: Entry in box:
		low = mini(low, entry.colour[channel])
		high = maxi(high, entry.colour[channel])
	return high - low


func _weight_of(box: Array) -> float:
	var total: float = 0.0
	for entry: Entry in box:
		total += entry.weight
	return total


func _average(box: Array) -> Color:
	var total: Vector3 = Vector3.ZERO
	var weight: float = 0.0
	for entry: Entry in box:
		total += Vector3(entry.colour) * entry.weight
		weight += entry.weight
	total /= weight
	# Back from five bits to eight, landing in the middle of the bucket.
	return Color8(
		clampi(roundi(total.x * 8.0) + 4, 0, 255),
		clampi(roundi(total.y * 8.0) + 4, 0, 255),
		clampi(roundi(total.z * 8.0) + 4, 0, 255)
	)


func _key(colour: Vector3i) -> int:
	return (colour.x << 10) | (colour.y << 5) | colour.z


## A block per colour, darkest first, for looking at rather than for loading.
func _write_swatch(palette: Palette) -> void:
	var cell: int = 48
	var rows: int = ceili(float(palette.size()) / 8.0)
	var image: Image = Image.create(cell * 8, cell * rows, false, Image.FORMAT_RGBA8)
	for index in palette.size():
		var origin: Vector2i = Vector2i((index % 8) * cell, (index / 8) * cell)
		image.fill_rect(Rect2i(origin, Vector2i(cell, cell)), palette.colors[index])
	image.save_png(SWATCH)
