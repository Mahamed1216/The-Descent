class_name PropPlacement
extends Resource
## One prop placed in a room template.

## What stands here.
@export var definition: PropDefinition

## Where its anchor sits, in the room's local pixels.
@export var position: Vector2 = Vector2.ZERO

## Mirrored left to right, so a room's pair of statues can face each other.
@export var flip: bool = false


## The ground it blocks, in the room's local pixels. Empty when it blocks nothing.
func footprint() -> Rect2:
	if definition == null or not definition.blocks_movement():
		return Rect2()
	var local: Rect2 = definition.footprint
	if flip:
		local.position.x = -local.end.x
	return Rect2(position + local.position, local.size)


## Where its painted region is drawn, in the room's local pixels: centred on the
## anchor, with its bottom edge on it. Mirroring leaves it in place, because every
## region is an even number of pixels wide.
func art_rect() -> Rect2:
	if definition == null:
		return Rect2()
	var size: Vector2 = Vector2(PropPainter.region_of(definition.id).size)
	return Rect2(position + Vector2(-size.x * 0.5, -size.y), size)
