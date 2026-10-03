class_name CurseSigil
extends Trap
## A sigil cut into the floor of the Void: stepped on, it flares and lays a curse on whoever
## stepped on it, and is spent. No blow, no wound: only a body that every blow lands harder on
## until the curse wears off or blessed water lifts it; see [Curse].
##
## Its runes are cut, not lit: in the dark it is found by stepping on it, like any trap.

## How long the curse it lays lasts, in seconds.
@export_range(1.0, 60.0, 0.5) var curse_seconds: float = 20.0


func spring(victim: Node) -> void:
	if not is_armed():
		return
	_armed = false
	if victim != null and victim.has_method(&"get_combatant"):
		var combat: Combatant = victim.call(&"get_combatant")
		if combat != null:
			combat.curse.lay(curse_seconds)
	Log.info("Trap", "%s flared" % name)
	triggered.emit(victim)
	_visual.queue_redraw()


## Cut, and burning with its runes while it waits; spent, dull and cracked.
func drawn_fixtures() -> Array[StringName]:
	return [&"sigil_armed"] if is_armed() else [&"sigil_spent"]
