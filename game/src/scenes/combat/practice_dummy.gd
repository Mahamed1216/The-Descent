class_name PracticeDummy
extends CharacterBody2D
## A target that can be hit, blocked with, and killed, but never fights back.
##
## Exists so swings, guards and parries can be exercised before any enemy has an
## opinion about it. Real enemies arrive next; this stays useful for tuning feel
## and for tests that care about the blow rather than the behaviour.
##
## Set [member guards] to have it raise a shield, which is how a parry can be
## tested from the attacking side.

## Emitted whenever the dummy is struck.
signal struck(outcome: DefenceOutcome, result: DamageResult)

const COLOUR_BODY: Color = Color(0.55, 0.47, 0.36)
const COLOUR_HURT: Color = Color(0.72, 0.36, 0.30)
const COLOUR_DEAD: Color = Color(0.28, 0.25, 0.24)
const COLOUR_GUARD: Color = Color(0.62, 0.70, 0.82)
const COLOUR_OUTLINE: Color = Color(0.06, 0.05, 0.07)
const SIZE: Vector2 = Vector2(44.0, 60.0)

## Which way the dummy faces, used to decide whether its guard covers a blow.
@export var facing: Vector2 = Vector2.LEFT

## Whether the dummy holds a guard up permanently.
@export var guards: bool = false

@onready var _combat: Combatant = %Combatant
@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_combat.hit_taken.connect(_on_hit_taken)
	if guards and _combat.get_guard() != null:
		# Raised long ago, so the parry window has already closed and the dummy
		# is an ordinary blocker unless a test raises it again deliberately.
		_combat.get_guard().raise_guard(0.0)
	_visual.queue_redraw()


## Health, stagger and guard.
func get_combatant() -> Combatant:
	return _combat


## Takes a blow. The same entry point every combatant exposes.
func receive_attack(packet: DamagePacket) -> DefenceOutcome:
	return _combat.receive(packet, facing, null)


## Raises the guard now, opening a fresh parry window.
func raise_guard_now() -> void:
	var guard: GuardState = _combat.get_guard()
	if guard == null:
		return
	guard.lower_guard()
	guard.raise_guard(float(Time.get_ticks_msec()) / 1000.0)


func _on_hit_taken(outcome: DefenceOutcome, result: DamageResult) -> void:
	struck.emit(outcome, result)
	_visual.queue_redraw()


func _on_visual_draw() -> void:
	var body: Rect2 = Rect2(-SIZE.x * 0.5, -SIZE.y, SIZE.x, SIZE.y)
	LitTexture.draw_flat_rect(_visual, body.grow(1.0), COLOUR_OUTLINE)
	LitTexture.draw_flat_rect(_visual, body, _body_colour())

	# A health bar above the head, so a swing reads as having done something.
	var ratio: float = _combat.get_health().get_ratio()
	LitTexture.draw_flat_rect(_visual, Rect2(-12.0, -SIZE.y - 10.0, 24.0, 4.0), COLOUR_OUTLINE)
	if ratio > 0.0:
		LitTexture.draw_flat_rect(
			_visual, Rect2(-12.0, -SIZE.y - 10.0, 24.0 * ratio, 4.0), Color(0.75, 0.30, 0.28)
		)


func _body_colour() -> Color:
	if _combat.get_health().is_dead():
		return COLOUR_DEAD
	if guards:
		return COLOUR_GUARD
	return COLOUR_HURT if _combat.get_health().get_ratio() < 0.6 else COLOUR_BODY
