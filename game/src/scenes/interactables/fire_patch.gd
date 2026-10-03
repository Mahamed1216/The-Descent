class_name FirePatch
extends Area2D
## Fire left burning on the floor: where a drake's breath washed over the stone, or an ember
## burst. It burns for a few seconds, setting alight whatever stands in it, lights the dark
## round it while it does, and dies down.
##
## Fire is light, so a patch lights its room as long as it burns and no longer: the breath
## that just missed a delver shows them the room they are standing in, and whoever else is in
## it.

## How often it catches what stands in it, in seconds, and how long it takes to die down at
## the end of its life.
const CATCH: float = 0.5
const FADE: float = 1.0

## How far its light reaches at its height, in pixels.
const LIGHT_REACH: float = 170.0

## How far it spreads, how long it burns and the burning it sets each time it catches.
@export_range(8.0, 400.0, 1.0) var radius: float = 56.0
@export_range(0.5, 60.0, 0.5) var lifetime: float = 4.0
@export_range(0.0, 100.0, 0.5) var burn_dose: float = 6.0

var _age: float = 0.0
var _since_catch: float = 0.0
var _visual: Node2D = null
var _light: Torch = null


## Leaves fire burning under [param parent] at [param at], [param reach] pixels across its
## middle, for [param seconds], setting [param dose] alight each time it catches.
static func kindle(
	parent: Node, at: Vector2, reach: float, seconds: float, dose: float
) -> FirePatch:
	var patch: FirePatch = FirePatch.new()
	patch.radius = reach
	patch.lifetime = seconds
	patch.burn_dose = dose
	var host: Node2D = parent as Node2D
	patch.position = at if host == null else host.to_local(at)
	# Deferred: fire is often left from inside a physics step, a bolt striking or a breath
	# landing, when nothing may be added to it.
	parent.add_child.call_deferred(patch)
	return patch


func _ready() -> void:
	name = "FirePatch"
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
	_light = FireLight.kindle(self, LIGHT_REACH)


func _physics_process(delta: float) -> void:
	_age += delta
	_since_catch += delta
	if _since_catch >= CATCH:
		_since_catch -= CATCH
		for body in get_overlapping_bodies():
			if body.has_method(&"get_combatant"):
				var combat: Combatant = body.call(&"get_combatant")
				if combat != null:
					combat.take_fire(burn_dose)
	var left: float = lifetime - _age
	if left <= 0.0:
		queue_free()
		return
	# Dying down: its light shrinks with it.
	var burning: float = clampf(left / FADE, 0.0, 1.0)
	_light.radius = maxf(8.0, LIGHT_REACH * burning)


## Whether [param point], on the plane, is in the fire.
func reaches(point: Vector2) -> bool:
	return global_position.distance_to(point) <= radius


## The light it gives off.
func get_light() -> Torch:
	return _light


func _draw_visual() -> void:
	FixtureArt.draw_in(_visual, &"fire_patch", Rect2(-radius, -radius, radius * 2.0, radius * 2.0))
