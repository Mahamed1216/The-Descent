class_name VisionProfile
extends Resource
## How far and under what conditions an actor can see.
##
## A resource rather than constants, because the design bible makes vision an
## item and organ property. The Eye of Cthulhu grants sight in complete darkness
## at the cost of severe light sensitivity; ranger equipment extends clarity
## only inside space that is already visible. Those become different profiles
## rather than special cases in the visibility code.

## Hard limit on how far this actor can learn anything, in pixels, even down a
## lit corridor. The design bible requires long corridors to disappear.
@export_range(16.0, 1024.0, 1.0) var view_distance: float = 190.0

## Radius within which this actor sees without any light at all. Zero for
## ordinary sight. The Eye of Cthulhu raises this, which is exactly the rule
## bending [code]docs/GAME_DESIGN_BIBLE.md[/code] describes.
@export_range(0.0, 512.0, 1.0) var dark_vision_radius: float = 0.0

## A faint personal glow so the actor's own silhouette stays readable and the
## controls remain usable.
##
## The art direction permits this and immediately limits it: it must not reveal
## the surrounding room. Keep it close to the body.
@export_range(0.0, 48.0, 0.5) var personal_glow_radius: float = 11.0

## Brightness above which a light sensitive actor is impaired. Phase 7 uses this
## for the Eye of Cthulhu drawback. Zero disables the penalty.
@export_range(0.0, 8.0, 0.05) var light_sensitivity_threshold: float = 0.0
