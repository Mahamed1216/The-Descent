class_name Trap
extends Area2D
## A hazard that fires when something walks onto it.
##
## Traps are information, so an armed trap carries a [Concealable] and is hidden
## in the dark exactly like a creature is. Walking into an unlit room and
## finding a trap the hard way is the intended experience; seeing every trap on
## a black screen would not be.
##
## Phase 4 gives this real damage. Until health exists it costs stamina and
## staggers, which are systems that do exist, rather than pretending to hurt.

## Emitted when the trap fires.
signal triggered(victim: Node)

const COLOUR_ARMED: Color = Color(0.58, 0.50, 0.24)
const COLOUR_SPENT: Color = Color(0.26, 0.24, 0.22)
const COLOUR_OUTLINE: Color = Color(0.06, 0.05, 0.07)
const SIZE: Vector2 = Vector2(20.0, 20.0)

## Stamina taken when it fires. A sprung trap costs the escape you were saving.
@export_range(0.0, 200.0, 1.0) var stamina_cost: float = 45.0

## Whether the trap fires once or stays armed.
@export var single_use: bool = true

var _armed: bool = true

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	body_entered.connect(_on_body_entered)
	_visual.queue_redraw()


## Whether the trap can still fire.
func is_armed() -> bool:
	return _armed


## Fires the trap at [param victim].
func spring(victim: Node) -> void:
	if not _armed:
		return
	if single_use:
		_armed = false

	var player: Player = victim as Player
	if player != null:
		var stamina: StaminaPool = player.get_stamina()
		if stamina != null:
			stamina.drain(stamina_cost)

	Log.info("Trap", "%s sprung" % name)
	triggered.emit(victim)
	_visual.queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	spring(body)


func _on_visual_draw() -> void:
	var plate: Rect2 = Rect2(-SIZE * 0.5, SIZE)
	_visual.draw_rect(plate.grow(1.0), COLOUR_OUTLINE, true)
	_visual.draw_rect(plate, COLOUR_ARMED if _armed else COLOUR_SPENT, true)
	if _armed:
		# Teeth, so an armed trap reads differently from a sprung one at a
		# glance rather than by colour alone.
		for offset in [-6.0, 0.0, 6.0]:
			_visual.draw_rect(Rect2(offset - 1.0, -7.0, 2.0, 14.0), COLOUR_OUTLINE, true)
