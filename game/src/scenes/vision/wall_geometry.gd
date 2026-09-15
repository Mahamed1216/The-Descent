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

	var segments: PackedVector2Array = PackedVector2Array()
	for rect in rects:
		_add_collision(body, rect)
		_add_light_occluder(parent, rect)
		segments.append_array(Occlusion.rect_to_segments(rect))

	if controller != null:
		controller.set_blocker(body, segments)
	return body


## Occlusion segments for a rectangle, without building any nodes. Used by doors
## and by tests.
static func segments_for(rects: Array[Rect2]) -> PackedVector2Array:
	var segments: PackedVector2Array = PackedVector2Array()
	for rect in rects:
		segments.append_array(Occlusion.rect_to_segments(rect))
	return segments


## Builds a [LightOccluder2D] for [param rect], so engine lights cast shadows
## from the same geometry the sweep uses.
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
