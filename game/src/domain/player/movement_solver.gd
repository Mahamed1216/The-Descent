class_name MovementSolver
extends RefCounted
## Frame rate independent top down locomotion.
##
## Pure static functions with no scene tree dependency, so movement can be
## simulated and asserted in unit tests rather than judged by feel alone.
##
## Velocity converges on its target exponentially:
## [codeblock]
## velocity = target + (velocity - target) * exp(-rate * delta)
## [/codeblock]
## Because [code]exp(-r * a) * exp(-r * b) == exp(-r * (a + b))[/code], stepping
## this twice by half a frame lands exactly where one whole frame would. A naive
## [code]velocity += acceleration * delta[/code] does not have that property and
## makes the game faster or slower with frame rate. The roadmap requires
## movement to stay deliberate at stable frame rates, so this is asserted in
## [code]movement_solver_test.gd[/code].


## Returns the velocity for the next frame.
##
## [param input_direction] is the raw stick or key vector. Any length above one
## is normalised, so holding two keys cannot outrun holding one.
## [param load_ratio] is carried weight over capacity, where 0 is empty and 1 is
## full. Above 1 the actor is overloaded and slows sharply.
## [param speed_multiplier] is what equipment does to speed, independently of
## its weight: plate is slow to move in even when you are carrying nothing else.
static func solve(
	velocity: Vector2,
	input_direction: Vector2,
	profile: MovementProfile,
	sprinting: bool,
	load_ratio: float,
	delta: float,
	speed_multiplier: float = 1.0
) -> Vector2:
	var steering: Vector2 = clamp_input(input_direction)
	var target: Vector2 = steering * target_speed(profile, sprinting, load_ratio, speed_multiplier)
	var rate: float = (
		profile.acceleration_rate if steering != Vector2.ZERO else profile.friction_rate
	)
	var next: Vector2 = approach(velocity, target, rate, delta)

	# Without a floor, an unsteered actor drifts forever on the exponential tail.
	if steering == Vector2.ZERO and next.length() < profile.stop_threshold:
		return Vector2.ZERO
	return next


## Decays dodge momentum during the burst. The dodge ignores steering, so it
## commits the actor to a direction and is a real decision.
static func solve_dodge(velocity: Vector2, profile: MovementProfile, delta: float) -> Vector2:
	return approach(velocity, Vector2.ZERO, profile.dodge_friction_rate, delta)


## Speed the actor is currently trying to reach, before acceleration.
##
## Equipment scales the speed rather than the steering vector. Scaling steering
## would work for heavy armour and quietly lose every bonus, because [method
## clamp_input] normalises anything longer than one unit back to one.
static func target_speed(
	profile: MovementProfile, sprinting: bool, load_ratio: float, speed_multiplier: float = 1.0
) -> float:
	var speed: float = profile.base_speed * load_multiplier(profile, load_ratio)
	speed *= maxf(0.0, speed_multiplier)
	if sprinting:
		speed *= profile.sprint_multiplier
	return speed


## Speed multiplier for a given carried load.
static func load_multiplier(profile: MovementProfile, load_ratio: float) -> float:
	var carried: float = maxf(0.0, load_ratio)
	var multiplier: float = lerpf(1.0, profile.encumbered_speed_multiplier, minf(carried, 1.0))
	if carried > 1.0:
		# Overloaded actors are punished beyond the normal encumbrance curve.
		multiplier /= 1.0 + (carried - 1.0) * profile.overload_penalty
	return multiplier


## Normalises [param input_direction] when it is longer than one unit, leaving
## shorter analogue input intact.
static func clamp_input(input_direction: Vector2) -> Vector2:
	if input_direction.length_squared() > 1.0:
		return input_direction.normalized()
	return input_direction


## Frame rate independent move of [param from] towards [param to].
static func approach(from: Vector2, to: Vector2, rate: float, delta: float) -> Vector2:
	if rate <= 0.0:
		return from
	return to + (from - to) * exp(-rate * delta)
