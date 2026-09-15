class_name RoomSide
extends RefCounted
## The four sides of a room cell, as a bitmask.
##
## A room's connections are stored as one integer rather than a list, because
## almost every question the generator asks is a set question: does this
## template allow the sides this cell needs, how many doors does it have, which
## side faces that neighbour.
##
## The enum names the four bits; the functions take and return plain integers,
## because a mask of several sides is not a single enum value and pretending
## otherwise only produces casts at every call site.
##
## Screen space convention matches Godot 2D: north is negative Y.

enum Side { NORTH = 1, EAST = 2, SOUTH = 4, WEST = 8 }

## No side at all.
const NONE: int = 0

## Every side set at once.
const ALL: int = 15

## Sides in a fixed order. Iteration order must not depend on a dictionary or a
## hash, or floor generation would stop being reproducible.
const ORDER: Array[int] = [Side.NORTH, Side.EAST, Side.SOUTH, Side.WEST]

## Names matching [constant ORDER], for logs and test failure messages.
const NAMES: Array[String] = ["north", "east", "south", "west"]


## Grid step taken by moving through [param side].
static func offset(side: int) -> Vector2i:
	match side:
		Side.NORTH:
			return Vector2i(0, -1)
		Side.EAST:
			return Vector2i(1, 0)
		Side.SOUTH:
			return Vector2i(0, 1)
		_:
			return Vector2i(-1, 0)


## The side a neighbour presents back. A door is one opening seen from two
## rooms, so both must agree.
static func opposite(side: int) -> int:
	match side:
		Side.NORTH:
			return Side.SOUTH
		Side.EAST:
			return Side.WEST
		Side.SOUTH:
			return Side.NORTH
		_:
			return Side.EAST


## The side leading from [param from] to the adjacent cell [param to], or
## [constant NONE] when the cells are not orthogonally adjacent.
static func between(from: Vector2i, to: Vector2i) -> int:
	for side in ORDER:
		if from + offset(side) == to:
			return side
	return NONE


## Whether [param mask] includes [param side].
static func has(mask: int, side: int) -> bool:
	return (mask & side) != 0


## How many sides [param mask] sets.
static func count(mask: int) -> int:
	var total: int = 0
	for side in ORDER:
		if has(mask, side):
			total += 1
	return total


## The sides set in [param mask], in [constant ORDER].
static func to_array(mask: int) -> Array[int]:
	var sides: Array[int] = []
	for side in ORDER:
		if has(mask, side):
			sides.append(side)
	return sides


## Readable form for logs and test failures.
static func to_string_mask(mask: int) -> String:
	var names: PackedStringArray = PackedStringArray()
	for index in ORDER.size():
		if has(mask, ORDER[index]):
			names.append(NAMES[index])
	return "none" if names.is_empty() else "|".join(names)
