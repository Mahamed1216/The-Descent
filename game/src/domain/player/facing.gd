class_name Facing
extends RefCounted
## Eight direction facing for a top down actor.
##
## Facing is deliberately separate from velocity. An actor that is blocking,
## aiming a bow or backing away through a doorway keeps facing a threat while
## moving the other way, and Phase 4 combat needs that separation to exist
## already.
##
## Screen space convention: +X is east, +Y is south, matching Godot 2D.

enum Direction {
	EAST,
	SOUTH_EAST,
	SOUTH,
	SOUTH_WEST,
	WEST,
	NORTH_WEST,
	NORTH,
	NORTH_EAST,
}

## Radians covered by one of the eight sectors.
const SECTOR: float = TAU / 8.0

## Input shorter than this is treated as no input at all, so a stick resting
## slightly off centre does not spin the character.
const DEAD_ZONE: float = 0.2


## Converts a direction vector to the nearest of the eight facings.
## Returns [param fallback] when the vector is inside the dead zone.
static func from_vector(direction: Vector2, fallback: Direction) -> Direction:
	if direction.length() < DEAD_ZONE:
		return fallback
	var sector: int = int(roundf(direction.angle() / SECTOR))
	return (sector % 8 + 8) % 8 as Direction


## Converts a direction vector to a facing, but holds [param current] until the
## input swings clearly out of the sector it is already in.
##
## A plain nearest-sector lookup flips every frame when input sits exactly on a
## boundary, which makes the sprite jitter between two diagonals. The switch
## only happens once the input is more than half a sector plus
## [param margin_sectors] away from the direction currently faced.
static func from_vector_stable(
	direction: Vector2, current: Direction, margin_sectors: float = 0.15
) -> Direction:
	if direction.length() < DEAD_ZONE:
		return current
	var offset: float = absf(angle_difference(direction.angle(), to_vector(current).angle()))
	if offset <= (0.5 + margin_sectors) * SECTOR:
		return current
	return from_vector(direction, current)


## Unit vector pointing along [param facing].
static func to_vector(facing: Direction) -> Vector2:
	return Vector2.RIGHT.rotated(int(facing) * SECTOR)


## Shortest distance between two facings, counted in sectors, from 0 to 4.
static func sector_distance(a: Direction, b: Direction) -> float:
	var raw: int = absi(int(a) - int(b))
	return float(mini(raw, 8 - raw))


## Whether a facing points along a screen axis rather than a diagonal.
static func is_cardinal(facing: Direction) -> bool:
	return int(facing) % 2 == 0
