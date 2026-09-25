class_name LabelStack
extends RefCounted
## Moves name labels apart so that none of them covers another.
##
## A body that drops three things scatters them a tile apart, and a label is wider
## than a tile: left where they want to be, the three names print over each other
## and none of them can be read, which is the problem the labels were added to
## solve. So each label that would overlap one already placed is lifted clear of it,
## the way the old isometric games stacked the names of a pile of loot.
##
## Placed from the bottom of the screen up, so the label lowest on screen stays
## where it is and everything that collides with it climbs.

## Space left between two labels, in pixels.
const GAP: float = 2.0

## How many times one label may be lifted before it is left where it is. Far more
## than any floor needs; it only exists so the loop is certain to end.
const MAX_LIFTS: int = 64


## Where each of [param wanted] should be drawn, in the same order.
##
## [param obstacles] are kept clear as if they were labels already placed, and are
## not returned: the player's own body, so a pile of names round their feet climbs
## above their head instead of covering them in the middle of a fight.
static func arrange(wanted: Array[Rect2], obstacles: Array[Rect2] = []) -> Array[Rect2]:
	var order: Array[int] = []
	for index in wanted.size():
		order.append(index)
	# Lowest first. Ties go to the one given first, so the result does not depend
	# on how the sort treats equal keys.
	order.sort_custom(
		func(a: int, b: int) -> bool:
			if not is_equal_approx(wanted[a].end.y, wanted[b].end.y):
				return wanted[a].end.y > wanted[b].end.y
			return a < b
	)

	var placed: Array[Rect2] = obstacles.duplicate()
	var result: Array[Rect2] = []
	result.resize(wanted.size())
	for index in order:
		var rect: Rect2 = wanted[index]
		for _lift in MAX_LIFTS:
			var blocker: int = _first_overlap(rect, placed)
			if blocker < 0:
				break
			rect.position.y = placed[blocker].position.y - rect.size.y - GAP
		placed.append(rect)
		result[index] = rect
	return result


static func _first_overlap(rect: Rect2, placed: Array[Rect2]) -> int:
	for index in placed.size():
		if rect.grow(GAP * 0.5).intersects(placed[index].grow(GAP * 0.5)):
			return index
	return -1
