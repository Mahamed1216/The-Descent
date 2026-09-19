class_name PerceptionProfile
extends Resource
## What a creature can notice, and how quickly.
##
## A resource because the design bible wants monsters to differ in how they
## find you rather than only in how hard they hit. A blind crypt thing hears
## everything and sees nothing; a skeleton archer sees a long way down a lit
## corridor and is deaf to a crouching thief.
##
## Sight is deliberately cheap to evaluate. Unlike the player's [VisionField],
## which builds a whole visibility polygon, a creature only ever asks about one
## point, so [Sight] does range, cone, line of sight and light as four tests.

## Furthest this creature can see anything at all, in pixels.
@export_range(0.0, 2048.0, 1.0) var sight_range: float = 600.0

## Width of the sight cone, in degrees, centred on facing. Undead in the
## catacombs look where they are going; something with eyes all round would set
## this to 360.
@export_range(10.0, 360.0, 1.0) var fov_degrees: float = 140.0

## Range within which this creature sees without any light. Zero means it needs
## light like a player does.
##
## Most catacomb undead have a little, which is why standing in the dark helps
## but does not make you untouchable.
@export_range(0.0, 1024.0, 1.0) var dark_sight_range: float = 136.0

## Multiplier on how loud noises seem. Above one is sharp eared.
@export_range(0.0, 4.0, 0.05) var hearing_sensitivity: float = 1.0

## Loudness lost, in pixels of radius, when a wall or shut door stands between
## the noise and the listener. Large enough that closing a door behind you
## genuinely muffles your footsteps.
@export_range(0.0, 800.0, 1.0) var hearing_wall_penalty: float = 360.0

## Awareness gained per second while the target is in plain sight.
@export_range(0.1, 20.0, 0.1) var awareness_gain: float = 3.5

## Awareness lost per second once the target is out of sight.
@export_range(0.05, 20.0, 0.05) var awareness_decay: float = 0.55

## Awareness a noise alone confers. Below one on purpose: hearing something
## makes a creature suspicious, it does not tell it where you are.
@export_range(0.0, 1.0, 0.05) var hearing_awareness: float = 0.45

## How long a creature trusts a last known position before giving up on it.
@export_range(0.5, 60.0, 0.5) var memory_seconds: float = 7.0
