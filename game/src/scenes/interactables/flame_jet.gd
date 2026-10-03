class_name FlameJet
extends Trap
## A jet in the floor of the Dragon Crypt that bursts into a column of flame on its own
## clock: cold, then glowing as it gathers, then roaring for a moment, then cold again.
##
## It is not stepped on, it is timed: the glow is the warning, and anything standing on it
## when it bursts is set alight, to burn until it burns out or is rolled out. Fire is light,
## so while it roars it lights the room it stands in, and a glimpse of a dark crypt by the
## light of its own traps is part of crossing one. Each jet keeps its own time, from where it
## stands, so a floor's jets do not all fire together and a floor replays the same.

## Cold, gathering, or burning.
enum Phase { COLD, GLOWING, ROARING }

## How often it catches what stands in it while it burns, in seconds.
const CATCH: float = 0.4

## How far its light reaches while it glows and while it roars, in pixels.
const GLOW_REACH: float = 72.0
const ROAR_REACH: float = 240.0

## How long one round of its clock lasts, how long it glows before bursting, and how long it
## burns, in seconds.
@export_range(0.5, 20.0, 0.1) var period: float = 3.6
@export_range(0.0, 5.0, 0.05) var warning: float = 0.7
@export_range(0.1, 5.0, 0.05) var burning: float = 1.1

## The burning it sets in whatever stands in it, each time it catches them.
@export_range(0.0, 100.0, 0.5) var burn_dose: float = 9.0

var _clock: float = -1.0
var _phase: Phase = Phase.COLD
var _since_catch: float = 0.0
var _light: Torch = null


func _ready() -> void:
	super._ready()
	_light = FireLight.kindle(self, GLOW_REACH)
	_light.lit = false


func _physics_process(delta: float) -> void:
	if _clock < 0.0:
		# Its own time, from where it stands: deterministic, and different from its
		# neighbours'.
		var spread: int = absi(DeterministicRng.fnv1a_64(str(global_position.round())) % 1000)
		_clock = period * float(spread) * 0.001
	_clock = fmod(_clock + delta, period)
	var phase: Phase = phase_at(_clock)
	if phase != _phase:
		_phase = phase
		_since_catch = CATCH
		_visual.queue_redraw()
		_light.lit = phase != Phase.COLD
		_light.radius = ROAR_REACH if phase == Phase.ROARING else GLOW_REACH
		if phase == Phase.ROARING:
			NoiseBus.announce(self, global_position, 480.0, &"roar")
	if _phase == Phase.ROARING:
		_since_catch += delta
		if _since_catch >= CATCH:
			_since_catch -= CATCH
			_catch()


## Where in its clock [param at] seconds falls.
func phase_at(at: float) -> Phase:
	if at >= period - burning:
		return Phase.ROARING
	if at >= period - burning - warning:
		return Phase.GLOWING
	return Phase.COLD


## What it is doing now.
func get_phase() -> Phase:
	return _phase


## Never spent, and never stepped on: it keeps its own time.
func is_armed() -> bool:
	return true


## Bursts now, whatever its clock says: for whatever wants to see it burn.
func spring(_victim: Node) -> void:
	_clock = period - burning


## Cold, glowing or roaring, by its picture.
func drawn_fixtures() -> Array[StringName]:
	match _phase:
		Phase.ROARING:
			return [&"jet_roaring", &"jet_flame"]
		Phase.GLOWING:
			return [&"jet_glowing"]
	return [&"jet_cold"]


func _on_body_entered(_body: Node2D) -> void:
	pass


## Sets alight everything standing in it.
func _catch() -> void:
	for body in get_overlapping_bodies():
		if body.has_method(&"get_combatant"):
			var combat: Combatant = body.call(&"get_combatant")
			if combat != null:
				combat.take_fire(burn_dose)
