class_name LightSource
extends RefCounted
## One light in the world, as data the visibility rules can reason about.
##
## Deliberately separate from Godot's [PointLight2D]. The engine node decides
## how a light looks; this decides what it lets a player know. A torch scene
## owns both and keeps them in step, so the picture on screen and the
## information the game will admit to are never in disagreement.

## Where the light sits, in world space.
var position: Vector2 = Vector2.ZERO

## How far the light reaches, in pixels. Nothing beyond this is lit by it.
var radius: float = 0.0

## Whether the light is currently burning. An extinguished torch stays in the
## world and keeps its position, it simply stops revealing anything.
var enabled: bool = true

## Fraction of [member radius] that is fully bright before falloff begins.
## The art direction asks for a tight readable centre rather than a smooth wash.
var core_ratio: float = 0.45

## Brightness multiplier, so a candle and a bonfire differ by more than reach.
var intensity: float = 1.0

## Whether this light counts as light falling on the viewer: towards dazzling a
## light sensitive viewer, and against their standing in complete darkness.
##
## False only for a viewer's own personal glow. That glow sits exactly on the
## viewer at more than the Eye of Cthulhu's threshold, so counting it left anyone
## with the organ permanently dazzled, at a fifth of their sight, in the pitch
## darkness the organ exists for. Counted the same way, no one's eyes could ever
## adjust to the dark.
var dazzles: bool = true


func _init(light_position: Vector2 = Vector2.ZERO, light_radius: float = 0.0) -> void:
	position = light_position
	radius = light_radius


## Brightness contributed at [param point] ignoring walls, from 0 to
## [member intensity].
func level_at(point: Vector2) -> float:
	if not enabled or radius <= 0.0:
		return 0.0

	var distance: float = position.distance_to(point)
	if distance >= radius:
		return 0.0

	var core: float = radius * clampf(core_ratio, 0.0, 1.0)
	if distance <= core:
		return intensity
	if is_equal_approx(radius, core):
		return intensity
	return intensity * (1.0 - (distance - core) / (radius - core))
