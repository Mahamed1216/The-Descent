class_name AlarmGlyph
extends Trap
## A ward the Ancient City's builders cut into their floors: stepped on, it flares with a white
## light that fills the room for a moment, and rings out through the stone, so everything near
## knows where the trespasser is. A small burn, and then the real cost: being found.
##
## Light and sound are the whole of it, the two things a delver hides by. Spent once it has
## flared.

## How far the flare lights, in pixels, for how long, and how loud the ward rings.
const FLARE_REACH: float = 360.0
const FLARE_SECONDS: float = 2.0
const RING: float = 1100.0
const FLARE: Color = Color(1.0, 0.95, 0.85)


func spring(victim: Node) -> void:
	if not is_armed():
		return
	_armed = false
	Log.info("Trap", "%s flared" % name)
	triggered.emit(victim)
	_visual.queue_redraw()
	var light: Torch = FireLight.kindle(get_parent(), FLARE_REACH, FLARE)
	light.global_position = global_position
	get_tree().create_timer(FLARE_SECONDS).timeout.connect(light.queue_free)
	NoiseBus.announce(self, global_position, RING, &"alarm")
	if victim != null and victim.has_method(&"tell"):
		victim.call(&"tell", "A ward flares and rings through the stone.")


## Cut and waiting; spent, its lines burnt black.
func drawn_fixtures() -> Array[StringName]:
	return [&"glyph_armed"] if is_armed() else [&"glyph_spent"]
