class_name NoiseEvent
extends RefCounted
## Something that made a sound, somewhere.
##
## The design bible makes sound an information channel in both directions:
## heavy armour is loud, a dagger is quiet, and rival parties are found by what
## they are heard doing. A noise is a snapshot of a place and a moment, not a
## live link to whatever made it, which is why a creature that hears you
## investigates where you *were*.

## Where the sound happened, in world pixels.
var position: Vector2 = Vector2.ZERO

## How far it carries, in pixels, before any wall muffles it.
var loudness: float = 0.0

## What kind of sound. Used for reactions and, later, for audio.
var kind: StringName = &"generic"

## What made it. May be null, and must never be used to locate anything: the
## whole point of a noise is that it is heard rather than tracked.
var source: Node = null


func _init(
	noise_position: Vector2 = Vector2.ZERO,
	noise_loudness: float = 0.0,
	noise_kind: StringName = &"generic"
) -> void:
	position = noise_position
	loudness = noise_loudness
	kind = noise_kind
