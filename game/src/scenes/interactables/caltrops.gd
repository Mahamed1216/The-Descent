class_name Caltrops
extends Trap
## Iron caltrops scattered across a passage of the Black Fortress: stepped into, they pierce
## the foot and the delver limps for a moment after. Never spent: they are as dangerous the
## tenth time as the first, so a passage strewn with them is a passage to cross with care
## every time, or to go round.

## How long a pierced foot limps, in seconds, and how much of its speed it keeps meanwhile.
@export_range(0.0, 10.0, 0.1) var limp_seconds: float = 1.5
@export_range(0.0, 1.0, 0.05) var limp_keeps: float = 0.55


func spring(victim: Node) -> void:
	if not is_armed():
		return
	super.spring(victim)
	var player: Player = victim as Player
	if player != null and player.snare.catch(limp_seconds, limp_keeps):
		player.tell("Caltrops bite through your boot.")


## Always the same: scattered iron, a point up.
func drawn_fixtures() -> Array[StringName]:
	return [&"caltrops"]
