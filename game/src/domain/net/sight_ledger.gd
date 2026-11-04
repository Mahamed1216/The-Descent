class_name SightLedger
extends RefCounted
## What one player has been shown of an instance, and what to show them next (decision 0053).
##
## The instance server keeps one of these for each player, and nothing reaches that player's
## machine except what this says: a client is a window onto its player's sight, not a copy of
## the floor with the dark painted over it. A modified client therefore has nothing hidden to
## reveal.
##
## Sight is the game's own: a [VisionField] for line of sight and light, exactly as the floor
## works it out offline, and an [ExploredMap] for what has been seen. So:
## - **Ground** is shown a tile at a time, once that tile has been seen: lit, or within eyes
##   that need no light. A wall is shown with the ground beside it, since a wall is seen by
##   looking at it from the room it faces. A dark room across a doorway shows nothing.
## - **Lasting things**, which stay where they are (doors, furniture, the floor's lights), are
##   shown once seen and remembered after. A door is told again only when it is seen again, so
##   one shut far away while nobody looked is still remembered open.
## - **Passing things**, which move (other players and the lights they carry, creatures), are
##   shown only while they are seen, and taken away the moment they are not. A creature that dies
##   becomes a lasting thing, its body remembered where it fell.
## - **Eyes in the dark** (decision 0055) are shown under the offline rule for a glint: only of a
##   creature that has noticed something, near, in line of sight, and only while its body is not
##   seen. Where its eyes are, and nothing more.

## The kinds of thing a feed tells of.
const DELVER: StringName = &"delver"
const GLOW: StringName = &"glow"
const DOOR: StringName = &"door"
const LIGHT: StringName = &"light"
const PROP: StringName = &"prop"
## And, from milestone 11d (decision 0055): creatures, and the eyes of one in the dark; urns and
## chests; gold, items and keys lying on the floor; the gate out and the stairs down; traps; and
## what a fallen delver left.
const CREATURE: StringName = &"creature"
const EYES: StringName = &"eyes"
const CONTAINER: StringName = &"container"
const GOLD: StringName = &"gold"
const ITEM: StringName = &"item"
const KEY: StringName = &"key"
const EXIT: StringName = &"exit"
const STAIRS: StringName = &"stairs"
const TRAP: StringName = &"trap"
const REMAINS: StringName = &"remains"
## And, from decision 0070: arrows and bolts in flight, passing things seen only while they are.
const BOLT: StringName = &"bolt"
## And, from decision 0071: a wisp of light thrown by a spell, seen by what it lights, as a lamp is,
## while it burns.
const WISP: StringName = &"wisp"

## How near a creature's eyes are seen in the dark, as offline; see `enemy_visual.gd`.
const GLINT_RANGE: float = 384.0

## How far the viewer must move before what they remember takes in what they see again, in
## pixels: half a tile, as the floor offline does it.
const MEMORY_STEP: float = 16.0

## Where, as shares of a light's reach, a light is looked for: a lamp is seen when anything it
## lights is seen, not only its flame.
const LIGHT_RINGS: Array[float] = [0.0, 0.45, 0.85]
const LIGHT_SPOKES: int = 8

## The tiles beside a tile, for walls seen from the ground beside them.
const NEIGHBOURS: Array[Vector2i] = [
	Vector2i(-1, -1),
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
	Vector2i(-1, 1),
	Vector2i(0, 1),
	Vector2i(1, 1),
]


## Something on the floor that can be seen.
class Thing:
	extends RefCounted

	## Unique within the instance.
	var id: int = 0
	## One of the kinds above.
	var kind: StringName = &""
	## Where to look for it: it is seen when any of these is.
	var points: PackedVector2Array = PackedVector2Array()
	## A light, for something seen by what it lights rather than where it stands.
	var light: LightSource = null
	## Whether it stays where it is, so is remembered once seen.
	var lasting: bool = false
	## What a player who sees it is told about it.
	var state: Dictionary = {}
	## How near the viewer must be to see it at all, in pixels, or nought for any distance: a
	## creature that is a shadow until it is close.
	var near: float = 0.0
	## For eyes, the creature whose they are, and whether it has noticed something.
	var of: Thing = null
	var alert: bool = false

	func _init(thing_id: int = 0, thing_kind: StringName = &"", is_lasting: bool = false) -> void:
		id = thing_id
		kind = thing_kind
		lasting = is_lasting


## What changed for this viewer since they were last told.
class News:
	extends RefCounted

	## Tiles first seen, as x, y pairs, and what each is ([enum GroundGrid.Kind]).
	var tiles: PackedInt32Array = PackedInt32Array()
	var kinds: PackedByteArray = PackedByteArray()
	## Things seen for the first time, or seen again, in full: {"id", "kind", "state"}.
	var appeared: Array[Dictionary] = []
	## Things still in sight whose state changed, and every passing thing in sight.
	var changed: Array[Dictionary] = []
	## Passing things no longer in sight.
	var vanished: PackedInt32Array = PackedInt32Array()

	func is_empty() -> bool:
		return (
			tiles.is_empty() and appeared.is_empty() and changed.is_empty() and vanished.is_empty()
		)


## The viewer's sight, the game's own.
## What a look is taken with, gathered beforehand, so that the look itself touches nothing but
## what it was handed and its own ledger, and can be taken on any thread (decision 0059).
class Glance:
	extends RefCounted

	var origin: Vector2 = Vector2.ZERO
	var profile: VisionProfile = null
	var segments: PackedVector2Array = PackedVector2Array()
	var lights: Array[LightSource] = []
	var walls_version: int = -1
	var ground: GroundGrid = null
	var things: Array[Thing] = []
	var remember: bool = false


var field: VisionField = VisionField.new()
## What the viewer has seen of the ground.
var explored: ExploredMap = ExploredMap.new()

## Every tile already told.
var _told_tiles: Dictionary = {}
## How far into [member explored]'s cells the ground has been told.
var _explored_told: int = 0
## Each thing told, by id, with its state as last told: passing things only while in sight.
var _told: Dictionary = {}
var _remembered_at: Vector2 = Vector2(INF, INF)
var _walls_version: int = -1


## Looks again from [param origin] with [param profile], among [param segments] that block
## sight and [param lights] that reveal, on [param ground], at [param things]. Answers what the
## viewer must be told now.
##
## [param walls_version] says whether the walls are those of the last look; see
## [method VisionField.update]. [param remember] asks for what is seen to be taken into memory
## even though the viewer has not stepped and no wall has changed: lights move with the players
## carrying them, so the server asks now and then.
func look(
	origin: Vector2,
	profile: VisionProfile,
	segments: PackedVector2Array,
	lights: Array[LightSource],
	walls_version: int,
	ground: GroundGrid,
	things: Array[Thing],
	remember: bool = false
) -> News:
	var walls_changed: bool = walls_version != _walls_version
	_walls_version = walls_version
	field.update(origin, profile, segments, lights, [], walls_version)
	var news: News = News.new()
	# Taken in after a step, as offline, or once a door or a light may have changed what is lit:
	# asking about every unlit cell in sight on every look would cost more than everything else.
	if remember or walls_changed or origin.distance_to(_remembered_at) >= MEMORY_STEP:
		explored.mark_polygon(field.get_polygon(), field.is_point_revealed)
		_remembered_at = origin
	_tell_ground(ground, news)
	_tell_things(things, news)
	return news


## Looks again with what [param sight] gathered: see [method look].
func look_with(sight: Glance) -> News:
	return look(
		sight.origin,
		sight.profile,
		sight.segments,
		sight.lights,
		sight.walls_version,
		sight.ground,
		sight.things,
		sight.remember
	)


## Whether [param thing] is in sight now.
func sees(thing: Thing) -> bool:
	if thing.kind == EYES:
		return _sees_eyes(thing)
	if thing.near > 0.0 and not _is_within(thing.points, thing.near):
		return false
	if thing.light != null:
		return thing.light.enabled and field.is_any_point_visible(_lit_points(thing.light))
	return field.is_any_point_visible(thing.points)


## Whether the eyes [param thing] are seen glinting: only those of a creature that has noticed
## something, near, in line of sight, and never while its body is seen, as offline.
func _sees_eyes(thing: Thing) -> bool:
	if not thing.alert or thing.of == null or thing.points.is_empty():
		return false
	var at: Vector2 = thing.points[0]
	if field.get_origin().distance_to(at) > GLINT_RANGE or not field.has_line_of_sight_to(at):
		return false
	return not sees(thing.of)


func _is_within(points: PackedVector2Array, reach: float) -> bool:
	return not points.is_empty() and field.get_origin().distance_to(points[0]) <= reach


## Whether [param id] has been told and, for a passing thing, is still in sight.
func knows(id: int) -> bool:
	return _told.has(id)


## How many tiles have been told.
func told_tile_count() -> int:
	return _told_tiles.size()


## Forgets [param id], as when it leaves the instance: a passing thing in sight is told gone.
func forget(id: int, news: News) -> void:
	if _told.erase(id):
		news.vanished.append(id)


func _tell_ground(ground: GroundGrid, news: News) -> void:
	var cells: Array[Vector2i] = explored.cells_since(_explored_told)
	_explored_told += cells.size()
	for cell in cells:
		_tell_tile(cell, ground, news)
		for step in NEIGHBOURS:
			if ground.kind_at(cell + step) == GroundGrid.Kind.WALL:
				_tell_tile(cell + step, ground, news)


func _tell_tile(tile: Vector2i, ground: GroundGrid, news: News) -> void:
	if _told_tiles.has(tile):
		return
	var kind: int = ground.kind_at(tile)
	if kind == GroundGrid.Kind.NONE:
		return
	_told_tiles[tile] = true
	news.tiles.append_array([tile.x, tile.y])
	news.kinds.append(kind)


func _tell_things(things: Array[Thing], news: News) -> void:
	var origin: Vector2 = field.get_origin()
	var bound: float = field.sight_bound()
	for thing in things:
		var told: bool = _told.has(thing.id)
		# A lasting thing told, and no different since: whether it is seen now, nothing is to be
		# said of it, so it is not looked for. Most of what is near a viewer is such furniture.
		if told and thing.lasting and _told[thing.id] == thing.state:
			continue
		# Nothing further than the viewer could see is seen: asked first, since a floor holds far
		# more than any one viewer is near, and measuring is cheap where seeing is not.
		var seen: bool = _within(thing, origin, bound) and sees(thing)
		if seen and not told:
			news.appeared.append(_said(thing))
			_told[thing.id] = thing.state.duplicate(true)
		elif seen and (not thing.lasting or _told[thing.id] != thing.state):
			news.changed.append(_said(thing))
			_told[thing.id] = thing.state.duplicate(true)
		elif not seen and told and not thing.lasting:
			_told.erase(thing.id)
			news.vanished.append(thing.id)


## Whether any of [param thing] is no further than [param bound] from [param origin]: for a light,
## anything it lights.
static func _within(thing: Thing, origin: Vector2, bound: float) -> bool:
	if thing.light != null:
		return thing.light.position.distance_to(origin) <= bound + thing.light.radius
	for point in thing.points:
		if point.distance_to(origin) <= bound:
			return true
	return false


static func _said(thing: Thing) -> Dictionary:
	return {
		"id": thing.id,
		"kind": thing.kind,
		"lasting": thing.lasting,
		"state": thing.state.duplicate(true),
	}


## Where to look for [param light]: its flame, and rings about it within its reach.
static func _lit_points(light: LightSource) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for ring in LIGHT_RINGS:
		if ring <= 0.0:
			points.append(light.position)
			continue
		for spoke in LIGHT_SPOKES:
			var angle: float = TAU * float(spoke) / float(LIGHT_SPOKES)
			points.append(light.position + Vector2.from_angle(angle) * light.radius * ring)
	return points
