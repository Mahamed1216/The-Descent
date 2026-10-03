class_name DescentPoint
extends Interactable
## The stairs down.
##
## The other half of the decision the whole game is built around. The design
## bible's loop reaches "decide whether to extract or descend" and until now only
## one of those existed: a floor had a gate out and no way further in, so there
## was never anything to weigh it against.
##
## Descending keeps everything you are carrying and puts it back at risk one
## floor deeper, where the loot is better and so is whatever is guarding it.
##
## Deliberately NOT concealed, for the same reason as [ExtractionPoint]: stairs
## are architecture. You still have to find them, because you still need light
## and line of sight to see them like any other wall.

## Emitted when the player commits to going deeper.
signal descended(actor: Node, floor_number: int)

const SIZE: Vector2 = Vector2(120.0, 136.0)

## How thick the well's walls are, in pixels. The stairs are walked down from their open
## southern mouth, and the well is walled on its other three sides: walking on past the
## bottom step must not carry a delver up through the wall and out onto the floor beyond.
const WELL_WALL: float = 12.0

## One way, like the gate. A staircase that answered twice would advance the run
## two floors from one press and desynchronise the floor number from the plan
## that was generated for it.
var _used: bool = false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()
	_build_well()


## The floor the stairs take up, in world pixels, for stairs standing at [param at]: the
## same rectangle as their shape, which rises north from the node.
static func footprint(at: Vector2) -> Rect2:
	return Rect2(at + Vector2(-SIZE.x * 0.5, -SIZE.y), SIZE)


## The well's walls, west, east and north, inside its footprint, so it is walked into only
## from the south, as it is drawn.
static func well_walls() -> Array[Rect2]:
	var area: Rect2 = footprint(Vector2.ZERO)
	return [
		Rect2(area.position, Vector2(WELL_WALL, area.size.y)),
		Rect2(Vector2(area.end.x - WELL_WALL, area.position.y), Vector2(WELL_WALL, area.size.y)),
		Rect2(area.position, Vector2(area.size.x, WELL_WALL)),
	]


## Whether these stairs have already been taken.
func is_used() -> bool:
	return _used


func can_interact(actor: Node) -> bool:
	return not _used and super.can_interact(actor)


func _on_interact(actor: Node) -> void:
	_used = true
	RunState.descend()
	Log.info("Descent", "descended to floor %d" % RunState.floor_number)
	descended.emit(actor, RunState.floor_number)


func _build_well() -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Well"
	body.collision_layer = WallGeometry.WORLD_LAYER
	body.collision_mask = 0
	for wall in well_walls():
		var shape: CollisionShape2D = CollisionShape2D.new()
		var box: RectangleShape2D = RectangleShape2D.new()
		box.size = wall.size
		shape.shape = box
		shape.position = wall.get_center()
		body.add_child(shape)
	add_child(body)


## Steps falling away into black, so a staircase reads as going down rather than as
## a doorway, at a glance and at eight pixels.
func _on_visual_draw() -> void:
	FixtureArt.draw(_visual, &"stairs")
