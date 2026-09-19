class_name MovementProfile
extends Resource
## Data driven locomotion tuning for any actor that walks.
##
## Kept as a resource so armour, classes, enemies and status effects can supply
## their own profile instead of branching inside the controller. The design
## bible pairs heavy armour with poor mobility and light armour with speed, so
## those are different profiles rather than different code paths.
##
## Rates are exponential smoothing constants in units of one over seconds, not
## pixels per second squared. Higher is snappier. [MovementSolver] applies them
## with [code]exp(-rate * delta)[/code], which makes the result identical at any
## frame rate.

## Walking speed in pixels per second, unburdened.
@export_range(1.0, 800.0, 0.5) var base_speed: float = 232.0

## Multiplier applied to [member base_speed] while sprinting.
@export_range(1.0, 3.0, 0.05) var sprint_multiplier: float = 1.6

## How quickly velocity converges on the intended speed.
@export_range(0.5, 60.0, 0.5) var acceleration_rate: float = 14.0

## How quickly velocity decays once input stops. Higher stops sooner.
@export_range(0.5, 60.0, 0.5) var friction_rate: float = 18.0

## Below this speed, an unsteered actor is snapped to a standstill so it does
## not drift forever on an exponential tail.
@export_range(0.0, 40.0, 0.1) var stop_threshold: float = 12.0

## Speed multiplier when carrying a full load. The design bible makes valuable
## heavy objects an escort decision, so this is a real cost, not a rounding one.
@export_range(0.1, 1.0, 0.01) var encumbered_speed_multiplier: float = 0.55

## Extra penalty per unit of load above capacity.
@export_range(0.0, 8.0, 0.1) var overload_penalty: float = 2.0

## Speed of the initial dodge burst, in pixels per second.
@export_range(10.0, 1600.0, 1.0) var dodge_speed: float = 840.0

## How long the dodge burst lasts, in seconds.
@export_range(0.05, 1.0, 0.01) var dodge_duration: float = 0.22

## Minimum time between dodges, measured from the start of the last dodge.
@export_range(0.0, 3.0, 0.01) var dodge_cooldown: float = 0.45

## How quickly dodge momentum bleeds off during the burst.
@export_range(0.0, 30.0, 0.1) var dodge_friction_rate: float = 4.0
