class_name SoundCue
extends Resource
## One sound the game can make, by name: a footstep, a blade on bone, a skeleton's rattle.
## Holds every take of it, and one is picked each time it plays, at a slightly different
## pitch, so twenty footsteps never sound like the same footstep twenty times.
##
## Data, not code: which recording a hit or a roar uses is changed here, never where it is
## played. See [SoundBank] and decision 0033.

## How the game asks for it.
@export var id: StringName = &""

## Every take of it; one is chosen at random each time.
@export var streams: Array[AudioStream] = []

## How loud, in decibels, before distance takes its share.
@export_range(-40.0, 12.0, 0.5) var volume_db: float = 0.0

## The range of pitch a take is played at, so repeats differ.
@export_range(0.25, 4.0, 0.01) var pitch_min: float = 0.94
@export_range(0.25, 4.0, 0.01) var pitch_max: float = 1.06

## Which bus it plays on: Effects, UI, Music or Ambience.
@export var bus: StringName = &"Effects"

## How far it carries in the world, in pixels, before it is silent.
@export_range(32.0, 4000.0, 1.0) var max_distance: float = 900.0

## The least time between two plays of it, in seconds, so a pile of hits in one frame is one
## sound and not a roar of static.
@export_range(0.0, 5.0, 0.01) var min_gap: float = 0.04


## A take, chosen with [param roll] in 0..1; null when it has none.
func pick(roll: float) -> AudioStream:
	if streams.is_empty():
		return null
	return streams[clampi(int(roll * float(streams.size())), 0, streams.size() - 1)]


## Problems that would make it play nothing, or play wrongly.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("a cue has no id")
	if streams.is_empty():
		problems.append("cue %s has no takes" % id)
	for stream in streams:
		if stream == null:
			problems.append("cue %s has a missing take" % id)
	if pitch_min > pitch_max:
		problems.append("cue %s has its pitch range inverted" % id)
	if not [&"Effects", &"UI", &"Music", &"Ambience"].has(bus):
		problems.append("cue %s plays on an unknown bus %s" % [id, bus])
	return problems
