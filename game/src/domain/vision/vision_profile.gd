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
@export_range(16.0, 2048.0, 1.0) var view_distance: float = 760.0

## Radius within which this actor sees without any light at all. Zero for
## ordinary sight. The Eye of Cthulhu raises this, which is exactly the rule
## bending [code]docs/GAME_DESIGN_BIBLE.md[/code] describes.
@export_range(0.0, 1024.0, 1.0) var dark_vision_radius: float = 0.0

## A faint personal glow so the actor's own silhouette stays readable and the
## controls remain usable.
##
## The art direction permits this and immediately limits it: it must not reveal
## the surrounding room. Keep it close to the body.
@export_range(0.0, 96.0, 0.5) var personal_glow_radius: float = 44.0

## How much further than the personal glow the eyes make out, once adjusted to
## complete darkness by standing still. One turns adaptation off.
@export_range(1.0, 4.0, 0.05) var dark_adaptation: float = 1.3

## Seconds of standing still in complete darkness for the eyes to adjust fully.
## Zero adjusts at once.
@export_range(0.0, 10.0, 0.1) var dark_adaptation_seconds: float = 2.0

## Brightness above which a light sensitive actor is impaired. Zero disables the
## penalty, which is the case for ordinary eyes.
@export_range(0.0, 8.0, 0.05) var light_sensitivity_threshold: float = 0.0

## What standing in that much light does to the view distance.
##
## One is no penalty. Below one is the Eye of Cthulhu's drawback made real: an
## organ that sees in complete darkness is overwhelmed by a brazier, so the
## rooms other players find safest are the ones it is blind in. The advantage and
## the disadvantage are the same sense, which is what makes it a tradeoff rather
## than a stat.
@export_range(0.0, 1.0, 0.01) var dazzled_view_multiplier: float = 1.0

## How far, in pixels, the eyes of creatures are sensed through walls and the dark, whether or
## not they have noticed anything: nought for ordinary sight. The Oracle Brain's gift, a
## valid special vision effect: it shows where eyes are, never what is in a room.
@export_range(0.0, 1024.0, 1.0) var creature_sense_radius: float = 0.0
