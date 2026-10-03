class_name ClimbEnd
extends Interactable
## One end of something a delver can climb along: a web line strung across a chasm in the
## Spider Abyss, or a siege ladder over a wall in the Black Fortress. Used, it carries the
## delver to the other end at a climber's pace; see [Crossing].
##
## Built in pairs, one at each end, each knowing where the other is. The first of a pair
## draws the line between them, its knots or rungs, so it reads as a way across in torchlight;
## both draw their own anchor. Concealed like anything on the floor: a way across in an unlit
## room is found by walking into it.

## How far apart the knots of a web line or the rungs of a ladder are drawn, in pixels.
const SPACING: float = 24.0

## How high a siege ladder takes a climber, in metres: over the top of the wall it crosses.
const OVER_A_WALL: float = 3.2

## What it is: a web line, or a siege ladder.
@export var kind: StringName = &"web"

## Where the other end is, on the plane.
var other_end: Vector2 = Vector2.ZERO

## Whether this end draws the line between the two.
var draws_line: bool = false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	prompt = get_prompt(null)
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


## Builds a pair under [param parent], from [param from] to [param to].
static func pair(
	parent: Node, scene: PackedScene, from: Vector2, to: Vector2, what: StringName
) -> Array[ClimbEnd]:
	var ends: Array[ClimbEnd] = []
	for index in 2:
		var end: ClimbEnd = scene.instantiate()
		end.kind = what
		end.position = from if index == 0 else to
		end.other_end = to if index == 0 else from
		end.draws_line = index == 0
		parent.add_child(end)
		ends.append(end)
	return ends


func can_interact(actor: Node) -> bool:
	var player: Player = actor as Player
	return super.can_interact(actor) and (player == null or not player.crossing.is_active())


func get_prompt(_actor: Node) -> String:
	return "Climb the ladder" if kind == &"ladder" else "Climb across"


## Carries [param actor] to the other end.
func _on_interact(actor: Node) -> void:
	var player: Player = actor as Player
	if player == null:
		return
	var over: float = OVER_A_WALL if kind == &"ladder" else 0.0
	player.crossing.begin(player.global_position, other_end, over)
	player.tell("You climb." if kind == &"ladder" else "You climb out along the web.")


## The pictures it is drawn with: its anchor, and for the first of a pair the knots or rungs
## along the line to the other end.
func drawn_fixtures() -> Array[StringName]:
	return [&"ladder_foot" if kind == &"ladder" else &"web_anchor"]


## Where each knot or rung of the line is drawn, relative to this end.
func line_points() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	if not draws_line:
		return points
	var span: Vector2 = other_end - position
	var count: int = int(span.length() / SPACING)
	for step in range(1, count):
		points.append(span * float(step) / float(count))
	return points


func _on_visual_draw() -> void:
	for kind_drawn in drawn_fixtures():
		FixtureArt.draw(_visual, kind_drawn)
	var piece: StringName = &"ladder_rung" if kind == &"ladder" else &"web_knot"
	var offset: Vector2 = FixturePainter.OFFSETS.get(piece, Vector2.ZERO)
	var size: Vector2 = Vector2(FixturePainter.region_of(piece).size)
	for point in line_points():
		FixtureArt.draw_in(_visual, piece, Rect2(point + offset, size))
