extends Node
## Audio bus and volume control.
##
## Registered as the [code]AudioService[/code] autoload.
##
## Sound is a gameplay signal in The Descent: heavy armour is loud, a dagger is
## quiet, and other parties are found by what they are heard doing. Routing all
## playback through named buses now keeps those categories separable when
## enemy perception and proximity audio arrive in later phases.

const MASTER_BUS: String = "Master"

## Buses this service expects. Missing buses are reported once, not created,
## because the bus layout belongs in the Godot audio layout resource.
const GAMEPLAY_BUSES: Array[String] = ["Master", "Music", "Ambience", "Effects", "UI"]


func _ready() -> void:
	for bus_name in GAMEPLAY_BUSES:
		if AudioServer.get_bus_index(bus_name) == -1 and bus_name != MASTER_BUS:
			Log.debug("AudioService", "bus '%s' is not defined yet" % bus_name)


## Sets a bus volume from a 0.0 to 1.0 linear value.
func set_bus_volume(bus_name: String, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		Log.warn("AudioService", "unknown bus '%s'" % bus_name)
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(clampf(linear, 0.0, 1.0)))


## Returns a bus volume as a 0.0 to 1.0 linear value.
func get_bus_volume(bus_name: String) -> float:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(index))


## Mutes or unmutes a bus.
func set_bus_muted(bus_name: String, muted: bool) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		Log.warn("AudioService", "unknown bus '%s'" % bus_name)
		return
	AudioServer.set_bus_mute(index, muted)
