class_name WallGeometry
extends RefCounted
## Builds the three things a wall has to be, from one description.
##
## A wall must block movement, block engine light, and block the visibility
## sweep. Those are three different systems, and if each is authored separately
## they drift: a wall you can see past but not walk through, or one that stops
## light while the sweep runs straight on.
##
## Everything here derives from the same [Rect2] list, so the collision shape,
## the light occluder and the occlusion segments cannot disagree.

## Physics layer for solid world geometry, matching the project layer names.
const WORLD_LAYER: int = 1


## Builds walls under [param parent] and registers them with
## [param controller]. Returns the body holding the collision shapes.
static func build(
	parent: Node2D, rects: Array[Rect2], controller: VisibilityController
) -> StaticBody2D:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Walls"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	parent.add_child(body)

	var segments: PackedVector2Array = Occlusion.rects_to_segments(rects)
	for rect in rects:
		_add_collision(body, rect)
		_add_light_occluder(parent, rect)

	if controller != null:
		# The rectangles too, so the screen can draw a wall rather than black it out.
		# A copy, so a caller reusing its list cannot change what was registered.
		controller.set_blocker(body, segments, rects.duplicate())
	return body


## Occlusion segments for a set of rectangles, without building any nodes. Used by
## doors and by tests.
static func segments_for(rects: Array[Rect2]) -> PackedVector2Array:
	return Occlusion.rects_to_segments(rects)


## Builds a [LightOccluder2D] for [param rect], so engine lights cast shadows
## from the same geometry the sweep uses.
##
## Culled so only the edges facing away from a light cast shadow. Light therefore
## falls on the wall itself and stops at its far side. With culling off, every
## pixel inside the rectangle is in shadow, and a wall painted inside its own
## rectangle renders black even with a torch beside it.
##
## Measured rather than assumed, because the engine's winding names are easy to
## get backwards: with a light hard against one wall of a pair, culling off left
## the lit wall at luminance 0.000, counter clockwise lit it at 0.186, and the
## wall and floor on the far side read 0.000 either way. Clockwise behaved like
## culling off for this winding. `tools/art/prototype_room.tscn -- --probe`
## repeats the measurement.
static func make_light_occluder(rect: Rect2) -> LightOccluder2D:
	var polygon: OccluderPolygon2D = OccluderPolygon2D.new()
	polygon.closed = true
	polygon.polygon = PackedVector2Array(
		[
			rect.position,
			rect.position + Vector2(rect.size.x, 0.0),
			rect.position + rect.size,
			rect.position + Vector2(0.0, rect.size.y),
		]
	)

	polygon.cull_mode = OccluderPolygon2D.CULL_COUNTER_CLOCKWISE

	var occluder: LightOccluder2D = LightOccluder2D.new()
	occluder.occluder = polygon
	return occluder


static func _add_collision(body: StaticBody2D, rect: Rect2) -> void:
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = rect.size

	var collider: CollisionShape2D = CollisionShape2D.new()
	collider.shape = shape
	collider.position = rect.get_center()
	body.add_child(collider)


static func _add_light_occluder(parent: Node2D, rect: Rect2) -> void:
	parent.add_child(make_light_occluder(rect))
