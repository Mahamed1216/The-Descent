class_name Bolt
extends Area2D
## A crossbow bolt in flight: loosed by a crossbowman of the Black Fortress, it flies
## straight until it strikes a body, a wall or a shut door, or has flown its reach.
##
## It stops where light and sight stop and nowhere else: a wall or a shut door, read from the
## same segments the darkness is cast from. A chasm stops a body and not a bolt, as it stops
## a body and not a torch's light. A bolt can be blocked, as any blow can, but not parried:
## there is no blade to turn. It is hidden in the dark like a creature, so a bolt out of an
## unlit room arrives unseen.
##
## A delver's bow looses one too (decision 0070): an arrow is a bolt by another name, and whoever
## loosed it hears where it stopped, to leave it lying there if it fell whole.

## Emitted once, as it stops, at [param at]: against stone, on a body, or at the end of its reach.
signal stopped(at: Vector2)

const SCENE: String = "res://src/scenes/combat/bolt.tscn"

## Every bolt in flight is in this group, for an instance's floor to show to those who see it.
const GROUP: StringName = &"bolts"

## How wide the fire an ember leaves where it bursts, in pixels.
const BURST_RADIUS: float = 36.0

## How far the light of a hex in flight reaches, in pixels: a witch's curse, burning violet.
const CURSE_LIGHT: float = 80.0

## How far a lamplighter's lance of light lights its way, and its white gold.
const LANCE_LIGHT: float = 150.0
const LANCE_COLOUR: Color = Color(1.0, 0.9, 0.62)

## How far the light of an ember in flight reaches, in pixels.
const EMBER_LIGHT: float = 120.0

## How far a spark's faint light reaches: Spark's bolt, a mote of the lance's white gold. Enough
## to see it fly by, too little to light a room with. Decision 0071.
const SPARK_LIGHT: float = 48.0

## How near a body's feet a bolt must be to strike it, in pixels: a body's height and width.
const REACHES: float = 64.0

## The blow it lands, how fast it flies and how much further it can.
var packet: DamagePacket = null
var direction: Vector2 = Vector2.RIGHT
var speed: float = 600.0
var reach_left: float = 400.0

## What flies: a crossbow bolt, or an ember spat by a salamander, which burns and gives off
## light as it goes, lighting the dark it crosses.
var look: StringName = &"bolt"

## Who loosed it, which it never strikes. Anything else in its path it does: a delver, or a
## creature that stood between the shooter and its mark.
var shooter: Node = null

## Whether it only shows, as on a player's machine online: it flies on between the server's words
## about it and strikes nothing, stops nowhere and ends only when the server says it is gone.
var inert: bool = false

var _controller: VisibilityController = null

@onready var _visual: Node2D = $Visual


## Looses a bolt under [param parent] from [param from] along [param towards], at
## [param fast] pixels a second for at most [param reach] pixels, landing [param blow].
static func loose(
	parent: Node,
	from: Vector2,
	towards: Vector2,
	fast: float,
	reach: float,
	blow: DamagePacket,
	shape: StringName = &"bolt",
	loosed_by: Node = null
) -> Bolt:
	var bolt: Bolt = (load(SCENE) as PackedScene).instantiate()
	bolt.look = shape
	bolt.shooter = loosed_by
	bolt.packet = blow
	bolt.direction = towards.normalized() if not towards.is_zero_approx() else Vector2.RIGHT
	bolt.speed = fast
	bolt.reach_left = reach
	parent.add_child(bolt)
	bolt.global_position = from
	return bolt


func _ready() -> void:
	add_to_group(GROUP)
	_controller = VisibilityController.find(self)
	body_entered.connect(_on_body_entered)
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()
	if look == &"ember":
		FireLight.kindle(self, EMBER_LIGHT)
	elif look == &"curse":
		FireLight.kindle(self, CURSE_LIGHT, Rift.LIGHT)
	elif look == &"lance":
		FireLight.kindle(self, LANCE_LIGHT, LANCE_COLOUR)
	elif look == &"spark":
		FireLight.kindle(self, SPARK_LIGHT, LANCE_COLOUR)


func _physics_process(delta: float) -> void:
	if inert:
		global_position += direction * speed * delta
		return
	var step: Vector2 = direction * minf(speed * delta, reach_left)
	var from: Vector2 = global_position
	var to: Vector2 = from + step
	if _strikes_stone(from, to):
		NoiseBus.announce(self, to, 260.0, &"impact")
		_end()
		return
	global_position = to
	reach_left -= step.length()
	if reach_left <= 0.0:
		_end()


## Stops: an ember bursts where it stops, and leaves fire burning there.
func _end() -> void:
	if is_queued_for_deletion():
		return
	stopped.emit(global_position)
	if packet != null and packet.leaves_fire > 0.0 and get_parent() != null:
		FirePatch.kindle(
			get_parent(), global_position, BURST_RADIUS, packet.leaves_fire, packet.burn * 0.4
		)
	queue_free()


## Which way it points, as one of eight, for the picture it is drawn with.
func drawn_fixtures() -> Array[StringName]:
	if look == &"ember":
		return [&"ember"]
	if look == &"curse":
		return [&"curse_orb"]
	if look == &"lance" or look == &"spark":
		return [&"lance_orb"]
	return [StringName("bolt_%d" % heading_of(direction))]


## Which of the eight headings [param towards] is nearest: nought east, counted clockwise
## on screen as the angle grows.
static func heading_of(towards: Vector2) -> int:
	return posmod(roundi(towards.angle() / (TAU / 8.0)), 8)


## Whether flying from [param from] to [param to] crosses a wall or a shut door.
func _strikes_stone(from: Vector2, to: Vector2) -> bool:
	if _controller == null:
		return false
	var segments: PackedVector2Array = _controller.get_segments()
	for index in range(0, segments.size() - 1, 2):
		if (
			Geometry2D.segment_intersects_segment(from, to, segments[index], segments[index + 1])
			!= null
		):
			return true
	return false


func _on_body_entered(body: Node2D) -> void:
	if inert:
		return
	# Only a body it has really reached: one put down this frame can be reported where it
	# was before it was moved.
	if body == shooter or global_position.distance_to(body.global_position) > REACHES:
		return
	if not is_queued_for_deletion() and body.has_method(&"receive_attack") and packet != null:
		body.call(&"receive_attack", packet)
		_end()


func _on_visual_draw() -> void:
	for kind in drawn_fixtures():
		FixtureArt.draw(_visual, kind)
