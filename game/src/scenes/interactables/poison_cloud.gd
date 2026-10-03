class_name PoisonCloud
extends Area2D
## A cloud of the warrens' foul air: breathed out by a vent or burst from a carrier, it
## hangs where it was released, lays a dose of poison in anything standing in it every
## half second, thins away and is gone.
##
## Drawn over the floor where it hangs, so its reach can be seen and walked round. Lying
## flat, it is blacked out with the floor wherever the player cannot see, so a cloud in an
## unlit room is breathed rather than seen, like a trap.

## How often a cloud lays a dose in what stands in it, in seconds.
const PULSE: float = 0.5

## How long a cloud takes to thin away at the end of its life, in seconds.
const FADE: float = 1.0

## How much of the floor a cloud hides at its thickest: some, so a trap under it still reads.
const OPACITY: float = 0.8

## How far the cloud reaches, in pixels.
@export_range(8.0, 400.0, 1.0) var radius: float = 80.0

## How long it hangs before it is gone, in seconds.
@export_range(0.5, 60.0, 0.5) var lifetime: float = 5.0

## The poison it lays each second in whatever stands in it.
@export_range(0.0, 100.0, 0.5) var dose_per_second: float = 5.0

var _age: float = 0.0
var _since_pulse: float = 0.0
var _visual: Node2D = null


## Releases a cloud under [param parent] at [param at], [param reach] pixels across its
## middle, hanging [param seconds] and laying [param dose] a second.
static func release(
	parent: Node, at: Vector2, reach: float, seconds: float, dose: float
) -> PoisonCloud:
	var cloud: PoisonCloud = PoisonCloud.new()
	cloud.radius = reach
	cloud.lifetime = seconds
	cloud.dose_per_second = dose
	parent.add_child(cloud)
	cloud.global_position = at
	return cloud


func _ready() -> void:
	name = "PoisonCloud"
	z_index = FloorTiles.LYING_Z
	collision_layer = 0
	collision_mask = 6
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	add_child(shape)
	_visual = Node2D.new()
	_visual.name = "Visual"
	_visual.draw.connect(_draw_visual)
	add_child(_visual)


func _physics_process(delta: float) -> void:
	_age += delta
	_since_pulse += delta
	if _since_pulse >= PULSE:
		_since_pulse -= PULSE
		for body in get_overlapping_bodies():
			if body.has_method("get_combatant"):
				var combat: Combatant = body.call("get_combatant")
				if combat != null:
					combat.take_poison(dose_per_second * PULSE)
	var left: float = lifetime - _age
	if left <= 0.0:
		queue_free()
		return
	var thinned: float = clampf(left / FADE, 0.0, 1.0) * OPACITY
	if not is_equal_approx(_visual.modulate.a, thinned):
		_visual.modulate.a = thinned
		_visual.queue_redraw()


## Whether [param point], on the plane, is in the cloud.
func reaches(point: Vector2) -> bool:
	return global_position.distance_to(point) <= radius


func _draw_visual() -> void:
	FixtureArt.draw_in(_visual, &"gas_cloud", Rect2(-radius, -radius, radius * 2.0, radius * 2.0))
