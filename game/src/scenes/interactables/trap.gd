class_name Trap
extends Area2D
## A hazard that fires when something walks onto it.
##
## Traps are information, so an armed trap carries a [Concealable] and is hidden
## in the dark exactly like a creature is. Walking into an unlit room and
## finding a trap the hard way is the intended experience; seeing every trap on
## a black screen would not be.
##
## A sprung trap costs health, stamina and footing. It is unblockable and
## unparryable: a guard is raised against a creature, and the floor is not one.
## That is what makes a trap worth concealing. A hazard that only cost the
## sprint you were saving could be walked over and forgotten.

## Emitted when the trap fires.
signal triggered(victim: Node)

const SIZE: Vector2 = Vector2(80.0, 80.0)

## Stamina taken when it fires. A sprung trap costs the escape you were saving.
@export_range(0.0, 200.0, 1.0) var stamina_cost: float = 45.0

## Health taken when it fires. Piercing, because the catacomb hazard is a spike
## pit, and because it gives plate a reason to exist that a slash does not.
@export_range(0.0, 500.0, 1.0) var damage: float = 18.0

## Impact delivered, so being caught out staggers rather than merely stings.
@export_range(0.0, 500.0, 1.0) var stagger: float = 40.0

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


## Shows the trap armed or sprung as the instance server says it is, on a player's machine where
## it never fires itself (decision 0055).
func show_armed(armed: bool) -> void:
	_armed = armed
	if is_node_ready():
		_visual.queue_redraw()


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

	# Routed through the same receive_attack every blow goes through, so armour
	# and resistances answer a spike pit exactly as they answer a skeleton, and
	# a trap needed no special case in the damage code.
	if victim != null and victim.has_method("receive_attack"):
		victim.call("receive_attack", _packet())

	Log.info("Trap", "%s sprung" % name)
	triggered.emit(victim)
	_visual.queue_redraw()


## The blow a sprung trap delivers.
func _packet() -> DamagePacket:
	var packet: DamagePacket = DamagePacket.new(damage, DamageType.Kind.PIERCE, stagger)
	packet.origin = global_position
	# There is nothing to read and nothing to turn towards, so neither a guard
	# nor a parry applies. Being caught is the mistake; the cost is not optional.
	packet.parryable = false
	packet.blockable = false
	packet.source = "trap"
	return packet


func _on_body_entered(body: Node2D) -> void:
	spring(body)


## Armed, its teeth are up; sprung, they have snapped shut and the plate is sunk.
## The difference is the shape, not the colour, so it reads in torchlight.
func drawn_fixtures() -> Array[StringName]:
	return [&"trap_armed"] if _armed else [&"trap_spent"]


func _on_visual_draw() -> void:
	for kind in drawn_fixtures():
		FixtureArt.draw(_visual, kind)
