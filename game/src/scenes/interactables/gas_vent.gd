class_name GasVent
extends Trap
## A vent in the floor of the Plague Warrens: stepped on while it is ready, it breathes out a
## cloud of foul air that poisons whatever stands in it, then fills again and is ready once
## more.
##
## Not a blow, so it costs no health and no footing when it fires: the cloud does the harm,
## a little at a time, and can be walked out of. Ready, it bubbles with the stuff; spent,
## it is dry and dark until it fills, so it reads by its look in torchlight like any trap.

## How far the cloud reaches, how long it hangs and how much poison it lays a second.
@export_range(8.0, 400.0, 1.0) var cloud_radius: float = 88.0
@export_range(0.5, 60.0, 0.5) var cloud_lifetime: float = 5.0
@export_range(0.0, 100.0, 0.5) var cloud_dose: float = 5.0

## How long it takes to fill again after breathing out, in seconds.
@export_range(0.5, 120.0, 0.5) var refill_seconds: float = 8.0


func spring(victim: Node) -> void:
	if not is_armed():
		return
	_armed = false
	PoisonCloud.release(get_parent(), global_position, cloud_radius, cloud_lifetime, cloud_dose)
	Log.info("Trap", "%s breathed out" % name)
	triggered.emit(victim)
	_visual.queue_redraw()
	get_tree().create_timer(refill_seconds).timeout.connect(_refill)


## Ready, bubbling with the stuff; spent, dry and dark until it fills.
func drawn_fixtures() -> Array[StringName]:
	return [&"vent_armed"] if is_armed() else [&"vent_spent"]


func _refill() -> void:
	if not is_inside_tree():
		return
	_armed = true
	_visual.queue_redraw()
