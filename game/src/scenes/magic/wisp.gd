class_name Wisp
extends Node2D
## A light thrown by Wisp Light: it flies ahead as far as the spell throws it, stops short of
## stone, and burns there for a while. Decision 0071.
##
## It is a light by the darkness rule and nothing more: a [Torch] in everything but its picture,
## registered with the darkness like any torch, so what it lights is seen and what lies beyond its
## reach stays dark. No spell shows what the dark hides; this one only lights it, as carrying a
## torch in would.

## Every wisp burning, for an instance's floor to show to those who see it.
const GROUP: StringName = &"wisps"

## How far short of stone a wisp stops, in pixels, so its light is on the near side of a wall.
const STONE_GAP: float = 12.0

## The light it gives off.
var light: Torch = null

## How much longer it burns, in seconds.
var seconds_left: float = 30.0

var _visual: Node2D = null


## Throws a wisp under [param parent] from [param from] along [param towards], as [param spell]
## says how far and how bright, stopping short of the first wall in the way.
static func throw(parent: Node, from: Vector2, towards: Vector2, spell: SpellDefinition) -> Wisp:
	var wisp: Wisp = Wisp.new()
	wisp.name = "Wisp"
	wisp.seconds_left = spell.light_seconds
	parent.add_child(wisp)
	var direction: Vector2 = towards.normalized() if towards.length() > 0.0 else Vector2.RIGHT
	wisp.global_position = wisp.landing(from, direction, spell.throw_reach)
	wisp.light = FireLight.kindle(wisp, spell.light_radius, spell.light_colour)
	return wisp


func _ready() -> void:
	add_to_group(GROUP)
	_visual = Node2D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_visual.draw.connect(func() -> void: FixtureArt.draw(_visual, &"lance_orb"))
	_visual.queue_redraw()


func _process(delta: float) -> void:
	seconds_left -= delta
	if seconds_left <= 0.0:
		queue_free()


## What it is drawn as: a glowing orb, the lamplighters' lance in flight.
func drawn_fixtures() -> Array[StringName]:
	return [&"lance_orb"]


## Where a wisp thrown from [param from] along [param direction] for [param reach] comes to rest:
## at its reach, or short of the first wall or shut door in the way.
func landing(from: Vector2, direction: Vector2, reach: float) -> Vector2:
	var to: Vector2 = from + direction * reach
	var controller: VisibilityController = VisibilityController.find(self)
	if controller == null:
		return to
	var nearest: float = reach
	var segments: PackedVector2Array = controller.get_segments()
	for index in range(0, segments.size() - 1, 2):
		var hit: Variant = Geometry2D.segment_intersects_segment(
			from, to, segments[index], segments[index + 1]
		)
		if hit != null:
			nearest = minf(nearest, from.distance_to(hit as Vector2) - STONE_GAP)
	return from + direction * maxf(0.0, nearest)
