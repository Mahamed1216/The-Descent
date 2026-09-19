class_name Palette
extends Resource
## The locked set of colours every shipped pixel is drawn from.
##
## `ART_DIRECTION.md` asks for one consistent look across sprites, tiles, effects
## and interface. A fixed palette is what makes that enforceable rather than a
## matter of taste: every painter draws with these colours, the sprite cleanup
## pipeline snaps generated art onto them, and a check fails the build if any
## asset uses a colour that is not here.
##
## Extracted from `art_reference/` by `tools/art/extract_palette.gd` rather than
## picked by hand, so the palette is traceable to the approved references.

## Every colour, ordered darkest first.
@export var colors: PackedColorArray = PackedColorArray()


func size() -> int:
	return colors.size()


## The palette colour closest to [param color].
##
## Measured with weights that follow how bright each channel looks to the eye
## rather than plain RGB distance. Plain distance treats a step in blue the same
## as a step in green, which snaps skin and bone towards the wrong family.
func nearest(color: Color) -> Color:
	return colors[nearest_index(color)] if not colors.is_empty() else color


func nearest_index(color: Color) -> int:
	var best: int = 0
	var best_distance: float = INF
	for index in colors.size():
		var distance: float = perceptual_distance(color, colors[index])
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


## The darkest colour, used for outlines.
func darkest() -> Color:
	return colors[0] if not colors.is_empty() else Color.BLACK


## The brightest colour.
func brightest() -> Color:
	return colors[colors.size() - 1] if not colors.is_empty() else Color.WHITE


## Whether [param color] is exactly one of the palette colours, within the
## precision an 8 bit image can hold.
func contains(color: Color) -> bool:
	for entry in colors:
		if (
			absi(entry.r8 - color.r8) <= 1
			and absi(entry.g8 - color.g8) <= 1
			and absi(entry.b8 - color.b8) <= 1
		):
			return true
	return false


## Weighted squared distance between two colours.
static func perceptual_distance(a: Color, b: Color) -> float:
	var dr: float = a.r - b.r
	var dg: float = a.g - b.g
	var db: float = a.b - b.b
	return dr * dr * 0.30 + dg * dg * 0.59 + db * db * 0.11


## Perceived brightness, for ordering and for picking a shade within a family.
static func luminance(color: Color) -> float:
	return color.r * 0.2126 + color.g * 0.7152 + color.b * 0.0722
